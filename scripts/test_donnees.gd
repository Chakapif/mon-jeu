extends SceneTree
## =============================================================================
## test_donnees.gd — Tests headless du socle de données
## =============================================================================
## Exerce inventaire.gd, equipement.gd, sort.gd / carnet_sorts.gd,
## etat_quete.gd / gestionnaire_quetes.gd, personnage.gd, joueur.gd et
## sauvegarde.gd, sans aucune scène ni fenêtre.
##
## Lancement :
##   godot --headless -s res://scripts/test_donnees.gd
##
## Affiche un [OK] ou [ECHEC] par vérification, un bilan à la fin, et sort
## avec le code 1 si au moins un test a échoué (0 sinon). Ce fichier reste
## dans le dépôt : c'est le seul moyen de vérifier ce socle sans interface.

const Butin := preload("res://scripts/butin.gd")
const Joueur := preload("res://scripts/joueur.gd")
const Sauvegarde := preload("res://scripts/sauvegarde.gd")

const FournisseurJoueur := preload("res://scripts/fournisseur_donnees_personnage_joueur.gd")

const BouchonDonnees := preload("res://scripts/fournisseur_donnees_personnage_bouchon.gd")

## Fichier à part : les tests ne touchent jamais à la partie du joueur.
const CHEMIN_TEST := "user://test_donnees_sauvegarde.json"

var _nb_tests := 0
var _nb_echecs := 0


func _initialize() -> void:
	print("=== Tests du socle de données ===")
	_tester_fichiers_lisibles()
	Catalogue.chemin_objets = Catalogue.CHEMIN_OBJETS_ESSAI
	Catalogue.recharger()

	_tester_inventaire()
	_tester_equipement_generique()
	_tester_sorts()
	_tester_quetes()
	_tester_personnage_generique()
	_tester_joueur()
	_tester_classes_et_mana()
	var partie_du_joueur := _empreinte(Sauvegarde.CHEMIN_SAUVEGARDE)
	_tester_sauvegarde()
	_tester_ancienne_sauvegarde()
	# Les copies des fichiers refusés exprès.
	for fichier in DirAccess.get_files_at("user://"):
		if fichier.begins_with("test_donnees_sauvegarde.json"):
			DirAccess.remove_absolute("user://" + fichier)
	_verifier(
		_empreinte(Sauvegarde.CHEMIN_SAUVEGARDE) == partie_du_joueur,
		"sauvegarde.json du joueur identique après les tests (%s)" % partie_du_joueur
	)
	_tester_objets_anciens()
	_tester_le_prix_du_neant()
	await _tester_noms_affiches()
	_tester_regeneration()
	await _tester_retour_au_spawn()

	print("")
	print("Bilan : %d / %d tests réussis" % [_nb_tests - _nb_echecs, _nb_tests])
	quit(1 if _nb_echecs > 0 else 0)



# --- Les fichiers eux-mêmes, avant de les lire ---------------------------------

## Une réunion ratée peut laisser des marques de conflit qu'aucune lecture ne remarque.
## Chaque .json de bdd/data (sous-dossiers compris) se lit et n'est pas vide ; aucun
## fichier de scripts/ ni de scenes/ n'a de ligne qui commence par une marque de conflit.
## Le message rouge donne le fichier. Aucune scène n'est ouverte.
const MARQUES := ["<<<<<<<", ">>>>>>>"]
const BINAIRES := ["png", "jpg", "webp", "res", "glb", "import", "ogg", "wav"]


func _tester_fichiers_lisibles() -> void:
	print("\n-- Les fichiers se lisent --")
	var illisibles := []
	var jsons := _fichiers("res://scripts/bdd/data").filter(func(f: String) -> bool: return f.get_extension() == "json")
	for fichier: String in jsons:
		var texte := FileAccess.get_file_as_string(fichier)
		var lu: Variant = JSON.parse_string(texte) if texte.strip_edges() != "" else null
		if lu == null or (lu is Dictionary or lu is Array) and lu.is_empty():
			illisibles.append(fichier)
	_verifier(jsons.size() > 100 and illisibles.is_empty(),
		"%d .json de scripts/bdd/data : chacun se lit et n'est pas vide %s" % [jsons.size(), illisibles])
	var repetees := []
	for fichier: String in jsons:
		for cle: String in _cles_repetees(FileAccess.get_file_as_string(fichier)):
			repetees.append("%s : %s" % [fichier, cle])
	_verifier(_cles_repetees('{"a": {"b": 1}, "c": [{"b": "a:"}], "a": 2}') == ["a"] and repetees.is_empty(),
		"aucune clé écrite deux fois au même endroit (la première serait oubliée sans rien dire) %s" % [repetees])
	var marques := []
	var vus := 0
	for dossier: String in ["res://scripts", "res://scenes"]:
		for fichier: String in _fichiers(dossier):
			if fichier.get_extension() in BINAIRES:
				continue
			vus += 1
			var numero := 0
			for ligne: String in FileAccess.get_file_as_string(fichier).split("\n"):
				numero += 1
				if MARQUES.any(func(m: String) -> bool: return ligne.begins_with(m)):
					marques.append("%s:%d" % [fichier, numero])
					break
	_verifier(vus > 1000 and marques.is_empty(),
		"%d fichiers de scripts/ et scenes/ : aucune marque de conflit %s" % [vus, marques])


