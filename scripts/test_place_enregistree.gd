extends SceneTree
## =============================================================================
## test_place_enregistree.gd — Une partie relue rend le héros là où il était, ou tout près
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_place_enregistree.gd
## La vraie carte d'essai : une place enregistrée tombée dans le décor (la grande porte de la
## Forteresse, la rampe du phare, le tumulus) se remplace par la plus proche où l'on tient
## debout. Le départ seulement s'il n'y a rien autour.

const COPIE := "user://test_place_enregistree.json"
## Ce qu'écrivait une partie quittée devant la grande porte, relue après un changement du décor.
const PORTE := Vector3(59.68, 0.3, -4.76)
const TUMULUS := Vector3(-113.3, 0.4, -84.0)

var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print("[OK]    " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _lancer() -> void:
	print("=== La place enregistrée ===")
	var auto: Node = root.get_node("Sauvegarde")
	auto.actif = false
	Catalogue.choisir_reglages("essai")
	change_scene_to_file("res://scenes/essai.tscn")
	while current_scene == null or not current_scene.is_node_ready():
		await process_frame
	for i in 120:
		await physics_frame
	for ennemi in get_nodes_in_group("ennemis"):
		ennemi.process_mode = Node.PROCESS_MODE_DISABLED
	var heros: CharacterBody3D = current_scene.get_node("Player")
	var places := {"la grande porte": PORTE, "le tumulus, sur le trône": TUMULUS, "la rampe du phare": _rampe(heros)}
	for nom: String in places:
		var voulue: Vector3 = places[nom]
		_verifier(voulue.is_finite(), "%s : %s, valide telle quelle : %s" % [nom, voulue, auto.position_valide(heros, voulue)])
		var rendue: Vector3 = auto.place_voisine(heros, voulue)
		_verifier(rendue.is_finite() and auto.position_valide(heros, rendue) and rendue.distance_to(voulue) <= 6.5,
			"%s : on tient debout à %.1f m, en %s" % [nom, rendue.distance_to(voulue), rendue])
	_verifier(not auto.place_voisine(heros, Vector3(3000.0, 500.0, 3000.0)).is_finite(), "en plein vide : rien autour, donc le départ")
	# Le vrai chemin : la partie relue pose le héros.
	auto.chemin = COPIE
	auto.actif = true
	auto._position_relue = PORTE
	await auto.suivre(heros)
	_verifier(heros.global_position.distance_to(PORTE) <= 6.5, "la partie rouverte devant la porte : héros à %.1f m, pas au départ" % heros.global_position.distance_to(PORTE))
	auto.actif = false
	for fichier in DirAccess.get_files_at("user://"):
		if fichier.begins_with(COPIE.get_file().get_basename()):
			DirAccess.remove_absolute("user://" + fichier)
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


# À mi-hauteur de la rampe, les pieds un peu enfoncés dans une marche.
func _rampe(heros: CharacterBody3D) -> Vector3:
	var lieux: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://scripts/bdd/data/essai/histoire/acte1b/lieux.json"))
	var phare: Dictionary = lieux["phare"]
	for i in 24:
		var sur := Vector3(phare["x"], 0.0, phare["z"]) + Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 24.0) * float(phare["rampe"]["rayon_m"])
		var touche := heros.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(
			sur + Vector3.UP * 11.0, sur + Vector3.UP * 3.0, heros.collision_mask, [heros.get_rid()]))
		if not touche.is_empty():
			return touche["position"] + Vector3.DOWN * 0.3
	return Vector3.INF
