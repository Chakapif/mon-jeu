extends SceneTree
## =============================================================================
## test_rythme_armes.gd — Dague rapide, épée moyenne, hache lente
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_rythme_armes.gd
## De vrais combats, touche 1 dès qu'elle est prête et arme qui frappe seule, avec
## et sans le rythme : dégâts en 10 s, coups et secondes pour un squelette puis
## pour cinq. Affiche le tableau.

const ForceDesSorts := preload("res://scripts/force_des_sorts.gd")
const Regle := preload("res://scripts/regle_degats.gd")
const VieSelonNiveau := preload("res://scripts/vie_selon_niveau.gd")
const Butin := preload("res://scripts/butin.gd")
const CarteHeritiere := preload("res://scripts/carte_heritiere.gd")
const ARMES := ["dague", "epee", "hache"]
const SYSTEME := "rythme_des_armes"
## Devant le héros : la cible, puis ses voisins (degrés), à DISTANCE.
const PLACES := [0.0, 30.0, -30.0, 60.0, -60.0]
const DISTANCE := 1.8
const DUREE_MAX_S := 40.0

var _echecs := 0
var _scene: Node
var _joueur: CharacterBody3D
var _combat: Node
var _p: Personnage
var _coups := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _images(nombre: int) -> void:
	for i in nombre:
		await physics_frame
	await process_frame


func _lancer() -> void:
	Catalogue.choisir_reglages("")
	var coup := Catalogue.obtenir_capacite("coup_puissant")
	_verifier(Catalogue.capacite_selon_arme("coup_puissant", "hache") == coup, "carte de jeu : rien ne change")
	CarteHeritiere.preparer()
	Catalogue.choisir_reglages("essai")
	var frappes := Regle.attaques().filter(func(a) -> bool: return a["effet"] == "frappe")
	_verifier(not frappes.is_empty() and frappes.all(func(a) -> bool:
		return ARMES.all(func(arme) -> bool: return Catalogue.au_rythme_de_l_arme(a, arme) == a)),
		"une carte qui reprend les réglages d'essai (Jeanzantest) : rien ne change non plus")
	CarteHeritiere.ranger()
	_verifier(Catalogue.lister_erreurs().is_empty(), "données valides %s" % [Catalogue.lister_erreurs()])
	_donnees()
	_scene = load("res://scenes/essai.tscn").instantiate()
	root.add_child(_scene)
	current_scene = _scene
	await _images(20)
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)
	Catalogue.forcer_systeme(Regle.TOUCHE_1, false)  # l'outil de test remplacerait le balayage
	_joueur = _scene.get_node("Player")
	_combat = _joueur.get_node("CombatJoueur")
	_p = root.get_node("Joueur").personnage
	_combat.capacite_appliquee.connect(func(_c: Dictionary) -> void: _coups += 1)
	_automatique().frappe.connect(func(_e: Node, _d: int) -> void: _coups += 1)
	_joueur.global_position = Vector3(30.0, 1.0, -20.0)
	await _images(60)
	_info_bulles()
	await _dix_secondes()
	await _contre_un_ennemi_qui_revient()
	_coups_au_rythme_fixe()
	await _qui_est_balaye()
	await _combats()
	_scene.free()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _automatique() -> Node:
	for enfant in _combat.get_children():
		if enfant.has_signal("frappe"):
			return enfant
	return null


# --- Les données ---------------------------------------------------------------

