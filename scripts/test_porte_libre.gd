extends SceneTree
## =============================================================================
## test_porte_libre.gd — Plus de squelettes devant le château (carte d'essai)
## =============================================================================
##   godot --headless --path . -s res://scripts/test_porte_libre.gd

const Cartes := preload("res://scripts/cartes.gd")
const PORTE := Vector2(60.0, -10.0)
const MURS := Rect2(51.0, -39.0, 78.0, 78.0)
const MAELLE := Vector2(1.8, -6.0)

var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print("[OK] " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _ouvrir(chemin: String) -> void:
	change_scene_to_file(chemin)
	for i in 600:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == chemin:
			break
	for i in 5:
		await physics_frame


func _postes() -> Array:
	return get_first_node_in_group("postes_ennemis").obtenir_postes().map(
		func(p): return Vector2(p["position"].x, p["position"].z))


func _lancer() -> void:
	print("=== Porte du château dégagée ===")
	var r: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(
		"res://scripts/bdd/data/placement_ennemis.json"))
	await _ouvrir(Cartes.CARTES["jeu"]["scene"])
	var jeu := _postes()
	var porte_jeu: Vector3 = current_scene.get_node("Ennemis/SqueletteGauche1").poste
	await _ouvrir(Cartes.CARTES["essai"]["scene"])
	var essai := _postes()
	_verifier(Catalogue.lister_erreurs().is_empty(), "données valides %s" % [Catalogue.lister_erreurs()])
	_verifier(essai.size() == jeu.size(), "même nombre de squelettes : %d / %d" % [essai.size(), jeu.size()])
	var fautifs := essai.filter(func(p):
		return p.distance_to(PORTE) < r["porte_libre"] or p.distance_to(p.clamp(MURS.position, MURS.end)) < r["murs_libres"])
	_verifier(fautifs.is_empty(), "personne devant la porte ni près des murs %s" % [fautifs])
	var deplaces := Catalogue.deplacements_ennemis()
	var poses: Array = deplaces.values().map(func(v): return Vector2(v[0], v[2]))
	_verifier(not poses.is_empty() and poses.all(func(p):
		return p.distance_to(MAELLE) >= r["loin_du_village"] and p.length() >= r["loin_du_village"]),
		"%d déplacés, aucun près de Maëlle ni du départ" % poses.size())
	var serres := []
	var fixes := essai.filter(func(p): return poses.all(func(q): return p.distance_to(q) > 0.5))
	for p in poses:
		for q in fixes:
			if p.distance_to(q) < r["espacement_minimal"]:
				serres.append([p, q])
	_verifier(serres.is_empty(), "espacement entre groupes respecté %s" % [serres])
	var porte: Node3D = current_scene.get_node_or_null("Ennemis/SqueletteGauche1")
	_verifier(porte == null or Vector2(porte.poste.x, porte.poste.z).distance_to(PORTE) >= r["porte_libre"],
		"les squelettes de la porte reviennent à leur nouveau poste")
	var proche: float = essai.map(func(p): return p.distance_to(MAELLE)).min()
	_verifier(proche < 70.0, "quête faisable : le plus proche de Maëlle à %.0f m" % proche)
	await _ouvrir(Cartes.CARTES["jeu"]["scene"])
	_verifier(current_scene.get_node("Ennemis/SqueletteGauche1").poste.distance_to(porte_jeu) < 0.5,
		"carte de jeu inchangée")

	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)