# Les clés écrites deux fois dans le même objet : JSON garde la dernière et ne prévient pas.
func _cles_repetees(texte: String) -> Array:
	var motif := RegEx.create_from_string('"((?:[^"\\\\]|\\\\.)*)"(\\s*:)?|[{}]')
	var ouverts: Array[Dictionary] = []
	var trouvees := []
	for m in motif.search_all(texte):
		match m.get_string():
			"{":
				ouverts.append({})
			"}":
				ouverts.pop_back()
			_:
				if m.get_string(2) == "" or ouverts.is_empty():
					continue  # une valeur
				var cle := m.get_string(1)
				if ouverts.back().has(cle):
					trouvees.append(cle)
				ouverts.back()[cle] = true
	return trouvees


# Tous les fichiers sous ce dossier, sous-dossiers compris.
func _fichiers(dossier: String) -> Array:
	var tous := []
	for fichier in DirAccess.get_files_at(dossier):
		tous.append(dossier.path_join(fichier))
	for sous in DirAccess.get_directories_at(dossier):
		if not sous.begins_with("."):
			tous.append_array(_fichiers(dossier.path_join(sous)))
	return tous


func _verifier(condition: bool, intitule: String) -> void:
	_nb_tests += 1
	if condition:
		print("[OK]    " + intitule)
	else:
		_nb_echecs += 1
		print("[ECHEC] " + intitule)


func _supprimer_si_present(chemin: String) -> void:
	if FileAccess.file_exists(chemin):
		DirAccess.remove_absolute(chemin)


func _empreinte(chemin: String) -> String:
	return FileAccess.get_md5(chemin) if FileAccess.file_exists(chemin) else "absente"


func _nouvelle_sauvegarde() -> Sauvegarde:
	var sauvegarde := Sauvegarde.new()
	sauvegarde.chemin = CHEMIN_TEST
	return sauvegarde


# -----------------------------------------------------------------------
# Inventaire
# -----------------------------------------------------------------------
func _tester_inventaire() -> void:
	print("\n-- Inventaire --")
	var inv := Inventaire.new()

	_verifier(inv.ajouter("champignon", 3), "ajouter 3 champignons réussit")
	_verifier(inv.compter("champignon") == 3, "compter renvoie 3 champignons")
	_verifier(inv.possede("champignon", 3), "possede(3) vrai avec 3 en stock")
	_verifier(not inv.possede("champignon", 4), "possede(4) faux avec seulement 3 en stock")

	_verifier(inv.ajouter("champignon", 2), "ajouter 2 champignons supplémentaires")
	_verifier(inv.compter("champignon") == 5, "le stock cumule bien (5 au total)")

	_verifier(not inv.ajouter("potion", -1), "ajouter une quantité négative est refusé")
	_verifier(inv.compter("potion") == 0, "aucune potion ajoutée après le refus")

	_verifier(inv.retirer("champignon", 2), "retirer 2 champignons réussit")
	_verifier(inv.compter("champignon") == 3, "il reste 3 champignons après retrait")

	_verifier(not inv.retirer("champignon", -1), "retirer une quantité négative est refusé")
	_verifier(inv.compter("champignon") == 3, "le stock n'a pas bougé après ce refus")

	_verifier(not inv.retirer("champignon", 100), "retirer plus que le stock est refusé")
	_verifier(inv.compter("champignon") == 3, "le stock n'a pas bougé après ce refus")

	_verifier(not inv.possede("epee"), "possede faux pour un objet jamais ajouté")

	inv.vider()
	_verifier(inv.compter("champignon") == 0, "vider remet le stock à 0")


# -----------------------------------------------------------------------
# Équipement générique (sans inventaire : usage possible pour un PNJ)
# -----------------------------------------------------------------------
func _tester_equipement_generique() -> void:
	print("\n-- Équipement (bookkeeping générique, sans inventaire) --")
	var equ := Equipement.new()

	_verifier(equ.equiper_objet("arme", "epee_rouillee"), "équiper dans un emplacement connu réussit")
	_verifier(equ.obtenir("arme") == "epee_rouillee", "l'objet équipé est le bon")
	_verifier(not equ.equiper_objet("tete", "casque"), "équiper dans un emplacement inconnu échoue")
	_verifier(equ.retirer_objet("arme") == "epee_rouillee", "retirer_objet renvoie l'objet qui était équipé")
	_verifier(equ.retirer_objet("arme") == "", "retirer_objet sur un emplacement déjà vide renvoie une chaîne vide")
	_verifier(equ.obtenir("casque") == "", "un emplacement jamais touché est vide")


