extends SceneTree
## =============================================================================
## test_resistances.gd — L'élément d'un coup et la résistance d'un ennemi
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_resistances.gd

const Resistances := preload("res://scripts/resistances.gd")
const Cible := preload("res://scripts/boss_final/ossature/cible.gd")
const Cartes := preload("res://scripts/cartes.gd")
const SORTS := ["coup_puissant", "lancer_poignards", "boule_de_feu", "foudre"]
const DONNEES := "res://scripts/bdd/data"
## Les seules données qui ont le droit de donner une résistance : celles du Phénix.
## Tous les autres ennemis, sur toutes les cartes, encaissent exactement comme avant.
const RESISTANTS := ["boss_final/feu.json"]

var _echecs := 0


class Ennemi:
	extends Node3D
	var donnees := {}


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _lancer() -> void:
	_le_calcul()
	_les_fiches()
	for carte in Cartes.CARTES:
		_les_donnees(carte)
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.is_node_ready() and i > 10:
			break
	for ennemi in get_nodes_in_group("ennemis"):
		ennemi.process_mode = Node.PROCESS_MODE_DISABLED
	var poses := get_nodes_in_group("ennemis")
	_verifier(poses.size() > 10 and poses.all(func(e: Node) -> bool: return Resistances.reduire(e, 1000, "boule_de_feu") == 1000),
		"les %d ennemis posés dans le monde prennent le feu en entier" % poses.size())
	await _les_sorts()
	_l_examen()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _le_calcul() -> void:
	print("-- Le calcul --")
	var feu := {"feu": 0.5}
	_verifier(Resistances.appliquer(feu, 200, "feu") == 100, "moitié moins de feu : 200 -> 100")
	_verifier(Resistances.appliquer(feu, 200, "foudre") == 200, "la foudre passe entière")
	_verifier(Resistances.appliquer(feu, 200, "") == 200, "un coup sans élément aussi")
	_verifier(Resistances.appliquer(feu, 1, "feu") == 1 and Resistances.appliquer({"feu": 9.0}, 200, "feu") == 1,
		"toujours 1 de dégât au moins, même avec une donnée trop grande")
	_verifier(Resistances.appliquer({"feu": -3.0}, 200, "feu") == 200, "une donnée négative ne change rien")
	_verifier(Resistances.appliquer(feu, 0, "feu") == 0, "un coup de 0 reste 0 : jamais de soin")


# Dragons, gardiens et miniboss ont leurs propres fichiers : on les lit tous, ceux de
# chaque carte compris.
func _les_fiches() -> void:
	print("-- Qui résiste --")
	var fichiers := _json(DONNEES)
	var intrus := fichiers.filter(func(fichier: String) -> bool:
		return FileAccess.get_file_as_string(fichier).contains("\"resistances\"") \
			and fichier.trim_prefix(DONNEES + "/") not in RESISTANTS)
	_verifier(fichiers.size() > 20 and intrus.is_empty(),
		"%d fichiers de données, aucune autre résistance que celle du Phénix %s" % [fichiers.size(), intrus])


func _json(dossier: String) -> Array:
	var trouves := Array(DirAccess.get_files_at(dossier)).filter(
		func(f: String) -> bool: return f.ends_with(".json")).map(func(f: String) -> String: return dossier + "/" + f)
	for sous in DirAccess.get_directories_at(dossier):
		trouves += _json(dossier + "/" + sous)
	return trouves


# Sur cette carte, aucun ennemi n'encaisse autrement qu'avant.
func _les_donnees(carte: String) -> void:
	print("-- %s --" % Cartes.CARTES[carte]["nom"])
	Catalogue.choisir_reglages(Cartes.CARTES[carte]["reglages"])
	var elements := {}
	for capacite: Dictionary in Catalogue.lister_capacites():
		if capacite.has("element"):
			elements[capacite["id"]] = capacite["element"]
	_verifier(elements.get("boule_de_feu") == "feu" and elements.get("foudre") == "foudre",
		"les sorts qui ont un élément : %s" % [elements])
	var ennemi := Ennemi.new()
	root.add_child(ennemi)
	var changes := []
	var essais := 0
	var coups: Array = Catalogue.lister_capacites().map(func(c: Dictionary) -> String: return c["id"])
	for fiche: Dictionary in Catalogue.lister_pnjs():
		ennemi.donnees = fiche
		for coup: String in coups + ["auto_attaque", "bonus_feu", "ombre_neant", "?", ""]:
			for force in [1, 33, 135, 99999]:
				essais += 1
				if Resistances.reduire(ennemi, force, coup) != force:
					changes.append([fiche["id"], coup, force])
	_verifier(essais > 500 and changes.is_empty(), "%d coups essayés, aucun ne change %s" % [essais, changes])
	ennemi.free()


