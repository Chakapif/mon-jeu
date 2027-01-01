extends SceneTree
## =============================================================================
## test_journal_combat.gd — Chaque coup a sa ligne, la vie tombe juste, et chaque
## essai laisse sa trace
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_journal_combat.gd
## Voir debug_combat.gd.

const RegleDegats := preload("res://scripts/regle_degats.gd")
const Cartes := preload("res://scripts/cartes.gd")
const Bonus := preload("res://scripts/boss_final/ossature/bonus_elements.gd")

var _nb := 0
var _echecs := 0
var _debug: Node
var _journal: Node
var _module: Node
var _joueur: CharacterBody3D
var _heros: Personnage
var _combat: Node
var _ici: Vector3
var _vie_au_depart := 0
var _lues := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	_debug = root.get_node("Debug")
	_heros = root.get_node("Joueur").personnage
	_journal = load("res://scripts/debug_log.gd").new()
	_journal.nb_logs_a_conserver = 0  # n'efface aucun ancien fichier
	_journal.verbosite = "normal"
	_journal.categories_actives = ["collisions"] as Array[String]
	root.add_child(_journal)
	_debug._modules["log"] = _journal
	for nom in ["combat", "ennemis"]:
		var module: Node = load("res://scripts/debug_%s.gd" % nom).new()
		root.add_child(module)
		_debug._modules[nom] = module
	_module = _debug._modules["combat"]
	await process_frame
	_vie_au_depart = _heros.obtenir_pv()
	for carte in ["jeu", "essai"]:
		await _ouvrir(carte)
		await _tester_les_coups_recus()
		await _tester_les_coups_donnes()
		await _tester_les_coups_en_plus()
		await _tester_les_soins()
	await _tester_les_traces()
	_tester_le_signal()
	await _tester_les_boss()
	await _tester_le_feu()
	await _tester_les_contacts()
	await _mesurer_un_combat()
	_tester_le_compte()
	_mesurer_une_explosion()
	await _remettre_debout()
	await _bruler(10, "ogre#9", "acide", 1)
	var deja := _lues
	var fichiers: Array = [_journal._chemin_fichier, _module.chemin]
	for nom in ["ennemis", "combat", "log"]:
		_debug._modules[nom].free()
		_debug._modules.erase(nom)
	var restes := Array(FileAccess.get_file_as_string(fichiers[1]).split("\n", false)).slice(deja).map(
		func(l: String) -> Dictionary: return JSON.parse_string(l))
	_verifier(_coups(restes) == 10, "le jeu se ferme dans le feu : les dix coups y sont %s" % [restes])
	for fichier: String in fichiers:
		DirAccess.remove_absolute(fichier)
	print("\nBilan : %d / %d tests réussis" % [_nb - _echecs, _nb])
	quit(1 if _echecs > 0 else 0)


func _verifier(condition: bool, intitule: String) -> void:
	_nb += 1
	if not condition:
		_echecs += 1
	print(("[OK]    " if condition else "[ECHEC] ") + intitule)


func _ouvrir(carte: String) -> void:
	print("\n-- Carte : %s --" % carte)
	# Chaque dragon seul, avec ses coups qui tuent ; à deux : test_duel_dragons.gd, « journal ».
	Catalogue.choisir_reglages(Cartes.CARTES[carte]["reglages"])
	root.get_node("Joueur").relire_donnees()  # ce que la carte fait quand elle change de réglages (main.gd)
	Catalogue.forcer_systeme("duel_dragons", false)
	change_scene_to_file(Cartes.CARTES[carte]["scene"])
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.is_node_ready() and i > 10:
			break
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)  # la carte reste, après une mort
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)
	Catalogue.forcer_systeme("coups_plafonnes", false)  # les coups entiers ; plafonnés : test_dragons_un_coup.gd
	for groupe in ["postes_ennemis", "vagues"]:
		for noeud in get_nodes_in_group(groupe):
			noeud.set_physics_process(false)
	for ennemi in get_nodes_in_group("ennemis"):
		ennemi.process_mode = Node.PROCESS_MODE_DISABLED
	_joueur = current_scene.get_node("Player")
	_combat = _joueur.get_node("CombatJoueur")
	_combat.sans_recharge = true  # ni attente ni incantation
	_joueur.set_physics_process(false)
	_joueur.get_node("Regeneration").set_physics_process(false)
	_ici = _joueur.global_position
	await _attendre(0.5)
	var carte_notee := _nouvelles().filter(func(l: Dictionary) -> bool: return l["quoi"] == "carte")
	_verifier(carte_notee.size() == 1 and carte_notee[0]["nom"] == carte
		and carte_notee[0]["combat_fini_apres_s"] == 5.0, "la carte et la durée du combat sont notées")