# -----------------------------------------------------------------------
# Sorts
# -----------------------------------------------------------------------
func _tester_sorts() -> void:
	print("\n-- Sorts --")
	var carnet := CarnetSorts.new()
	var boule_de_feu := Sort.new("boule_de_feu", "Boule de feu", 10, 2.0)
	var soin := Sort.new("soin", "Soin", 8, 5.0)

	carnet.apprendre_sort(boule_de_feu)
	carnet.apprendre_sort(soin)

	_verifier(carnet.connait("boule_de_feu"), "le sort appris est bien connu")
	_verifier(not carnet.connait("meteore"), "un sort jamais appris n'est pas connu")

	_verifier(carnet.placer_dans_barre(0, "boule_de_feu"), "placer boule de feu en case 0 réussit")
	_verifier(not carnet.placer_dans_barre(1, "boule_de_feu"), "placer le MÊME sort en case 1 est refusé")
	_verifier(carnet.obtenir_barre()[1] == "", "la case 1 est restée vide après ce refus")

	_verifier(carnet.placer_dans_barre(1, "soin"), "placer un autre sort en case 1 réussit")
	_verifier(not carnet.placer_dans_barre(4, "soin"), "placer dans une case hors limites (4) est refusé")
	_verifier(not carnet.placer_dans_barre(0, "meteore"), "placer un sort inconnu est refusé")

	carnet.retirer_de_la_barre(0)
	_verifier(carnet.obtenir_barre()[0] == "", "retirer de la barre vide la case")
	_verifier(carnet.placer_dans_barre(0, "boule_de_feu"), "le sort libéré peut être replacé ailleurs")


# -----------------------------------------------------------------------
# Quêtes
# -----------------------------------------------------------------------
func _tester_quetes() -> void:
	print("\n-- Quêtes --")
	var gestionnaire := GestionnaireQuetes.new()
	var quete := gestionnaire.enregistrer_quete("trouver_champignons", 3)

	_verifier(quete.statut == EtatQuete.Statut.NON_COMMENCEE, "une quête neuve n'est pas commencée")
	_verifier(not quete.donner_recompense(), "la récompense ne peut pas être donnée avant la fin")

	quete.commencer()
	_verifier(quete.statut == EtatQuete.Statut.EN_COURS, "commencer passe la quête en cours")

	quete.avancer_etape()
	quete.avancer_etape()
	_verifier(not quete.est_terminee(), "la quête n'est pas finie après 2 étapes sur 3")

	quete.avancer_etape()
	_verifier(quete.est_terminee(), "la quête est finie après la 3e étape")

	_verifier(quete.donner_recompense(), "la récompense est donnée la première fois")
	_verifier(not quete.donner_recompense(), "la récompense n'est PAS redonnée une deuxième fois")
	_verifier(quete.recompense_donnee, "le drapeau recompense_donnee reste vrai")

	_verifier(gestionnaire.obtenir_quete("inexistante") == null, "une quête jamais enregistrée renvoie null")