func _donnees() -> void:
	print("\n-- Chaque arme reste dans la règle des dégâts --")
	var contact := Regle.attaques().filter(func(a) -> bool: return a["effet"] == "frappe")
	for arme: String in ARMES:
		for attaque: Dictionary in contact:
			var a := Catalogue.au_rythme_de_l_arme(attaque, arme)
			_verifier(Regle.dans_la_regle(a), "%s, %s : %d toutes les %.1f s (la règle donne %.0f)" % [
				arme, a["nom"], a["degats"], a["delai_recharge"], Regle.attendu(a)])
	var gestes := ARMES.map(func(arme): return Catalogue.capacite_selon_arme("coup_puissant", arme))
	_verifier(gestes[0]["degats"] < gestes[1]["degats"] and gestes[1]["degats"] < gestes[2]["degats"]
		and gestes[0]["delai_recharge"] < gestes[1]["delai_recharge"]
		and gestes[1]["delai_recharge"] < gestes[2]["delai_recharge"], "dague rapide et faible, épée moyenne, hache lente et forte")
	_verifier(gestes[2]["duree_action"] == gestes[1]["duree_action"] and gestes[2]["delai_impact"] == gestes[1]["delai_impact"],
		"le geste de la hache n'est pas ralenti")
	_verifier(gestes[0]["recul"] > float(Catalogue.reglages_controles()["repousser"]["petit_recul_m"])
		and gestes[2]["recul"] > gestes[1]["recul"], "recul : %.1f m, %.1f m, %.1f m" % [
			gestes[0]["recul"], gestes[1]["recul"], gestes[2]["recul"]])
	_verifier(Catalogue.au_rythme_de_l_arme(Catalogue.obtenir_capacite("foudre"), "hache") == Catalogue.obtenir_capacite("foudre"),
		"un sort ne dépend pas du rythme de l'arme")
	_sorts_contre_hache()


# Sur cinq ennemis, incanter doit encore valoir la peine à la hache.
func _sorts_contre_hache() -> void:
	var cinq := func(capacite: Dictionary, part: float) -> Dictionary:
		return capacite.merged({"degats": capacite["degats"] * (1.0 + 4.0 * part)}, true)
	var hache := Catalogue.capacite_selon_arme("coup_puissant", "hache")
	var part: float = hache["balayage"]
	var gestes := [cinq.call(hache, part)]
	var sorts := [cinq.call(Catalogue.obtenir_capacite("boule_de_feu"), 1.0), Catalogue.obtenir_capacite("foudre")]
	var auto := roundi(Catalogue.reglage("auto_attaque_degats") * (1.0 + 4.0 * part))
	var par_s := []
	for fiches: Array in [gestes, gestes + sorts]:
		var compte := {}
		var barre := VieSelonNiveau.enchainer(fiches, 60.0, compte, auto)
		par_s.append((barre + auto * (60.0 - compte.get("incantation_s", 0.0))) / 60.0)
	_verifier(par_s[1] >= par_s[0] * 1.15, "cinq ennemis, hache : %.0f par seconde sans incanter, %.0f avec les sorts" % par_s)


func _info_bulles() -> void:
	print("\n-- Ce que lit le joueur --")
	var donnees = _scene.get_node("Hud").fournisseur_donnees
	for arme: String in ARMES:
		_equiper(arme, "commun")
		var texte := " / ".join(PackedStringArray(donnees._effets(Catalogue.obtenir_objet(arme))))
		var coup: Dictionary = root.get_node("Joueur").capacite("coup_puissant")
		var attendu := _p.degats_de(coup["degats"], _p.bonus_de_degats())
		var part := roundi(100.0 * attendu / root.get_node("Joueur").attaque_automatique())
		_verifier(donnees._detail_du_sort("coup_puissant") == "Dégâts : %d %% de ton attaque, soit %d" % [part, attendu] and absf(part - ForceDesSorts.pour_cent("coup_puissant", "contact")) <= 6.0
			and texte.contains("Balayage") == (coup["balayage"] > 0.0), "%s : « %s » ; coup puissant « %s »" % [
				arme, texte, donnees._detail_du_sort("coup_puissant")])


# --- De vrais combats ----------------------------------------------------------

func _equiper(arme: String, rarete: String) -> void:
	_p.equipement.equiper_objet("arme", Butin.cle(arme, rarete, 1))


func _groupe(nombre: int, vie := 0) -> Array:
	var devant := _joueur.devant() as Vector3
	var groupe := []
	for i in nombre:
		var ennemi: CharacterBody3D = load("res://scenes/ennemi.tscn").instantiate()
		ennemi.id_pnj = "squelette_guerrier"
		ennemi.set_meta("poste_bulle", true)
		_scene.add_child(ennemi)
		ennemi.set_physics_process(false)
		ennemi.niveaux_donnes = 0
		ennemi.global_position = _joueur.global_position + devant.rotated(Vector3.UP, deg_to_rad(PLACES[i])) * DISTANCE
		if vie > 0:
			ennemi.personnage.definir_pv_max(vie)
			ennemi.personnage.restaurer_tout()
		groupe.append(ennemi)
	return groupe