func _attendre(secondes: float) -> void:
	for i in roundi(secondes * 60.0):
		await physics_frame


func _attendre_que(condition: Callable, secondes := 10.0) -> bool:
	for i in roundi(secondes * 60.0):
		if condition.call():
			return true
		await physics_frame
	return false


func _faire_venir(id: String, ecart: Vector3, actif := false) -> CharacterBody3D:
	var ennemi: CharacterBody3D = load("res://scenes/ennemi.tscn").instantiate()
	ennemi.id_pnj = id
	ennemi.set_meta("poste_bulle", true)
	current_scene.add_child(ennemi)
	ennemi.global_position = _joueur.global_position + ecart
	ennemi.poste = ennemi.global_position
	if not actif:
		ennemi.process_mode = Node.PROCESS_MODE_DISABLED
	return ennemi


func _toutes() -> Array:
	_module._ecrire()
	_module._fichier.flush()
	return Array(FileAccess.get_file_as_string(_module.chemin).split("\n", false)).map(
		func(l: String) -> Dictionary: return JSON.parse_string(l))


## Les lignes écrites depuis le dernier appel.
func _nouvelles() -> Array:
	var lignes := _toutes().slice(_lues)
	_lues += lignes.size()
	return lignes


## La seule ligne nouvelle : [param voulu] y est, et rien d'autre n'a été noté. Sauf la
## vie des ennemis, qui suit le niveau du héros : un seul mort peut les changer tous.
func _une_ligne(voulu: Dictionary, intitule: String) -> void:
	var lignes := _nouvelles().filter(func(l: Dictionary) -> bool: return l.get("par") != "niveau du joueur")
	var bonne := lignes.size() == 1 and voulu.keys().all(func(c: String) -> bool:
		return lignes[0].get(c) == voulu[c])
	_verifier(bonne, "%s : %s" % [intitule, lignes if not bonne else lignes[0]])