# -----------------------------------------------------------------------
# Personnage générique (identité, PV, mana, équipement, sorts — sans
# aucun inventaire : exactement ce qu'un futur PNJ réutilisera)
# -----------------------------------------------------------------------
func _tester_personnage_generique() -> void:
	print("\n-- Personnage (générique, pour joueur ET futurs PNJ) --")
	var perso := Personnage.new("Gardien", 5, 40, 20)

	_verifier(perso.obtenir_nom() == "Gardien", "le nom initial est pris en compte")
	_verifier(perso.obtenir_pv() == 40 and perso.obtenir_pv_max() == 40, "les PV démarrent au maximum")
	_verifier(perso.est_vivant(), "un personnage neuf est vivant")

	# Un Array sert de "boîte" mutable pour le test : une lambda GDScript
	# capture les variables locales PAR VALEUR (figées à sa création), donc
	# affecter dernier_pv directement ne serait jamais vu ici. Le contenu
	# d'un Array, lui, reste partagé.
	var pv_recus := [-1, -1]
	perso.pv_change.connect(func(pv: int, pv_max: int) -> void:
		pv_recus[0] = pv
		pv_recus[1] = pv_max
	)

	perso.modifier_pv(-15)
	_verifier(perso.obtenir_pv() == 25, "les dégâts réduisent bien les PV")
	_verifier(pv_recus[0] == 25 and pv_recus[1] == 40, "le signal pv_change transmet les bonnes valeurs")

	perso.modifier_pv(-1000)
	_verifier(perso.obtenir_pv() == 0, "les PV ne descendent jamais sous 0")
	_verifier(not perso.est_vivant(), "un personnage à 0 PV n'est plus vivant")

	perso.modifier_pv(1000)
	_verifier(perso.obtenir_pv() == perso.obtenir_pv_max(), "les PV ne dépassent jamais le maximum")

	perso.modifier_mana(-5)
	_verifier(perso.obtenir_mana() == 15, "la mana diminue correctement")
	perso.modifier_mana(-1000)
	_verifier(perso.obtenir_mana() == 0, "la mana ne descend jamais sous 0")
	perso.modifier_mana(1000)
	_verifier(perso.obtenir_mana() == perso.obtenir_mana_max(), "la mana ne dépasse jamais le maximum")

	# Un Personnage générique s'équipe et apprend des sorts directement,
	# sans AUCUN inventaire : c'est ce dont un futur PNJ a besoin.
	_verifier(perso.equipement.equiper_objet("arme", "hache_de_garde"), "un Personnage générique s'équipe sans inventaire")
	_verifier(perso.equipement.retirer_objet("arme") == "hache_de_garde", "retirer_objet confirme l'objet équipé")

	var sort := Sort.new("coup_puissant", "Coup puissant", 5, 3.0)
	perso.sorts.apprendre_sort(sort)
	_verifier(perso.sorts.connait("coup_puissant"), "un Personnage générique connaît ses sorts")


# -----------------------------------------------------------------------
# Joueur (inventaire + équipement synchronisés)
# -----------------------------------------------------------------------
func _tester_joueur() -> void:
	print("\n-- Joueur (inventaire et équipement synchronisés) --")
	var joueur := Joueur.new()

	_verifier(not joueur.equiper("arme", "epee_rouillee"), "équiper un objet absent de l'inventaire échoue")

	joueur.inventaire.ajouter("epee_rouillee", 1)
	_verifier(joueur.equiper("arme", "epee_rouillee"), "équiper un objet présent dans l'inventaire réussit")
	_verifier(joueur.inventaire.compter("epee_rouillee") == 0, "l'objet équipé a quitté l'inventaire")
	_verifier(joueur.personnage.equipement.obtenir("arme") == "epee_rouillee", "l'équipement du joueur reflète l'objet équipé")

	joueur.inventaire.ajouter("hache_de_guerre", 1)
	_verifier(joueur.equiper("arme", "hache_de_guerre"), "remplacer l'arme équipée réussit")
	_verifier(joueur.inventaire.compter("epee_rouillee") == 1, "l'ancienne arme revient dans l'inventaire au remplacement")
	_verifier(joueur.inventaire.compter("hache_de_guerre") == 0, "la nouvelle arme quitte l'inventaire")

	_verifier(joueur.desequiper("arme"), "déséquiper l'arme réussit")
	_verifier(joueur.inventaire.compter("hache_de_guerre") == 1, "l'arme déséquipée revient dans l'inventaire")
	_verifier(not joueur.desequiper("arme"), "déséquiper un emplacement déjà vide échoue")

	_verifier(not joueur.equiper("tete", "x"), "équiper dans un emplacement inconnu échoue aussi via Joueur")

	joueur.free()  # Joueur hérite de Node : pas libéré tout seul comme un RefCounted.


# -----------------------------------------------------------------------
# Classes, type des capacités et dépense de mana
# -----------------------------------------------------------------------
func _tester_classes_et_mana() -> void:
	print("\n-- Classes et mana --")
	var mj := Personnage.depuis_classe("Testeur", "mj")
	_verifier(mj.obtenir_classe() == "mj", "le personnage a la classe MJ")
	_verifier(mj.obtenir_pv() == 100 and mj.obtenir_pv_max() == 100, "MJ : 100 points de vie")
	_verifier(mj.obtenir_mana() == 1000 and mj.obtenir_mana_max() == 1000, "MJ : 1000 de mana")
	_verifier(
		mj.sorts.obtenir_barre() == ["coup_rapide", "coup_puissant", "dash", "lancer_poignards", "boule_de_feu", "foudre"],
		"MJ : les 6 capacités remplissent la barre"
	)
	var coup := mj.sorts.obtenir_sort("coup_rapide")
	_verifier(coup.cout_mana == 10, "le coup rapide coûte 10 de mana")
	_verifier(coup.type == Sort.TYPE_PHYSIQUE, "le coup rapide est physique")
	_verifier(
		Sort.depuis_dictionnaire(Sort.new("eclair", "Éclair", 1, 1.0, Sort.TYPE_MAGIQUE).vers_dictionnaire()).type
		== Sort.TYPE_MAGIQUE,
		"le type magique survit à un aller-retour"
	)

	_verifier(mj.depenser_mana(coup.cout_mana) and mj.obtenir_mana() == 990, "attaquer retire 10 de mana")
	mj.definir_mana(5)
	_verifier(not mj.depenser_mana(10) and mj.obtenir_mana() == 5, "attaque refusée sans assez de mana")
	mj.modifier_mana(-1000)
	_verifier(mj.obtenir_mana() == 0, "la mana ne passe jamais sous zéro")

	mj.definir_pv(1)
	mj.restaurer_tout()
	_verifier(mj.obtenir_pv() == 100 and mj.obtenir_mana() == 1000, "restaurer_tout remet tout au maximum")

	var joueur := Joueur.new()
	_verifier(joueur.personnage.obtenir_classe() == "mj", "le joueur démarre en MJ")
	joueur.free()