# La touche 1 dès qu'elle est prête ; l'ennemi suivant dès que la cible tombe.
# Renvoie [coups, secondes].
func _tuer(groupe: Array, duree_max := DUREE_MAX_S) -> Array:
	await _images(200)  # les recharges sont finies
	_coups = 0
	var images := 0
	var ciblage := _joueur.get_node("Ciblage")
	while images < duree_max * 60.0:
		var debout := groupe.filter(func(e) -> bool: return is_instance_valid(e) and e.est_vivant())
		if debout.is_empty():
			break
		if ciblage.cible_actuelle() == null or images == 0:
			ciblage.attaquer(debout[0])
		_p.restaurer_tout()
		_combat.lancer("coup_puissant")
		await physics_frame
		images += 1
	return [_coups, images / 60.0]


func _perdu(ennemi: Node) -> int:
	return ennemi.personnage.obtenir_pv_max() - ennemi.personnage.obtenir_pv()


func _liberer(groupe: Array) -> void:
	_joueur.get_node("Ciblage").perdre()
	for ennemi in groupe:
		if is_instance_valid(ennemi):
			ennemi.free()


func _dix_secondes() -> void:
	print("\n-- Une cible, dix secondes, arme commune puis légendaire --")
	var lignes: Array[String] = []
	var ecouter := func(ligne: String) -> void:
		if ligne.contains("rythme de l'arme"):
			lignes.append(ligne)
	root.get_node("Debug").ligne_notee.connect(ecouter)
	for rarete in ["commun", "legendaire"]:
		var totaux := []
		for arme: String in ARMES:
			_equiper(arme, rarete)
			var cible := _groupe(1, 1000000)
			var bilan: Array = await _tuer(cible, 10.0)
			totaux.append(_perdu(cible[0]))
			print("       %s, %s : %d dégâts en %d coups" % [arme, rarete, totaux[-1], bilan[0]])
			_liberer(cible)
		_verifier(totaux.min() > 0 and totaux.max() <= totaux.min() * 1.15,
			"%s : les trois armes se valent (%d, %d, %d)" % [rarete, totaux[0], totaux[1], totaux[2]])
	root.get_node("Debug").ligne_notee.disconnect(ecouter)
	var fiche: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://scripts/bdd/data/fiches_essais/rythme_des_armes.json"))
	var trace := RegEx.create_from_string(fiche["trace"])
	_verifier(lignes.size() == 6 and lignes.filter(func(l: String) -> bool: return trace.search(l) != null).size() == 4,
		"au journal, une ligne par arme prise en main : %s" % ["" if lignes.is_empty() else lignes[-1]])


# Il est poussé, il revient : la dague ne doit pas y perdre plus que les autres.
func _contre_un_ennemi_qui_revient() -> void:
	print("\n-- Un guerrier qui marche, repoussé par les coups, trois fois vingt secondes --")
	var totaux := []
	for arme: String in ARMES:
		totaux.append(0)
		_equiper(arme, "commun")
		for essai in 3:  # le hasard des critiques pèse trop sur un seul combat
			var cible := _groupe(1, 1000000)
			cible[0]._joueur = _joueur
			cible[0].set_physics_process(true)
			var bilan: Array = await _tuer(cible, 20.0)
			totaux[-1] += _perdu(cible[0])
			print("       %s : %d dégâts en %d coups" % [arme, _perdu(cible[0]), bilan[0]])
			_liberer(cible)
	_verifier(totaux.min() > 0 and totaux.max() <= totaux.min() * 1.25,
		"les trois armes se valent encore (%d, %d, %d)" % totaux)