func _tester_les_coups_recus() -> void:
	_heros.restaurer_tout()
	await process_frame
	_nouvelles()
	var pv := _heros.obtenir_pv()
	var ennemi := _faire_venir("squelette_bretteur", Vector3(1.5, 0.0, 0.0), true)
	await _attendre(0.1)
	await _attendre_que(func() -> bool: return _heros.obtenir_pv() < pv)
	ennemi.process_mode = Node.PROCESS_MODE_DISABLED
	_une_ligne({"quoi": "coup", "de": _debug.id_de(ennemi), "a": "joueur", "avec": "coup",
		"brut": float(ennemi._degats_du_coup()), "pris": float(pv - _heros.obtenir_pv()),
		"vie": float(_heros.obtenir_pv()), "max": float(_heros.obtenir_pv_max())}, "un coup d'ennemi")
	ennemi.free()

	# Sur la carte d'essai, le porteur de hache commence par son gros coup annoncé.
	pv = _heros.obtenir_pv()
	ennemi = _faire_venir("squelette_hache", Vector3(1.5, 0.0, 0.0), true)
	await _attendre(0.1)
	await _attendre_que(func() -> bool: return _heros.obtenir_pv() < pv)
	ennemi.process_mode = Node.PROCESS_MODE_DISABLED
	_une_ligne({"quoi": "coup", "de": _debug.id_de(ennemi), "a": "joueur",
		"avec": "gros coup" if Catalogue.systeme_actif("controles") else "coup",
		"pris": float(pv - _heros.obtenir_pv()), "vie": float(_heros.obtenir_pv())}, "le porteur de hache")

	# Une armure : le brut ne change pas, le pris baisse.
	_heros.equipement.equiper_objet("torse", "cuirasse")
	_nouvelles()
	pv = _heros.obtenir_pv()
	_debug.annoncer_attaque("ogre#9", "massue")
	_combat.recevoir_degats(100)
	_verifier(pv - _heros.obtenir_pv() < 100, "l'armure retient quelque chose")
	_une_ligne({"de": "ogre#9", "avec": "massue", "brut": 100.0, "pris": float(pv - _heros.obtenir_pv())},
		"avec une armure")
	_heros.equipement.retirer_objet("torse")
	_nouvelles()

	pv = _heros.obtenir_pv()
	_combat._blocage = {"id": "", "animation": ""}
	_combat._bouclier = 60.0
	_debug.annoncer_attaque("ogre#9", "massue")
	_combat.recevoir_degats(100)
	_combat._bouclier = 0.0
	_une_ligne({"de": "ogre#9", "brut": 100.0, "pris": 0.0, "evite": "bouclier", "vie": float(pv)}, "bouclier levé")
	_combat.stats.invincible = true
	_combat.recevoir_degats(100)
	_combat.stats.invincible = false
	_une_ligne({"pris": 0.0, "evite": "invincible", "vie": float(pv)}, "invincible")
	_combat.recevoir_degats(3)
	_une_ligne({"de": "?", "avec": "origine inconnue", "brut": 3.0}, "un coup que personne n'annonce")
	_heros.restaurer_tout()
	_nouvelles()
	_combat.stats.blesser(7)  # sans passer par combat_joueur.gd
	_une_ligne({"quoi": "coup", "de": "?", "avec": "origine inconnue", "pris": 7.0}, "une blessure directe")

	ennemi.free()
	var archer := _faire_venir("squelette_arbaletrier", Vector3(5.0, 0.0, 0.0), true)
	await _attendre(0.1)
	pv = _heros.obtenir_pv()
	await _attendre_que(func() -> bool: return _heros.obtenir_pv() < pv, 15.0)
	archer.process_mode = Node.PROCESS_MODE_DISABLED
	_une_ligne({"de": _debug.id_de(archer), "avec": "tir", "brut": float(archer._degats_du_coup())}, "un carreau")
	get_nodes_in_group("projectiles_ennemis").map(func(p: Node) -> void: p.free())
	archer.free()

	pv = _heros.obtenir_pv()
	_debug.annoncer_attaque("ogre#9", "massue")
	_combat.recevoir_degats(1000000)
	_une_ligne({"de": "ogre#9", "brut": 1000000.0, "pris": float(pv), "vie": 0.0, "mortel": true}, "le coup mortel")
	await _attendre_que(func() -> bool: return _heros.est_vivant())
	await _attendre(0.1)
	var retour := _nouvelles()
	_verifier(retour.size() == 1 and retour[0]["par"] == "retour après la mort"
		and retour[0]["vie"] == float(_heros.obtenir_pv()), "la vie rendue après la mort : %s" % [retour])
	await _attendre_que(func() -> bool: return not _joueur.get_node("RetourAuSpawn").en_cours())
	_joueur.set_physics_process(false)
	_joueur.global_position = _ici


func _tester_les_coups_donnes() -> void:
	var ennemi := _faire_venir("squelette_guerrier", Vector3(0.0, 0.0, 1.5))
	await _attendre(0.1)
	_nouvelles()
	var id: String = _debug.id_de(ennemi)
	var plein: int = ennemi.personnage.obtenir_pv()
	_combat._cible = ennemi
	_combat._cible_designee = true
	_combat._en_cours = Catalogue.obtenir_capacite("coup_rapide")
	var force: int = _combat._degats("degats")
	_combat._frapper(ennemi)
	_une_ligne({"quoi": "coup", "de": "joueur", "a": id, "avec": "coup_rapide", "brut": float(force),
		"pris": float(plein - ennemi.personnage.obtenir_pv()), "vie": float(ennemi.personnage.obtenir_pv())},
		"un coup d'épée")
	ennemi.personnage.definir_pv(1)
	_nouvelles()
	_combat._frapper(ennemi)
	_une_ligne({"a": id, "brut": float(force), "pris": 1.0, "vie": 0.0, "mortel": true}, "le coup de grâce")
	_combat._frapper(ennemi)
	_une_ligne({"a": id, "pris": 0.0, "evite": "déjà mort"}, "sur un mort")
	ennemi.free()

	var cible := _faire_venir("squelette_mage_feu", Vector3(0.0, 0.0, 6.0))
	var voisin := _faire_venir("squelette_guerrier", Vector3(1.0, 0.0, 6.0))
	await _attendre(0.1)
	_nouvelles()
	_combat._cible = cible
	_combat._en_cours = Catalogue.obtenir_capacite("boule_de_feu")
	_combat._tirer()
	await _attendre_que(func() -> bool: return get_nodes_in_group("projectiles_joueur").is_empty())
	var lignes := _nouvelles()
	var est_du_sort := func(l: Dictionary) -> bool: return l["avec"] == "boule_de_feu" and l["de"] == "joueur"
	_verifier(lignes.size() == 2 and lignes.all(est_du_sort) and lignes[0]["a"] == _debug.id_de(cible)
		and lignes[1]["a"] == _debug.id_de(voisin), "une boule de feu sur deux ennemis, deux lignes : %s" % [lignes])
	cible.free()
	voisin.free()

	var mannequin := load("res://scenes/mannequin.tscn").instantiate() as Node3D
	current_scene.add_child(mannequin)
	await _attendre(0.1)
	_nouvelles()
	_combat._en_cours = Catalogue.obtenir_capacite("coup_rapide")
	force = _combat._degats("degats")  # il a pu gagner un niveau
	_combat._frapper(mannequin)
	_une_ligne({"brut": float(force), "pris": 0.0, "evite": "mannequin"}, "le mannequin")
	mannequin.free()
	_combat._en_cours = {}
	_combat._cible = null


