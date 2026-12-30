extends SceneTree
## =============================================================================
## test_cour_au_sol.gd — Personne ne flotte dans la cour du château (carte d'essai)
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_cour_au_sol.gd
## Les deux mannequins de Roland ne butent plus sur le bloc invisible posé à leur pied
## (les chemins des ennemis, eux, le contournent toujours) : au bout de deux secondes,
## ils sont au sol, comme tout ce qui se tient debout dans la cour.

const Calques := preload("res://scripts/calques.gd")
const Cartes := preload("res://scripts/cartes.gd")
const ROLAND := Vector3(88, 0, 6)
const RAYON_COUR := 25.0
## Au-dessus du sol de plus que ça, en m : il flotte.
const FLOTTE := 0.15

var _echecs := 0
var _lignes: Array[String] = []


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	root.get_node("Sauvegarde").actif = false
	root.get_node("Debug").ligne_notee.connect(func(ligne: String) -> void: _lignes.append(ligne))
	var chemin: String = Cartes.CARTES["essai"]["scene"]
	change_scene_to_file(chemin)
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == chemin and current_scene.is_node_ready():
			break
	var heros: CharacterBody3D = get_first_node_in_group("joueur")
	heros.global_position = ROLAND + Vector3(0, 0.1, -3)
	heros.velocity = Vector3.ZERO
	for i in 120:
		await physics_frame
	for cote: String in ["MannequinGauche", "MannequinDroit"]:
		var mannequin: CharacterBody3D = current_scene.get_node("Essais/MaitreDArmes/" + cote)
		var passage: PhysicsBody3D = current_scene.get_node("Essais/MaitreDArmes/Passage" + cote.trim_prefix("Mannequin"))
		_verifier(absf(mannequin.global_position.y) < FLOTTE, "%s : au sol au bout de 2 s (%s)" % [cote, mannequin.global_position])
		_verifier(mannequin.socle == passage and passage in mannequin.get_collision_exceptions(), "%s : ne bute pas sur son socle" % cote)
		_verifier(passage.collision_layer & Calques.CHEMINS != 0 and passage.collision_layer & Calques.OBSTACLES == 0,
			"%s : le socle reste un obstacle pour les chemins des ennemis" % cote)
		_verifier(_lignes.any(func(l: String) -> bool: return cote in l and "socle" in l), "%s : la ligne au journal" % cote)
	var debout := 0
	for corps: Node in current_scene.find_children("*", "CharacterBody3D", true, false):
		var c := corps as CharacterBody3D
		if not c.is_visible_in_tree() or c.global_position.distance_to(ROLAND) > RAYON_COUR:
			continue
		debout += 1
		var sol := _sol_sous(c)
		_verifier(sol != INF and c.global_position.y - sol < FLOTTE,
			"%s : au sol (%.2f m au-dessus, à %s)" % [c.name, c.global_position.y - sol, c.global_position])
	_verifier(debout >= 3, "%d debout dans la cour, Roland et ses mannequins compris" % debout)
	print("\n=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


# La hauteur du décor sous lui (terrain, pavés, murs), ou INF s'il n'y a rien.
func _sol_sous(c: CharacterBody3D) -> float:
	var rayon := PhysicsRayQueryParameters3D.create(c.global_position + Vector3.UP * 1.0, c.global_position + Vector3.DOWN * 5.0, Calques.DECOR)
	rayon.exclude = [c.get_rid()]
	var touche := c.get_world_3d().direct_space_state.intersect_ray(rayon)
	return float(touche["position"].y) if not touche.is_empty() else INF


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1