# Une mise à mort et le coup brutal : les mêmes avec toutes les armes, sans balayage.
func _coups_au_rythme_fixe() -> void:
	print("\n-- Les coups au rythme fixe --")
	for id: String in ["mise_a_mort", "mise_a_mort_pied", "coup_brutal_chevalier"]:
		var fiche := Catalogue.obtenir_capacite(id)
		_verifier(fiche.get("rythme_fixe", false) and ["dague", "epee", "hache"].all(func(arme: String) -> bool:
			return Catalogue.capacite_selon_arme(id, arme) == fiche), "%s : le même coup avec la dague, l'épée et la hache" % id)


func _qui_est_balaye() -> void:
	print("\n-- Un seul coup de hache légendaire sur un groupe --")
	_equiper("hache", "legendaire")
	var groupe := _groupe(5)
	var dos: CharacterBody3D = _groupe(1)[0]
	dos.global_position = _joueur.global_position - _joueur.devant() * DISTANCE
	await _images(200)
	_joueur.get_node("Ciblage").choisir(groupe[0])
	_combat.lancer("coup_puissant")
	await _images(60)
	_automatique().engagee = false
	var pertes := groupe.map(_perdu)
	var vie: int = groupe[0].personnage.obtenir_pv_max()
	_verifier(pertes[0] > 3 * pertes[1] and pertes[1] > 0 and pertes.slice(1).min() == pertes.slice(1).max(),
		"la cible perd %d, chaque voisin %d, sur %d PV" % [pertes[0], pertes[1], vie])
	_verifier(pertes[0] < vie, "personne ne tombe en un coup")
	_verifier(_perdu(dos) == 0, "celui qui est derrière le héros n'a rien")
	groupe.append(dos)
	_liberer(groupe)
	groupe = _groupe(3)
	Catalogue.forcer_systeme(Regle.TOUCHE_1, true)
	_combat._en_cours = Regle.touche_1(Catalogue.capacite_selon_arme("coup_puissant", "hache"))
	_combat._frapper(groupe[0])
	_combat._en_cours = {}
	Catalogue.forcer_systeme(Regle.TOUCHE_1, false)
	pertes = groupe.map(_perdu)
	_verifier(pertes[0] > 0 and pertes.min() == pertes.max(),
		"touche 1 en zone allumée : elle remplace le balayage, sans s'y ajouter %s" % [pertes])
	_liberer(groupe)


func _combats() -> void:
	print("\n-- Combien de coups, combien de secondes (squelette guerrier du même niveau) --")
	print("| Arme | Un squelette, avant | après | Cinq squelettes, avant | après |\n|---|---|---|---|---|")
	var cinq := {}
	for rarete in ["commun", "legendaire"]:
		for arme: String in ARMES:
			var cases := []
			for nombre in [1, 5]:
				for allume in [false, true]:
					Catalogue.forcer_systeme(SYSTEME, allume)
					_equiper(arme, rarete)
					var groupe := _groupe(nombre)
					var bilan: Array = await _tuer(groupe)
					_liberer(groupe)
					cases.append("%d coups, %.1f s" % bilan)
					if nombre == 5 and allume:
						cinq[arme + rarete] = bilan
					if nombre == 1 and allume:
						_seul(arme, rarete, bilan)
			print("| %s %s | %s |" % [arme, rarete, " | ".join(PackedStringArray(cases))])
		_verifier(cinq["hache" + rarete][1] < cinq["epee" + rarete][1] and cinq["epee" + rarete][1] < cinq["dague" + rarete][1],
			"%s, un groupe : la hache d'abord, puis l'épée, puis la dague" % rarete)
		_verifier(cinq["hache" + rarete][0] >= 4 and cinq["hache" + rarete][1] >= 4.0,
			"%s : la hache ne vide plus un groupe d'un coup (%d coups, %.1f s)" % ([rarete] + cinq["hache" + rarete]))


func _seul(arme: String, rarete: String, bilan: Array) -> void:
	if bilan[0] < 2 or bilan[1] > 6.0:
		_verifier(false, "%s %s : un squelette en %d coups, %.1f s" % [arme, rarete, bilan[0], bilan[1]])
