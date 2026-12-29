extends "res://scripts/test_sorts_talents.gd"
## =============================================================================
## test_sorts_realistes.gd — Les sorts du héros en réaliste (scripts/sorts_heros/)
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_sorts_realistes.gd
## Mêmes outils que test_sorts_talents.gd. L'allure ne change ni les dégâts, ni les deux
## autres cartes ; éteinte (F1, « beaux_sorts »), les anciens effets reviennent ; et rien
## ne reste à l'écran. Après « -- », le nom d'une ou plusieurs parties.

const DOSSIER := "res://scripts/sorts_heros/"
const JOUES := "effets_sorts_heros_joues"
const Tir := preload("res://scripts/projectile.gd")
## Sort, arme, distance de l'ennemi, secondes d'attente, effets attendus (début de leur nom).
const ATTENDUS := [
	["charge_chevalier", "epee", 6.0, 0.8, ["Elan", "Sillage", "Heurt"]],
	["boule_de_feu", "baton", 9.0, 2.4, ["RoussiDuCorps", "Flammeches"]],
	["teleportation_mage", "baton", 20.0, 0.4, []],
	["bouclier_mage", "baton", 20.0, 0.4, []],
	["tourbillon_lames", "epee", 2.0, 0.8, ["Ronde", "Brins", "Cailloux"]],
	["coup_brutal_chevalier", "epee", 1.8, 1.4, ["CoupBrutal"]],
	["fleche_explosive", "arc", 9.0, 3.8, ["EffetObjet", "RoussiDuCorps"]],
	["tir_en_eventail", "arc", 8.0, 0.9, ["Decoche", "Effet_eclatement"]],
]

var _nes: Array[String] = []


func _lancer() -> void:
	print("=== Les sorts du héros, en réaliste ===")
	node_added.connect(func(n: Node) -> void: _nes.append(String(n.name)))
	_trace = RegEx.create_from_string(JSON.parse_string(FileAccess.get_file_as_string(FICHE))["trace"])
	var demandees := OS.get_cmdline_user_args()
	for partie: Array in [["jeu", _pas_ici], ["jeanzantest", _pas_ici], ["essai", _les_siens], ["effets", _chaque_sort], ["fleches", _les_fleches_restent],
			["degats", _memes_degats], ["reste", _rien_ne_traine], ["seul", _sans_le_noeud], ["eteint", _eteint]]:
		if not demandees.is_empty() and not partie[0] in demandees:
			continue
		var carte: String = partie[0] if partie[0] in ["jeu", "jeanzantest"] else "essai"
		if _scene == null or _scene.scene_file_path != Cartes.CARTES[carte]["scene"]:
			await _ouvrir(carte)
			_des_talents = _combat.sorts_talents
			_ecouter()
		await partie[1].call()
	root.get_node("Debug")._modules.erase("log")
	_sans_chemin.free()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _dossier(noeud: Node) -> String:
	return (noeud.get_script() as Script).resource_path.get_base_dir() + "/"


func _pas_ici() -> void:
	print("-- %s : rien ne change --" % ("Jeanzantest" if Styles.actif() else "Carte de jeu"))
	await _vider()
	_verifier(not Catalogue.systeme_actif("beaux_sorts"), "le système « beaux_sorts » y est éteint")
	_verifier(_des_talents == null and get_nodes_in_group("effets_sorts_heros").is_empty(), "ni sorts de l'arbre, ni aucun des nouveaux effets")


func _les_siens() -> void:
	print("-- Carte d'essai : les nouveaux effets sont branchés --")
	await _nouveau()
	_verifier(Catalogue.systeme_actif("beaux_sorts"), "« beaux_sorts » est allumé")
	_verifier(_dossier(_des_talents.get_node("Signes")) == DOSSIER, "ses signes sont ceux de sorts_heros/")
	_verifier(_dossier(_des_talents.frappes.get_node("Signes")) == DOSSIER, "ceux des coups aussi")


func _chaque_sort() -> void:
	print("-- Chaque sort montre le sien --")
	for cas: Array in ATTENDUS:
		await _nouveau()
		_armer(cas[1])
		var e := _poser(Vector3(0.0, 0.0, cas[2]))
		await _images(5)
		_joueur.get_node("Ciblage").choisir(e)
		_nes.clear()
		var parti: bool = _combat.lancer(cas[0])
		await _secondes(cas[3])
		var manque: Array = cas[4].filter(func(nom: String) -> bool: return not _nes.any(func(n: String) -> bool: return n.begins_with(nom)))
		var joues := get_nodes_in_group(JOUES).size() + get_nodes_in_group("effets_sorts").size()
		_verifier(parti and manque.is_empty() and (joues > 0 or not cas[4].is_empty() or cas[0] == "bouclier_mage"),
			"%s : parti %s, manque %s, %d effets" % [cas[0], parti, manque, joues])
		if cas[0] == "bouclier_mage":
			_verifier(_joueur.get_node_or_null("BouclierMagique") != null, "bouclier_mage : sa coque de glace")
		await _secondes(1.0)