# -----------------------------------------------------------------------
# Sauvegarde : absence, aller-retour complet, fichier corrompu
# -----------------------------------------------------------------------
func _tester_sauvegarde() -> void:
	print("\n-- Sauvegarde --")
	var sauvegarde := _nouvelle_sauvegarde()

	# Nettoyage préalable : on part d'un état propre, sans fichier existant.
	_supprimer_si_present(CHEMIN_TEST)
	_supprimer_si_present(CHEMIN_TEST + ".tmp")

	# --- Cas 1 : aucune sauvegarde n'existe (premier lancement) -----------
	var joueur_vierge := Joueur.new()
	var resultat_absent := sauvegarde.charger(joueur_vierge)
	_verifier(not resultat_absent["existe"], "aucun fichier détecté au premier lancement")
	_verifier(not resultat_absent["reussite"], "charger échoue proprement si rien n'existe")
	_verifier(resultat_absent["raison"] == "aucune_sauvegarde", "la raison de l'échec est explicite")

	# --- Cas 2 : aller-retour complet --------------------------------------
	var joueur := Joueur.new()
	joueur.personnage.definir_nom("Alaric")
	joueur.personnage.definir_niveau(4)
	# definir_pv_max() ne remonte jamais les PV courants tout seul (monter
	# de niveau n'est pas censé soigner automatiquement) : on fixe donc les
	# PV courants explicitement avant de leur appliquer des dégâts.
	joueur.personnage.definir_pv_max(30)
	joueur.personnage.definir_pv(30)
	joueur.personnage.modifier_pv(-5)      # 30 -> 25
	joueur.personnage.definir_mana_max(15)
	joueur.personnage.definir_mana(15)
	joueur.personnage.modifier_mana(-3)    # 15 -> 12

	joueur.inventaire.ajouter("obj_0004", 3)
	joueur.inventaire.ajouter("obj_0002", 1)
	joueur.inventaire.ajouter("obj_0003", 1)
	joueur.equiper("arme", "obj_0003")

	var quete := joueur.quetes.enregistrer_quete("trouver_champignons", 3)
	quete.commencer()
	quete.avancer_etape()
	quete.avancer_etape()
	quete.avancer_etape()
	quete.donner_recompense()

	var position_depart := Vector3(12.5, 0.0, -8.25)
	_verifier(sauvegarde.sauvegarder(position_depart, joueur), "sauvegarder() réussit")

	var joueur_relu := Joueur.new()
	var resultat_relu := sauvegarde.charger(joueur_relu)

	_verifier(resultat_relu["existe"], "le fichier existe après une sauvegarde")
	_verifier(resultat_relu["reussite"], "charger() réussit après une sauvegarde valide")
	_verifier(resultat_relu["position"].is_equal_approx(position_depart), "la position relue correspond")

	_verifier(joueur_relu.personnage.obtenir_nom() == "Alaric", "le nom est bien relu")
	_verifier(joueur_relu.personnage.obtenir_niveau() == 4, "le niveau est bien relu")
	_verifier(
		joueur_relu.personnage.obtenir_pv() == 25 and joueur_relu.personnage.obtenir_pv_max() == 30,
		"les PV sont bien relus"
	)
	_verifier(
		joueur_relu.personnage.obtenir_mana() == 12 and joueur_relu.personnage.obtenir_mana_max() == 15,
		"la mana est bien relue"
	)
	_verifier(joueur_relu.inventaire.compter("obj_0004") == 3, "l'inventaire (champignons) est bien relu")
	_verifier(joueur_relu.inventaire.compter("obj_0003") == 0, "l'épée équipée n'est pas dans l'inventaire relu")
	_verifier(joueur_relu.personnage.equipement.obtenir("arme") == "obj_0003", "l'équipement (arme) est bien relu")
	_verifier(joueur_relu.personnage.sorts.connait("coup_rapide"), "la capacité connue est bien relue")
	_verifier(
		joueur_relu.personnage.sorts.obtenir_barre() == joueur.personnage.sorts.obtenir_barre(),
		"la barre de sorts est bien relue"
	)

	var quete_relue := joueur_relu.quetes.obtenir_quete("trouver_champignons")
	_verifier(quete_relue != null and quete_relue.est_terminee(), "la quête relue est bien terminée")
	_verifier(quete_relue.recompense_donnee, "le drapeau récompense survit à la sauvegarde")
	_verifier(not quete_relue.donner_recompense(), "la récompense relue ne peut toujours pas être redonnée")

	# --- Cas 3 : fichier corrompu -------------------------------------------
	var fichier := FileAccess.open(CHEMIN_TEST, FileAccess.WRITE)
	fichier.store_string("ceci n'est pas du JSON valide du tout")
	fichier.close()

	var joueur_corrompu := Joueur.new()
	var resultat_corrompu := sauvegarde.charger(joueur_corrompu)
	_verifier(resultat_corrompu["existe"], "le fichier corrompu est détecté comme existant")
	_verifier(not resultat_corrompu["reussite"], "charger() refuse un fichier corrompu sans planter")
	_verifier(joueur_corrompu.personnage.obtenir_nom() == "Héros", "le joueur reste intact après un échec de lecture")

	# Nettoyage final : on ne laisse pas de fichier de test derrière soi.
	_supprimer_si_present(CHEMIN_TEST)
	_supprimer_si_present(CHEMIN_TEST + ".tmp")

	# Joueur et Sauvegarde héritent de Node : à libérer explicitement
	# (contrairement à Inventaire, EtatQuete... qui sont des RefCounted).
	joueur_vierge.free()
	joueur.free()
	joueur_relu.free()
	joueur_corrompu.free()
	sauvegarde.free()