# Les vraies attaques, lancées comme en jeu, sur deux cibles pareilles sauf la
# résistance au feu.
func _les_sorts() -> void:
	print("-- Les vraies attaques --")
	var joueur: CharacterBody3D = get_first_node_in_group("joueur")
	var combat: Node = joueur.get_node("CombatJoueur")
	combat.sans_recharge = true
	joueur.set_physics_process(false)
	joueur.global_position = Vector3(-60.0, 1.0, 40.0)
	var pertes := []
	for resistances: Dictionary in [{}, {"feu": 0.5}]:
		var cible := Cible.new({"nom": "Essai", "points_de_vie": 1000000, "resistances": resistances})
		current_scene.add_child(cible)
		cible.touchable = true
		cible.global_position = joueur.global_position + joueur.devant() * 2.2
		await physics_frame
		joueur.get_node("Ciblage").choisir(cible)
		pertes.append(await _pertes(combat, cible))
		cible.free()
	var normales: Dictionary = pertes[0]
	var reduites: Dictionary = pertes[1]
	for id: String in SORTS:
		var attendu: int = roundi(normales[id] * 0.5) if id == "boule_de_feu" else normales[id]
		_verifier(normales[id] > 0 and reduites[id] == attendu,
			"%s : %d, et %d contre qui résiste au feu" % [id, normales[id], reduites[id]])


# {sort: vie perdue}. Le coup signalé au reste du jeu (l'autel de l'eau en rend une
# part en vie, le journal l'écrit) doit être celui que la cible a vraiment pris.
func _pertes(combat: Node, cible: Node3D) -> Dictionary:
	var pertes := {}
	var pris := []
	var signales := []
	var noter_pris := func(touchee: Node3D, sort: String, _voulu: int, vraie: int, _evite: String, _critique: bool) -> void:
		if touchee == cible:
			pris.append([sort, vraie])
	var noter_signale := func(touchee: Node3D, degats: int) -> void:
		if touchee == cible:
			signales.append(degats)
	root.get_node("Joueur").coup_donne.connect(noter_pris)
	combat.coup_porte.connect(noter_signale)
	for id: String in SORTS:
		while combat.en_action():
			await physics_frame
		combat.lancer(id)
		for i in 300:
			await physics_frame
			if pris.any(func(coup: Array) -> bool: return coup[0] == id):
				break
		await physics_frame
		pertes[id] = 0
		for coup: Array in pris:
			if coup[0] == id:
				pertes[id] = coup[1]
				break
	root.get_node("Joueur").coup_donne.disconnect(noter_pris)
	combat.coup_porte.disconnect(noter_signale)
	_verifier(pris.map(func(coup: Array) -> int: return coup[1]) == signales,
		"le coup signalé est le coup pris : %s" % [pris])
	return pertes


func _l_examen() -> void:
	print("-- L'examen des 80 % --")
	var sans := ExamenDegats.seuil_pour(current_scene, 8.0)
	var feu := ExamenDegats.seuil_pour(current_scene, 8.0, ReglagesBossFinal.MINIBOSS, {"feu": 0.5})
	_verifier(ExamenDegats.seuil_pour(current_scene, 8.0, ReglagesBossFinal.MINIBOSS, {"eau": 0.5}) == sans,
		"une résistance dont personne ne se sert ne change rien (%d)" % sans)
	_verifier(feu < sans and feu > sans * 0.6, "contre qui résiste au feu, on demande un peu moins : %d" % feu)
	var examen := ExamenDegats.new()
	current_scene.add_child(examen)
	for resistances: Dictionary in [{}, {"feu": 0.5}]:
		var cible := Cible.new({"nom": "Essai", "points_de_vie": 1000, "resistances": resistances})
		current_scene.add_child(cible)
		examen.ouvrir(cible, 8.0)
		_verifier(is_equal_approx(examen.seuil, sans if resistances.is_empty() else feu),
			"ouvert sur %s, il en tient compte tout seul : %d" % [resistances, examen.seuil])
		examen.annuler()
		cible.free()
	examen.free()