# Un coup qui en entraîne d'autres : la touche 1 en zone, les cadeaux des autels du boss
# final, un niveau gagné au milieu d'une zone. Et /immortel.
func _tester_les_coups_en_plus() -> void:
	_heros.restaurer_tout()
	var cible := _faire_venir("squelette_guerrier", Vector3(0.0, 0.0, 1.5))
	var voisin := _faire_venir("squelette_guerrier", Vector3(1.5, 0.0, 1.5))
	await _attendre(0.1)
	_combat.stats.blesser(20)
	_nouvelles()
	_combat._cible = cible
	_combat._cible_designee = true
	_combat._en_cours = Catalogue.obtenir_capacite("coup_rapide").merged({"attaque_1_zone": 5.0})
	var force := float(_combat._degats("degats"))
	_combat._frapper(cible)
	var lignes := _nouvelles()
	var de_la_touche_1 := func(l: Dictionary) -> bool: return l["avec"] == "coup_rapide" and l["brut"] == force and l["pris"] > 0.0
	_verifier(lignes.size() == 2 and lignes.all(de_la_touche_1) and lignes[0]["a"] == _debug.id_de(cible)
		and lignes[1]["a"] == _debug.id_de(voisin), "touche 1 en zone, la cible et son voisin : %s" % [lignes])

	var bonus := Bonus.new()
	current_scene.add_child(bonus)
	bonus.suivre([_joueur])
	bonus.donner("feu")
	bonus.donner("eau")
	_combat._en_cours = Catalogue.obtenir_capacite("coup_rapide")
	var pv := _heros.obtenir_pv()
	_combat._frapper(cible)
	bonus.free()
	lignes = _nouvelles()
	_verifier(lignes.size() == 3 and lignes[0]["avec"] == "coup_rapide" and lignes[0]["brut"] == force
		and lignes[1]["avec"] == "bonus_feu" and lignes[1]["brut"] == lignes[1]["pris"]
		and lignes[2].get("par") == "bonus_eau" and lignes[2]["change"] == float(_heros.obtenir_pv() - pv),
		"le coup, la brûlure et la vie rendue : %s" % [lignes])

	_debug.annoncer_coup("boule_de_feu")
	_debug.annoncer_soin(voisin.personnage, "niveau du joueur")
	voisin.personnage.etirer_pv_max(voisin.personnage.obtenir_pv_max() * 2)
	voisin.subir_degats(1)
	lignes = _nouvelles()
	_verifier(lignes.size() == 2 and lignes[0].get("par") == "niveau du joueur" and lignes[1].get("avec") == "boule_de_feu"
		and lignes[1]["pris"] == 1.0, "sa vie suit le niveau, puis le coup l'atteint : %s" % [lignes])
	cible.free()
	voisin.free()
	_combat._en_cours = {}
	_combat._cible = null

	_heros.immortel = true
	_combat.recevoir_degats(1000000)
	_nouvelles()
	_combat.recevoir_degats(50)
	_une_ligne({"brut": 50.0, "pris": 0.0, "evite": "immortel", "vie": 1.0}, "/immortel, déjà à un point de vie")
	_heros.immortel = false
	_heros.restaurer_tout()
	_nouvelles()