# Le tourbillon s'arrête avec sa ronde ; une flèche tirée dans le sol y reste, pas dans un corps.
func _les_fleches_restent() -> void:
	print("-- La ronde s'arrête, les flèches restent --")
	await _nouveau()
	_armer("epee")
	_combat.lancer("tourbillon_lames")
	await _secondes(1.0)
	var signes: Node = _des_talents.frappes.get_node("Signes")
	var ronde: Node3D = signes._ronde
	_verifier(ronde != null and ronde.get_parent() == _joueur and is_equal_approx(ronde.rayon, 3.0), "la ronde le suit, à la portée du tourbillon")
	_des_talents.frappes.finir_le_tourbillon()
	_verifier(signes._ronde == null and ronde.get_parent() == _joueur.get_parent(), "arrêtée, elle retombe où il était")
	await _nouveau()
	_armer("arc")
	for cas: Array in [["dans le sol", Vector3(0.0, -1.0, 1.0), 1], ["encore, quand la première s'est effacée", Vector3(0.0, -1.0, 1.0), 1],
			["dans un corps", Vector3(0.0, 0.0, 1.0), 0]]:
		if cas[0].begins_with("encore"):
			await _secondes(6.5)
		if cas[2] == 0:
			_poser(Vector3(0.0, 0.0, 4.0))
			await _images(5)
		_nes.clear()
		var fleche := Tir.new()
		fleche.direction = cas[1].normalized()
		fleche.vitesse = 30.0
		fleche.portee = 12.0
		fleche.chemin_modele = Catalogue.obtenir_capacite("tir_en_eventail")["modele"]
		fleche.tireur = _joueur.get_rid()
		fleche.add_to_group("projectiles_joueur")
		fleche.position = _joueur.global_position + Vector3.UP * 1.2
		_joueur.get_parent().add_child(fleche)
		await _secondes(0.6)
		var plantees := _nes.filter(func(n: String) -> bool: return n.begins_with("Plantee")).size()
		_verifier(plantees == cas[2], "%s : %d plantée(s)" % [cas[0], plantees])
		_verifier(get_first_node_in_group("effets_sorts_heros")._plantees.size() <= 1, "%s : la liste ne garde que celles qu'on voit" % cas[0])


func _armer(arme: String) -> void:
	if _donnees.personnage.equipement.obtenir("arme") != arme:
		_donnees.inventaire.ajouter(arme)
		_donnees.equiper("arme", arme)


func _un_coup() -> int:
	await _nouveau()
	_armer("baton")
	seed(7)
	var e := _poser(Vector3(0.0, 0.0, 9.0))
	await _images(5)
	_joueur.get_node("Ciblage").choisir(e)
	_combat.lancer("boule_de_feu")
	await _secondes(2.4)
	return 1000000 - e.personnage.obtenir_pv()


func _memes_degats() -> void:
	print("-- L'allure ne change pas les dégâts --")
	var critique: float = Catalogue.reglage("critique_multiplie") if Catalogue.reglage("critique_multiplie") != null else 1.0
	var avec := await _un_coup()
	var signes: Node = _des_talents.get_node("Signes")
	_donnees.coup_donne.disconnect(signes._sur_blessure)
	var sans := await _un_coup()
	_donnees.coup_donne.connect(signes._sur_blessure)
	_verifier(avec > 0 and (avec == sans or absf(maxf(avec, sans) / minf(avec, sans) - critique) < 0.05),
		"même boule de feu avec et sans la brûlure (%d, %d)" % [avec, sans])


func _rien_ne_traine() -> void:
	print("-- Rien ne traîne --")
	await _nouveau()
	await _secondes(12.0)
	_verifier(get_nodes_in_group(JOUES).is_empty(), "tous les effets se sont retirés (%s)" % [get_nodes_in_group(JOUES)])


# Système allumé, mais beaux_sorts.gd absent : texture introuvable, ou plateforme des
# esprits ouverte seule. Chaque sort part quand même, avec les anciens signes.
func _sans_le_noeud() -> void:
	print("-- Sans beaux_sorts.gd dans la scène --")
	await _nouveau()
	get_first_node_in_group("beaux_sorts").free()
	for qui: Node in [_des_talents, _des_talents.frappes]:
		qui.get_node("Signes").free()
		qui._poser_les_signes()
		_verifier(Catalogue.systeme_actif("beaux_sorts") and _dossier(qui.get_node("Signes")) != DOSSIER, "%s : les anciens signes prennent la place" % qui.name)
	for sort: String in ["boule_de_feu", "charge_chevalier", "teleportation_mage", "bouclier_mage", "tourbillon_lames", "coup_brutal_chevalier", "fleche_explosive"]:
		await _nouveau()
		_armer("arc" if sort == "fleche_explosive" else ("baton" if "mage" in sort or sort == "boule_de_feu" else "epee"))
		var e := _poser(Vector3(0.0, 0.0, 2.0 if sort == "coup_brutal_chevalier" else 6.0))
		await _images(5)
		_joueur.get_node("Ciblage").choisir(e)
		_verifier(_combat.lancer(sort), "%s part" % sort)
		await _secondes(2.4)


# Le système se lit à l'ouverture de la carte.
func _eteint() -> void:
	print("-- F1 : système éteint --")
	Catalogue.forcer_systeme("beaux_sorts", false)
	unload_current_scene()
	_scene = null
	await _images(3)
	await _ouvrir("essai")
	_des_talents = _combat.sorts_talents
	_verifier(not Catalogue.systeme_actif("beaux_sorts"), "« beaux_sorts » est éteint")
	_verifier(_dossier(_des_talents.get_node("Signes")) != DOSSIER and _dossier(_des_talents.frappes.get_node("Signes")) != DOSSIER, "les anciens effets reviennent")
	_verifier(get_nodes_in_group("effets_sorts_heros").is_empty(), "et rien de sorts_heros/ n'est chargé dans la carte")