# -----------------------------------------------------------------------
# Sauvegarde au format 1 (avant les classes et le type des capacités)
# -----------------------------------------------------------------------
func _tester_ancienne_sauvegarde() -> void:
	print("\n-- Ancienne sauvegarde (version 1) --")
	var sauvegarde := _nouvelle_sauvegarde()
	_ecrire_sauvegarde({
		"version": 1,
		"position": {"x": 1, "y": 2, "z": 3},
		"joueur": {"personnage": {
			"nom": "Vétéran", "niveau": 2,
			"points_de_vie": 15, "points_de_vie_max": 20, "mana": 7, "mana_max": 10,
			"sorts": {"connus": {
				"disparu": {"id": "disparu", "nom": "Vieux sort", "cout_mana": 3, "delai_recharge": 1.0},
				"coup_rapide": {"id": "coup_rapide", "nom": "Ancien nom", "cout_mana": 5, "delai_recharge": 9.0},
			}, "barre": ["disparu", "coup_rapide", "", ""]},
		}},
	})
	var joueur := Joueur.new()
	_verifier(sauvegarde.charger(joueur)["reussite"], "une sauvegarde version 1 se relit")
	var perso := joueur.personnage
	_verifier(perso.obtenir_nom() == "Vétéran" and perso.obtenir_pv() == 15, "ses valeurs sont conservées")
	_verifier(perso.obtenir_mana() == 7, "sa mana est conservée")
	_verifier(perso.obtenir_classe() == "mj", "il reçoit la classe par défaut")
	_verifier(not perso.sorts.connait("disparu"), "une capacité absente du catalogue est ignorée")
	var coup := perso.sorts.obtenir_sort("coup_rapide")
	var attendu := Catalogue.obtenir_capacite("coup_rapide")
	_verifier(
		coup.cout_mana == attendu["cout_mana"] and coup.nom == attendu["nom"],
		"coût et nom viennent du catalogue (%d, pas 5)" % coup.cout_mana
	)
	_verifier(
		perso.sorts.obtenir_barre() == ["coup_puissant", "coup_rapide", "dash", "lancer_poignards", "boule_de_feu", "foudre"],
		"la barre garde son ordre, les capacités de classe prennent les cases libres"
	)

	_tester_reequilibrage(sauvegarde)

	_ecrire_sauvegarde({"version": 99, "joueur": {}})
	_verifier(sauvegarde.charger(joueur)["raison"] == "version_incompatible", "une version inconnue est refusée")

	_supprimer_si_present(CHEMIN_TEST)
	joueur.free()
	sauvegarde.free()