func _tester_les_soins() -> void:
	var donnees := root.get_node("Joueur")
	_heros.restaurer_tout()
	_combat.recevoir_degats(_heros.obtenir_pv_max() / 2)
	await process_frame
	_nouvelles()
	var pv := _heros.obtenir_pv()
	donnees.inventaire.ajouter("potion_vie")
	donnees.attente_potion = 0.0
	current_scene.get_node("ButinJoueur").utiliser("potion_vie")
	_une_ligne({"quoi": "vie", "a": "joueur", "par": "potion_vie", "change": float(_heros.obtenir_pv() - pv)}, "une potion")
	_combat.recevoir_degats(_heros.obtenir_pv_max() / 4)
	_nouvelles()
	pv = _heros.obtenir_pv()
	var repos: Node = _joueur.get_node("Regeneration")
	repos.avancer_temps(repos.DELAI_SANS_COMBAT)
	for i in 10:
		repos.avancer_temps(0.2)
	await _attendre(1.5)
	_une_ligne({"par": "repos", "change": float(_heros.obtenir_pv() - pv), "vie": float(_heros.obtenir_pv())},
		"dix points de repos, une seule ligne")
	# Un niveau monte le maximum du héros, pas sa vie : une ligne seulement si elle bouge.
	pv = _heros.obtenir_pv()
	_heros.gagner_niveaux(1)
	var attendues := 0 if _heros.obtenir_pv() == pv else 1
	var lignes := _nouvelles()
	var joueur := lignes.filter(func(l: Dictionary) -> bool: return l["a"] == "joueur" and l.get("par") == "niveau")
	var ennemis := lignes.filter(func(l: Dictionary) -> bool: return l["a"] != "joueur" and l.get("par") == "niveau du joueur")
	var bonne := joueur.size() == attendues and joueur.size() + ennemis.size() == lignes.size()
	_verifier(bonne, "un niveau : %d ligne pour le héros, et la vie de %d ennemis qui la suit%s" % [
		joueur.size(), ennemis.size(), "" if bonne else " %s" % [lignes]])


# Ce que la fiche de chaque essai fait chercher (outils/lire_partie.py essais).
func _tester_les_traces() -> void:
	var blesse := _faire_venir("squelette_guerrier", Vector3(20.0, 0.0, 0.0))
	var pres := _faire_venir("squelette_hache", Vector3(23.0, 0.0, 0.0))
	var loin := _faire_venir("squelette_hache", Vector3(60.0, 0.0, 0.0))
	await _attendre(0.1)
	blesse._joueur = _joueur
	var deja := _lignes_de_partie("[ennemi] entraide : ").size()
	blesse.subir_degats(1)
	var appels := _lignes_de_partie("[ennemi] entraide : ").slice(deja)
	_verifier(appels.size() == 1 and "%s en (" % _debug.id_de(blesse) in appels[0]
		and "%s à 3.0 m" % _debug.id_de(pres) in appels[0] and not _debug.id_de(loin) in appels[0],
		"qui appelle, qui vient, à quelle distance : %s" % [appels])
	blesse.subir_degats(1)
	_verifier(_lignes_de_partie("[ennemi] entraide : ").size() == deja + 1, "personne de plus : pas d'autre ligne")
	for e in [blesse, pres, loin]:
		e.free()

	var hud: Node = current_scene.get_node("Hud")
	var barre: Array = _heros.sorts.obtenir_barre()
	hud._sur_sort_pose(barre[0], hud.emplacements_sorts[2])
	_verifier(_lignes_de_partie("[sorts] rangé : ").size() == 1 and _lignes_de_partie("[sorts] ")[0].ends_with(
		"rangé : %s, case 1 -> case 3, échangé avec %s" % [barre[0], barre[2]]),
		"un sort rangé : %s" % [_lignes_de_partie("[sorts] ")])
	hud._sur_sort_pose(barre[0], hud.emplacements_sorts[0])
	_verifier(_lignes_de_partie("[combat] écran noir").size() == 1, "l'écran noir de la mort")
	var retours := _lignes_de_partie("[combat] retour après la mort : ")
	_verifier(retours.size() == 2 and " : sans écran noir, sac " in retours[0] and " ms de noir, sac " in retours[1]
		and retours.all(func(l: String) -> bool: return " objets, coffre personnel " in l),
		"le retour sur chaque carte, avec le sac et le coffre : %s" % [retours])


