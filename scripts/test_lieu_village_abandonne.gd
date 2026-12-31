extends SceneTree
## =============================================================================
## test_lieu_village_abandonne.gd — Le village abandonné : sa place, ses maisons, sa lueur
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_lieu_village_abandonne.gd
## Sur la vraie carte d'essai. Code 1 si échec.

const Cartes := preload("res://scripts/cartes.gd")
const Lieu := preload("res://scripts/lieux/lieu_vivant.gd")
const SYSTEME := "lieu_village_abandonne"

var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print("[OK]    " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _lancer() -> void:
	root.get_node("Sauvegarde").actif = false
	for carte: String in ["", "essai+jeanzantest"]:
		Catalogue.choisir_reglages(carte)
		_verifier(not Catalogue.systeme_actif(SYSTEME), "réglages « %s » : éteint" % carte)
	Catalogue.choisir_reglages("essai")
	for nom: String in ["vagues", "horloge_du_monde"]:
		Catalogue.forcer_systeme(nom, false)
	var carte: Node = load(Cartes.CARTES["essai"]["scene"]).instantiate()
	root.add_child(carte)
	current_scene = carte
	for i in 90:
		await physics_frame
	var lieu: Node3D = Lieu.trouver(self, "village_abandonne")
	_verifier(lieu != null, "le lieu est sur la carte d'essai")
	if lieu != null:
		await _la_place(lieu)
		await _le_passage(lieu)
		await _les_murs(lieu)
		await _la_lueur(lieu)
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _la_place(lieu: Node3D) -> void:
	var pieces: Array = lieu.decor.pieces
	_verifier(pieces.size() == lieu.fiche["pieces"].size(), "%d pièces posées" % pieces.size())
	var ailleurs: Array = get_nodes_in_group("lieux_vivants").filter(func(l: Node3D) -> bool:
		return l != lieu and l.fiche["rayon_m"] < 200.0 and l.global_position.distance_to(lieu.global_position) < l.fiche["rayon_m"] + lieu.fiche["rayon_m"])
	_verifier(ailleurs.is_empty(), "aucun autre lieu dessus")
	var arene: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://scripts/bdd/data/galerie.json"))["arene"]
	_verifier(Vector2(arene["x"] - lieu.global_position.x, arene["z"] - lieu.global_position.z).length() > arene["rayon_m"] + lieu.fiche["rayon_m"], "loin de l'arène du montreur")
	_verifier(pieces.all(func(p: Node3D) -> bool: return absf(p.global_position.x) < 195.0 and absf(p.global_position.z) < 195.0), "tout est sur la carte")
	_verifier(lieu.find_children("*", "Label3D", true, false).is_empty(), "aucun nom flottant")


# De l'entrée au puits, puis au seuil de chaque maison qui a son feu.
func _le_passage(lieu: Node3D) -> void:
	var espace := lieu.get_world_3d().direct_space_state
	var forme := PhysicsShapeQueryParameters3D.new()
	forme.shape = SphereShape3D.new()
	forme.shape.radius = 0.5
	forme.collision_mask = 1 | 4
	var pris := []
	for foyer: Node3D in lieu.foyers:
		forme.transform = Transform3D(Basis.IDENTITY, foyer.global_position + Vector3.UP * 1.1)
		if not espace.intersect_shape(forme, 4).filter(func(t: Dictionary) -> bool: return t["collider"].get_parent() == lieu.decor).is_empty():
			pris.append(lieu.foyers.find(foyer))
	_verifier(pris.is_empty(), "aucun feu dans un mur %s" % [pris])
	await physics_frame


# Les maisons bloquent ; les tables, le plancher de la trappe et une porte griffée restent dehors.
func _les_murs(lieu: Node3D) -> void:
	var maisons: Array = lieu.decor.pieces.filter(func(p: Node3D) -> bool: return String(p.name).begins_with("Duppel"))
	_verifier(not maisons.is_empty() and maisons.all(func(p: Node3D) -> bool:
		return not p.find_children("*", "CollisionShape3D", false, false).is_empty()), "chaque maison bloque (%d)" % maisons.size())
	var village: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://scripts/bdd/data/essai/histoire/acte1a.json"))["village"]
	var espace := lieu.get_world_3d().direct_space_state
	var forme := PhysicsShapeQueryParameters3D.new()
	forme.shape = SphereShape3D.new()
	forme.shape.radius = 0.4
	var dans_un_mur := func(x: float, z: float) -> bool:
		forme.transform = Transform3D(Basis.IDENTITY, lieu.to_global(Vector3(x, lieu.decor.sol_ici(x, z) + 1.0, z)))
		return not espace.intersect_shape(forme, 4).filter(func(t: Dictionary) -> bool: return t["collider"].get_parent() == lieu.decor).is_empty()
	var pris := []
	for table: Dictionary in village["tables"]:
		if dans_un_mur.call(table["x"], table["z"]):
			pris.append("table")
	if dans_un_mur.call(village["plancher"]["x"], village["plancher"]["z"]):
		pris.append("plancher")
	_verifier(pris.is_empty(), "tables et plancher hors des murs %s" % [pris])
	_verifier(village["portes"].any(func(p: Dictionary) -> bool: return not dans_un_mur.call(p["x"], p["z"])), "une porte griffée au moins hors des murs")
	# La route, de l'arrivée jusqu'aux tables : large de trois héros, rien du décor dessus.
	var route := PhysicsShapeQueryParameters3D.new()
	route.shape = BoxShape3D.new()
	route.shape.size = Vector3(3.0, 1.2, 0.6)
	var barree := []
	for z in range(8, 41, 2):
		route.transform = Transform3D(lieu.global_basis, lieu.to_global(Vector3(0.5, lieu.decor.sol_ici(0.5, z) + 1.0, z)))
		if not espace.intersect_shape(route, 4).filter(func(t: Dictionary) -> bool: return t["collider"].get_parent() == lieu.decor).is_empty():
			barree.append(z)
	_verifier(barree.is_empty(), "la route du village est libre, large de 3 m %s" % [barree])
	# Le retour vers la forteresse, depuis la trappe et les tables : rien du décor sur 40 m.
	var vers := lieu.to_local(lieu.global_position + Vector3(77.0 - lieu.global_position.x, 0.0, -13.0 - lieu.global_position.z).normalized())
	vers = Vector3(vers.x, 0.0, vers.z).normalized()
	var fermes := []
	for depart: Vector2 in [Vector2(village["plancher"]["x"] + 1.7, village["plancher"]["z"] + 1.5), Vector2(village["tables"][0]["x"], village["tables"][0]["z"])]:
		for pas in range(2, 40, 2):
			var ici := Vector3(depart.x, 0.0, depart.y) + vers * pas
			route.transform = Transform3D(lieu.global_basis, lieu.to_global(Vector3(ici.x, lieu.decor.sol_ici(ici.x, ici.z) + 1.0, ici.z)))
			if not espace.intersect_shape(route, 4).filter(func(t: Dictionary) -> bool: return t["collider"].get_parent() == lieu.decor).is_empty():
				fermes.append(Vector2(snappedf(ici.x, 0.1), snappedf(ici.z, 0.1)))
				break
	_verifier(fermes.is_empty(), "le retour vers la forteresse est libre %s" % [fermes])
	await physics_frame


func _la_lueur(lieu: Node3D) -> void:
	var heros: CharacterBody3D = get_first_node_in_group("joueur")
	heros.get_node("CombatJoueur").intouchable = true
	lieu.passer_a("lueur")
	lieu.amener_le_heros()
	await _images(30)
	var premier: Node3D = lieu.foyer()
	_verifier(lieu.etape == "lueur" and premier != null, "de l'entrée, un feu brûle")
	_verifier(lieu.foyers.filter(func(f: Node3D) -> bool: return f.allumee).size() == 1, "un seul")
	heros.global_position = premier.global_position + (lieu.global_position - premier.global_position).normalized() * 7.0 + Vector3.UP * 0.4
	await _images(30)
	_verifier(lieu.etape == "noir" and lieu.foyer() == null, "le héros s'approche : il fait noir")
	lieu.passer_a("lueur")
	await _images(5)
	_verifier(lieu.foyer() != null and lieu.foyer() != premier, "le feu reprend devant une autre maison")


func _images(nombre: int) -> void:
	for i in nombre:
		await physics_frame