# Un coût changé dans le catalogue (ici en mémoire) doit s'appliquer à une
# partie déjà enregistrée : affiché dans le carnet ET prélevé au combat.
func _tester_reequilibrage(sauvegarde: Sauvegarde) -> void:
	var joueur := Joueur.new()
	sauvegarde.sauvegarder(Vector3.ZERO, joueur)
	var ecrit: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN_TEST))
	var sorts: Dictionary = ecrit["partie"]["joueur"]["personnage"]["sorts"]
	_verifier(
		sorts["connus"] == ["coup_rapide", "coup_puissant", "dash", "lancer_poignards", "boule_de_feu", "foudre"],
		"la sauvegarde ne contient que les identifiants des capacités"
	)

	Catalogue.obtenir_capacite("coup_rapide")["cout_mana"] = 17
	var relu := Joueur.new()
	sauvegarde.charger(relu)
	var fournisseur := FournisseurJoueur.new(relu)
	var affiche: int = fournisseur.obtenir_sorts()[0]["cout_mana"]
	_verifier(affiche == 17, "coût changé après la sauvegarde : %d affiché" % affiche)
	Catalogue.recharger()
	joueur.free()
	relu.free()


# -----------------------------------------------------------------------
# Avant la version 4 : noms d'objets convertis en identifiants
# -----------------------------------------------------------------------
# Prise au Sorcier, légendaire : elle se rachète plus cher que n'importe quelle arme épique.
func _tester_le_prix_du_neant() -> void:
	var armes := Catalogue.lister_objets().filter(func(o: Dictionary) -> bool: return o.get("emplacement", "") == "arme")
	var epiques: Array = armes.map(func(o: Dictionary) -> int: return Marchand.prix_rachat(Butin.cle(o["id"], "epique")))
	for arme: Dictionary in armes:
		if "neant" in arme.get("tags", []):
			var prix := Marchand.prix_rachat(Butin.cle(arme["id"], "legendaire"))
			_verifier(prix > epiques.max(), "%s légendaire : rachetée %d, l'épique la plus chère %d" % [arme["nom"], prix, epiques.max()])


func _tester_objets_anciens() -> void:
	print("\n-- Ancienne sauvegarde : noms d'objets --")
	var sauvegarde := _nouvelle_sauvegarde()
	var casque: Dictionary = Catalogue.obtenir_objet("obj_0001")
	var dague: Dictionary = Catalogue.obtenir_objet("obj_0002")
	for version in [1, 2, 3]:
		_ecrire_sauvegarde({"version": version, "joueur": {
			"personnage": {"equipement": {"casque": casque["nom"], "arme": "epee fantome"}},
			"inventaire": {dague["nom"]: 2, "obj_0002": 1, "truc disparu": 4},
		}})
		var joueur := Joueur.new()
		sauvegarde.charger(joueur)
		_verifier(
			joueur.inventaire.vers_dictionnaire() == {"obj_0002": 3},
			"version %d, sac : %s" % [version, joueur.inventaire.vers_dictionnaire()]
		)
		_verifier(
			joueur.personnage.equipement.vers_dictionnaire() == {"casque": "obj_0001"},
			"version %d, équipement : %s" % [version, joueur.personnage.equipement.vers_dictionnaire()]
		)
		joueur.free()
	_supprimer_si_present(CHEMIN_TEST)
	sauvegarde.free()


# -----------------------------------------------------------------------
# Le sac et le profil du vrai HUD affichent le nom, pas l'identifiant
# -----------------------------------------------------------------------
func _tester_noms_affiches() -> void:
	print("\n-- Noms affichés dans le sac et le profil --")
	var joueur := Joueur.new()
	var casque: String = Catalogue.obtenir_objet("obj_0001")["nom"]
	joueur.inventaire.ajouter("obj_0001", 2)
	joueur.equiper("casque", "obj_0001")

	var hud: CanvasLayer = load("res://scenes/hud.tscn").instantiate()
	root.add_child(hud)
	await process_frame
	hud.definir_fournisseur_donnees(FournisseurJoueur.new(joueur))

	var fournisseur: FournisseurDonneesPersonnage = hud.fournisseur_donnees
	var sac := fournisseur.obtenir_inventaire()
	_verifier(sac.size() == 1 and sac[0]["nom"] == casque, "sac : %s" % [sac])

	hud._ouvrir_panneau(hud.panneau_sac)
	await process_frame
	var cases: Array = hud.grille_objets.get_children()
	_verifier(
		cases.size() == 24 and cases[0] is TextureRect and cases[0].size == Vector2(48, 48)
		and cases[0].texture.resource_path == Catalogue.obtenir_objet("obj_0001")["icone"],
		"sac : icône 48×48 de l'objet"
	)
	_verifier(
		cases[0].tooltip_text.begins_with(casque + "  x1") and cases[0].get_child(0).text == "x1",
		"sac : info-bulle « %s », quantité affichée" % cases[0].tooltip_text
	)

	hud.definir_fournisseur_donnees(BouchonDonnees.new())
	await process_frame
	cases = hud.grille_objets.get_children()
	_verifier(cases[0] is Label and cases[0].text == "Potion de soin  x3", "sans icône : le nom en texte")
	hud.definir_fournisseur_donnees(FournisseurJoueur.new(joueur))

	hud._ouvrir_panneau(hud.panneau_profil)
	await process_frame
	var lignes: Array = hud.liste_equipement_profil.get_children().map(
		func(e): return e.get_child(1).text.get_slice("\n", 0))
	_verifier(lignes.has("Casque : " + casque), "profil : %s" % [lignes])
	hud.free()
	joueur.free()