# Chaque ligne une fois, au moment où elle s'écrit : la liste d'essais s'y branche.
func _tester_le_signal() -> void:
	var recues: Array = []
	var noter := func(texte: String) -> void: recues.append(texte)
	_debug.ligne_notee.connect(noter)
	_debug.noter("sorts", "avec le fichier")
	_journal.info("combat", "sans passer par Debug")
	_journal.info("PERF", "du bruit")
	_debug._modules.erase("log")
	_debug.noter("sorts", "sans --debug")
	_debug.noter_objet("bu", "potion_vie")
	_debug._modules["log"] = _journal
	_verifier(recues.size() == 4 and recues.slice(0, 3) == ["[sorts] avec le fichier",
		"[combat] sans passer par Debug", "[sorts] sans --debug"] and recues[3].begins_with("[butin] bu : potion_vie ("),
		"une fois par ligne, même sans --debug, sans le bruit : %s" % [recues])
	_nouvelles()
	recues.clear()
	_debug.annoncer_attaque("ogre#9", "massue")
	_combat.recevoir_degats(3)
	_module._ecrire()
	_debug.ligne_notee.disconnect(noter)
	var ligne: Dictionary = _nouvelles()[-1]
	_verifier(recues == ["[DEGATS] ogre#9 -> joueur : massue 3, pris %d, vie %d/%d" % [ligne["pris"], ligne["vie"],
		ligne["max"]]], "un coup aussi : %s" % [recues])


func _lignes_de_partie(debut: String) -> Array:
	return Array(FileAccess.get_file_as_string(_journal._chemin_fichier).split("\n")).filter(
		func(l: String) -> bool: return debut in l)


# Leurs vraies attaques, avec les noms des données.
func _tester_les_boss() -> void:
	print("\n-- Boss et dragon --")
	var boss: Node3D = get_first_node_in_group("boss")
	var dragon: Node = get_first_node_in_group("dragon_combat")
	for attaque in ["charge", "souffle"]:
		await _remettre_debout()
		boss._joueur = _joueur
		boss.phase = boss.Phase[attaque.to_upper()]
		boss._tuer_le_joueur()
		_une_ligne({"de": _debug.id_de(boss), "avec": attaque, "mortel": true}, "Cethiel, %s" % attaque)
	boss.phase = boss.Phase.PAUSE
	await _remettre_debout()
	dragon._attaques._tuer()
	_une_ligne({"de": _debug.id_de(dragon.cible), "avec": "pique", "mortel": true}, "le dragon, en piqué")
	await _remettre_debout()
	dragon._blesser("morsure", {})
	# Le coup brut compte l'armure de l'équipement de référence.
	_une_ligne({"de": _debug.id_de(dragon.cible), "avec": "morsure", "brut": roundf(
		RegleDegats.avant_armure(dragon.AutoAttaque.part(), dragon._reference())
		* _heros.pv_max_sans_equipement())}, "le dragon, une morsure")
	_combat._en_cours = Catalogue.obtenir_capacite("foudre")
	dragon.cible.touchable = false
	_combat._frapper(dragon.cible)
	_une_ligne({"a": _debug.id_de(dragon.cible), "avec": "foudre", "pris": 0.0, "evite": "hors d'atteinte"},
		"le dragon hors d'atteinte")


