extends SceneTree
## =============================================================================
## test_caverne_au_lac.gd — La caverne au lac des terres du Nord
## =============================================================================
##   godot --headless --path . -s res://scripts/test_caverne_au_lac.gd
## Ses trois peaux (sol, voûte, flanc) arrêtent le héros ; l'entrée est ouverte et mène au lac ; on
## marche sur le sol de la caverne ; le lac, la cascade, la torche et les lueurs sont là.

const SCENE := "res://scenes/mondes/nord.tscn"

var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _lancer() -> void:
	Catalogue.choisir_reglages("essai")
	change_scene_to_file(SCENE)
	for i in 600:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == SCENE:
			break
	for i in 30:
		await physics_frame
	var lieu := current_scene.get_node_or_null("Lieux/caverne_au_lac") as Node3D
	_verifier(lieu != null, "la caverne est posée")
	if lieu == null:
		_finir()
		return
	var caverne := lieu.get_child(0) as Node3D
	var peaux := caverne.get_node_or_null("Peaux") as Node3D
	var arretent := 0
	for nom: String in ["Sol", "Voute", "Flanc"]:
		var peau := peaux.get_node_or_null(nom) if peaux != null else null
		if peau != null and not peau.find_children("*", "StaticBody3D", true, false).is_empty() \
				and (peau as MeshInstance3D).material_override != null:
			arretent += 1
	_verifier(arretent == 3, "le sol, la voûte et le flanc, habillés de pierre, arrêtent le héros (%d)" % arretent)
	var roches := caverne.find_children("Roche*", "", false, false)
	_verifier(roches.size() > 30, "%d roches, stalactites et colonnes" % roches.size())
	_verifier(caverne.get_node_or_null("Lac") is MeshInstance3D, "le lac")
	_verifier(caverne.get_node_or_null("Cascade") is MeshInstance3D, "la cascade")
	var lueurs := 0
	for nom: String in ["Torche", "Puits", "Fond", "Salle"]:
		if caverne.get_node_or_null(nom) is OmniLight3D:
			lueurs += 1
	_verifier(lueurs == 4, "la torche et les trois lueurs (%d)" % lueurs)
	var espace := (current_scene as Node3D).get_world_3d().direct_space_state
	var rayon := func(a: Vector3, b: Vector3) -> Dictionary:
		return espace.intersect_ray(PhysicsRayQueryParameters3D.create(caverne.to_global(a), caverne.to_global(b)))
	var entree: Dictionary = rayon.call(Vector3(3.5, 2.2, 26), Vector3(3.5, 2.2, 4))
	_verifier(entree.is_empty() or not caverne.is_ancestor_of(entree["collider"]),
		"l'entrée est ouverte, du dehors jusqu'à la salle (%s)" % entree.get("collider"))
	var sol: Dictionary = rayon.call(Vector3(-6, 6, 2), Vector3(-6, -3, 2))
	var dessus: float = caverne.to_local(sol.get("position", caverne.global_position)).y
	_verifier(not sol.is_empty() and caverne.is_ancestor_of(sol["collider"]) and dessus > 0.5 and dessus < 2.0,
		"on marche sur le sol de la salle, à %.2f m" % dessus)
	var voute: Dictionary = rayon.call(Vector3(0, 3, -8), Vector3(0, 30, -8))
	_verifier(not voute.is_empty() and caverne.is_ancestor_of(voute["collider"]), "la voûte ferme le dessus de la salle")
	_finir()


func _finir() -> void:
	print("RÉSULTAT : %s" % ("SUCCÈS" if _echecs == 0 else "%d ÉCHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)