func _ecrire_sauvegarde(donnees: Dictionary) -> void:
	var fichier := FileAccess.open(CHEMIN_TEST, FileAccess.WRITE)
	fichier.store_string(JSON.stringify(donnees))
	fichier.close()


# -----------------------------------------------------------------------
# Régénération : 5 s sans combat, puis 5 points par seconde
# -----------------------------------------------------------------------
func _tester_regeneration() -> void:
	print("\n-- Régénération --")
	var perso := Personnage.depuis_classe("Testeur", "mj")
	var regen := Regeneration.new()
	regen.personnage = perso
	root.add_child(regen)
	# add_child n'appelle pas encore _ready pendant _initialize.
	if not regen.is_node_ready():
		regen._ready()

	perso.modifier_pv(-50)
	perso.depenser_mana(100)
	regen.avancer_temps(4.9)
	_verifier(perso.obtenir_pv() == 50 and perso.obtenir_mana() == 900, "rien avant 5 secondes")
	regen.avancer_temps(0.1)
	_verifier(perso.obtenir_pv() == 50, "rien à 5 secondes pile")
	regen.avancer_temps(1.0)
	_verifier(perso.obtenir_pv() == 55 and perso.obtenir_mana() == 905, "+5 PV et +5 mana en 1 seconde")
	for i in 120:
		regen.avancer_temps(1.0 / 60.0)
	_verifier(perso.obtenir_pv() == 65 and perso.obtenir_mana() == 915, "+10 en 120 images de 1/60 s")

	perso.modifier_pv(-5)
	regen.avancer_temps(4.9)
	_verifier(perso.obtenir_pv() == 60 and perso.obtenir_mana() == 915, "des dégâts interrompent la remontée")
	regen.avancer_temps(1.1)
	_verifier(perso.obtenir_pv() == 65, "elle reprend 5 secondes après les dégâts")

	perso.depenser_mana(10)
	regen.avancer_temps(4.9)
	_verifier(perso.obtenir_mana() == 910, "payer une capacité interrompt aussi la remontée")

	regen.avancer_temps(1.0)
	regen.signaler_combat()
	var pv_avant := perso.obtenir_pv()
	regen.avancer_temps(4.9)
	_verifier(perso.obtenir_pv() == pv_avant, "signaler_combat() relance l'attente")

	regen.avancer_temps(1000.0)
	_verifier(perso.obtenir_pv() == 100 and perso.obtenir_mana() == 1000, "jamais au-dessus du maximum")
	regen.free()


# -----------------------------------------------------------------------
# Mort : retour au SpawnPoint de la vraie scène principale
# -----------------------------------------------------------------------
func _tester_retour_au_spawn() -> void:
	print("\n-- Retour au spawn (scenes/main.tscn) --")
	var scene: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(scene)
	await process_frame

	var corps: CharacterBody3D = scene.get_node("Player")
	var spawn: Node3D = scene.get_node("SpawnPoint")
	var perso: Personnage = corps.get_node("Regeneration").personnage

	corps.global_position = Vector3(40, 10, -30)
	perso.depenser_mana(300)
	perso.modifier_pv(-99)
	await process_frame
	_verifier(corps.global_position.distance_to(spawn.global_position) > 10.0, "à 1 PV, le joueur ne bouge pas")

	var pv_annonces: Array = []
	perso.pv_change.connect(func(pv: int, _max: int) -> void: pv_annonces.append(pv))
	perso.modifier_pv(-500)
	await process_frame
	await process_frame
	var ecart: Vector3 = corps.global_position - spawn.global_position
	_verifier(Vector2(ecart.x, ecart.z).length() < 0.01 and absf(ecart.y) < 0.5, "à 0 PV, retour au SpawnPoint")
	_verifier(perso.obtenir_pv() == 100 and perso.obtenir_mana() == 1000, "PV et mana au maximum")
	_verifier(pv_annonces == [0, 100], "les abonnés reçoivent 0 puis 100, dans cet ordre")
	scene.free()