# Rester dans le feu touche à chaque image : une ligne par seconde, sans rien perdre.
func _tester_le_feu() -> void:
	print("\n-- Rester dans le feu --")
	var dragon: Node = get_first_node_in_group("dragon_combat")
	await _remettre_debout()
	var pv := _heros.obtenir_pv()
	_heros.immortel = true
	for i in 180:
		dragon._attaques._tuer()
		await physics_frame
	await _attendre(0.5)
	_heros.immortel = false
	var lignes := _nouvelles()
	_verifier(lignes.size() >= 4 and lignes.size() <= 6, "3 s dans le feu du dragon avec /immortel : %d lignes" % lignes.size())
	_verifier(_coups(lignes) == 180 and _somme(lignes, "pris") == pv - 1 and _somme(lignes, "brut") == pv + 179,
		"les 180 coups y sont, avec toute la vie perdue : %d coups, %d pris sur %d, %d de brut" % [
		_coups(lignes), _somme(lignes, "pris"), pv, _somme(lignes, "brut")])
	_verifier(lignes[0]["pris"] == float(pv - 1) and lignes.slice(1).all(func(l: Dictionary) -> bool:
		return l["evite"] == "immortel" and l["avec"] == "pique" and l["de"] == _debug.id_de(dragon.cible)),
		"le premier coup tout de suite, puis « immortel » : %s" % [lignes.slice(-1)])

	# Deux sources à la fois, sans /immortel, et une potion au milieu.
	await _remettre_debout()
	pv = _heros.obtenir_pv()
	for i in 120:
		_blesser("ogre#9", "acide", 1)
		_blesser("mage#8", "poison", 2)
		if i == 90:
			_debug.annoncer_soin(_heros, "potion_vie")
			_heros.modifier_pv(50)
		await physics_frame
	await _attendre(0.5)
	lignes = _nouvelles()
	_verifier(lignes.size() <= 12 and _coups(lignes) == 240, "2 s, deux sources et une potion : %d coups en %d lignes" % [
		_coups(lignes), lignes.size()])
	_verifier(_somme(lignes, "change") == 50 and pv - _somme(lignes, "pris") + 50 == _heros.obtenir_pv(),
		"toute la vie perdue y est : %d, et la potion" % _somme(lignes, "pris"))
	var vie := pv
	var suit := true
	for l: Dictionary in lignes:
		vie += int(l.get("change", 0)) - int(l.get("pris", 0))
		suit = suit and vie == int(l["vie"])
	_verifier(suit, "chaque ligne suit la précédente")

	# Des coups espacés, même de la même source : chacun sa ligne, comme avant.
	for i in 3:
		_blesser("ogre#9", "massue", 5)
		await _attendre(0.5)
	lignes = _nouvelles()
	_verifier(lignes.size() == 3 and lignes.all(func(l: Dictionary) -> bool: return not l.has("coups") and not l.has("depuis")),
		"trois coups espacés d'une demi-seconde : trois lignes simples")

	# La carte change : ce qui attendait passe avant.
	await _bruler(10, "ogre#9", "acide", 1)
	_module.noter({"quoi": "carte", "nom": "essai"})
	lignes = _nouvelles()
	_verifier(lignes[-1]["quoi"] == "carte" and _coups(lignes) == 10, "la carte change dans le feu : les dix coups sont avant")

	# La mort n'attend pas, et ce qui attendait passe avant elle.
	await _bruler(10, "ogre#9", "acide", 1)
	_debug.annoncer_attaque("ogre#9", "acide")
	_combat.tuer(true)
	lignes = _nouvelles()
	_verifier(lignes[-1].get("mortel") == true and not lignes[-1].has("coups") and _coups(lignes) == 11,
		"mort dans le feu : une ligne à part, la dernière %s" % [lignes])
	await _remettre_debout()


func _blesser(qui: String, avec: String, combien: int) -> void:
	_debug.annoncer_attaque(qui, avec)
	_combat.recevoir_degats(combien)


func _bruler(images: int, qui: String, avec: String, combien: int) -> void:
	for i in images:
		_blesser(qui, avec, combien)
		await physics_frame


func _coups(lignes: Array) -> int:
	return lignes.reduce(func(n: int, l: Dictionary) -> int:
		return n + (int(l.get("coups", 1)) if l["quoi"] == "coup" else 0), 0)


func _somme(lignes: Array, champ: String) -> int:
	return lignes.reduce(func(n: int, l: Dictionary) -> int: return n + int(l.get(champ, 0)), 0)


func _remettre_debout() -> void:
	var retour: Node = _joueur.get_node("RetourAuSpawn")
	await _attendre_que(func() -> bool: return _heros.est_vivant() and not retour.en_cours())
	_heros.restaurer_tout()
	_joueur.set_physics_process(false)
	await _attendre(0.1)
	_nouvelles()


# Debout sur le sol : une ligne, pas une par image.
func _tester_les_contacts() -> void:
	await _remettre_debout()
	_joueur.set_physics_process(true)
	await _attendre(1.0)
	var avant := _contacts_notes().size()
	await _attendre(3.0)
	var depuis := _contacts_notes().slice(avant)
	_verifier(avant >= 1 and depuis.is_empty(), "trois secondes debout : aucune ligne de contact de plus %s" % [depuis])
	# En l'air une demi-seconde d'horloge : --fixed-fps va plus vite qu'elle.
	var fin := Time.get_ticks_msec() + 500
	while Time.get_ticks_msec() < fin:
		_joueur.global_position.y = 5.0
		_joueur.velocity.y = 0.0
		await physics_frame
	await _attendre(2.0)
	depuis = _contacts_notes().slice(avant)
	_verifier(depuis.size() == 2 and "fin du contact" in depuis[0], "un saut : fin du contact, puis contact %s" % [depuis])
	_joueur.set_physics_process(false)


func _contacts_notes() -> Array:
	return _lignes_de_partie("[COLLISIONS]")


