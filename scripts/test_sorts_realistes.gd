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
## Sort, arme, distance de l'ennemi, secondes d'attente, effets attendus (début de leur nom).
const ATTENDUS := [
	["charge_chevalier", "epee", 6.0, 0.8, ["Elan", "Sillage", "Heurt"]],
	["boule_de_feu", "baton", 9.0, 2.4, ["RoussiDuCorps", "Flammeches"]],
	["teleportation_mage", "baton", 20.0, 0.4, []],
	["bouclier_mage", "baton", 20.0, 0.4, []],
]

var _nes: Array[String] = []


func _lancer() -> void:
	print("=== Les sorts du héros, en réaliste ===")
	node_added.connect(func(n: Node) -> void: _nes.append(String(n.name)))
	_trace = RegEx.create_from_string(JSON.parse_string(FileAccess.get_file_as_string(FICHE))["trace"])
	var demandees := OS.get_cmdline_user_args()
	for partie: Array in [["jeu", _pas_ici], ["jeanzantest", _pas_ici], ["essai", _les_siens], ["effets", _chaque_sort],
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
	_des_talents.get_node("Signes").free()
	_des_talents._poser_les_signes()
	_verifier(Catalogue.systeme_actif("beaux_sorts") and _dossier(_des_talents.get_node("Signes")) != DOSSIER, "les anciens signes prennent la place")
	for sort: String in ["boule_de_feu", "charge_chevalier", "teleportation_mage", "bouclier_mage"]:
		await _nouveau()
		_armer("epee" if sort == "charge_chevalier" else "baton")
		var e := _poser(Vector3(0.0, 0.0, 6.0))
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
	_verifier(_dossier(_des_talents.get_node("Signes")) != DOSSIER, "les anciens effets reviennent")
	_verifier(get_nodes_in_group("effets_sorts_heros").is_empty(), "et rien de sorts_heros/ n'est chargé dans la carte")