# Vingt ennemis dans la même explosion. Le journal seul : leur vie, sans leurs
# barres, leurs cris ni leur entraide.
func _mesurer_une_explosion() -> void:
	var touches: Array = []
	for e in get_nodes_in_group("ennemis").slice(-20):
		var personnage := Personnage.new()
		personnage.definir_pv_max(1000)
		personnage.definir_pv(1000)
		_module._brancher(e, personnage)
		touches.append([e, 1, 0.0, personnage])
	_nouvelles()
	var taille := FileAccess.get_file_as_string(_module.chemin).length()
	var debut := Time.get_ticks_usec()
	for tour in 20:
		_debug.annoncer_coup("boule_de_feu")
		for touche: Array in touches:
			touche[3].modifier_pv(-1)
			_module._sur_coup_donne(touche[0], "boule_de_feu", 1, 1, "", false)
		_module._ecrire()
	var duree := Time.get_ticks_usec() - debut
	var lignes := _nouvelles()
	_verifier(lignes.size() == 400, "vingt lignes par explosion (%d pour 20 explosions)" % lignes.size())
	print("        une explosion sur 20 ennemis : %.2f ms de journal ; %d octets par ligne" % [
		duree / 20.0 / 1000.0, (FileAccess.get_file_as_string(_module.chemin).length() - taille) / lignes.size()])
	debut = Time.get_ticks_usec()
	for i in 1000:
		_module._process(0.0)
	print("        une image sans coup : %.1f µs" % ((Time.get_ticks_usec() - debut) / 1000.0))


func _mesurer_un_combat() -> void:
	print("\n-- Le prix --")
	var ennemis: Array = []
	for i in 20:
		ennemis.append(_faire_venir("squelette_hache", Vector3(2.0, 0.0, 0.0).rotated(Vector3.UP, i * TAU / 20.0)))
	await _attendre(0.1)
	_nouvelles()
	for e in ennemis:
		e.process_mode = Node.PROCESS_MODE_INHERIT
	var octets := FileAccess.get_file_as_string(_module.chemin).length()
	for i in 20:
		_heros.restaurer_tout()
		_debug.annoncer_coup("coup_rapide")
		ennemis[i].subir_degats(10)
		await _attendre(1.0)
	var lignes := _nouvelles()
	_verifier(lignes.size() > 20, "20 s contre 20 ennemis : %d lignes" % lignes.size())
	print("        20 s contre 20 ennemis : %.1f Ko, soit %.1f Mo par heure de combat" % [
		(FileAccess.get_file_as_string(_module.chemin).length() - octets) / 1024.0,
		(FileAccess.get_file_as_string(_module.chemin).length() - octets) * 180.0 / 1048576.0])
	for e in ennemis:
		e.process_mode = Node.PROCESS_MODE_DISABLED


# La vie du départ, plus et moins toutes les lignes : celle d'aujourd'hui.
func _tester_le_compte() -> void:
	print("\n-- Le compte --")
	var lignes := _toutes()
	var vies := {"joueur": _vie_au_depart}
	var trous: Array = []
	for l: Dictionary in lignes:
		if l["quoi"] == "carte" or l.get("evite") == "mannequin":
			continue
		var avant: int = vies.get(l["a"], int(l["vie"]) + int(l.get("pris", 0)) - int(l.get("change", 0)))
		vies[l["a"]] = avant - int(l.get("pris", 0)) + int(l.get("change", 0))
		if vies[l["a"]] != int(l["vie"]):
			trous.append(l)
			vies[l["a"]] = int(l["vie"])
	_verifier(trous.is_empty(), "%d lignes, %d personnages : chacune suit la précédente %s" % [
		lignes.size(), vies.size(), trous.slice(0, 3)])
	_verifier(vies["joueur"] == _heros.obtenir_pv(), "le joueur : %d calculés, %d vrais" % [
		vies["joueur"], _heros.obtenir_pv()])
	var faux := get_nodes_in_group("ennemis").filter(func(e: Node) -> bool:
		return vies.has(_debug.id_de(e)) and vies[_debug.id_de(e)] != e.personnage.obtenir_pv())
	var suivis := get_nodes_in_group("ennemis").filter(func(e: Node) -> bool: return vies.has(_debug.id_de(e)))
	_verifier(suivis.size() >= 20 and faux.is_empty(), "%d ennemis : la somme de leurs lignes donne leur vie" % suivis.size())
