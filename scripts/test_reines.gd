extends SceneTree
## =============================================================================
## test_reines.gd — Les deux grandes reines, de part et d'autre du gué du bras de mer
## =============================================================================
##   godot --headless --path . -s res://scripts/test_reines.gd
## Terres du Nord : la route du défilé passe le bras de mer à gué ; une reine de pierre dans l'eau
## de chaque côté, la seconde en miroir. Le gué se marche, rien ne barre le passage, et on les
## voit dès la sortie du défilé.

const Monde := preload("res://scripts/monde/monde.gd")
const EmmeneMoi := preload("res://scripts/emmene_moi.gd")
const SCENE := "res://scenes/mondes/nord.tscn"
const AXE_X := -241.0           # la route, au milieu du gué
const GUE_Z := [378.0, 400.0]   # du sud au nord du gué, sur la route
const SORTIE_DU_DEFILE := Vector2(-238.0, 425.0)
const TRIANGLES_MAX := 10000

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
	var eau := float(Monde.reglages("nord")["terrain"]["niveau_eau"])
	var reines := {}
	for id: String in ["reine_ouest", "reine_est"]:
		reines[id] = current_scene.get_node_or_null("Lieux/" + id) as Node3D
		_verifier(reines[id] != null, "« %s » est posée" % id)
	if reines.values().has(null):
		_finir()
		return
	var ouest: Node3D = reines["reine_ouest"]
	var est: Node3D = reines["reine_est"]
	_verifier(ouest.global_position.x < AXE_X - 12.0 and est.global_position.x > AXE_X + 12.0,
		"une de chaque côté du gué (%.0f et %.0f, route à %.0f)" % [ouest.global_position.x, est.global_position.x, AXE_X])
	for reine: Node3D in [ouest, est]:
		var p := reine.global_position
		_verifier(p.y < eau and Monde.hauteur("nord", p.x, p.z) < eau - 2.0, "%s a les pieds dans l'eau profonde (fond à %.1f m)" % [reine.name, Monde.hauteur("nord", p.x, p.z)])
		var dessins := reine.find_children("*", "MeshInstance3D", true, false)
		var triangles := 0
		for d: MeshInstance3D in dessins:
			triangles += d.mesh.get_faces().size() / 3
		_verifier(triangles > 0 and triangles <= TRIANGLES_MAX, "%s : %d triangles, au plus %d" % [reine.name, triangles, TRIANGLES_MAX])
		var haut := 0.0
		for d: MeshInstance3D in dessins:
			haut = maxf(haut, (d.global_transform * d.get_aabb()).end.y)
		_verifier(haut - eau > 38.0, "%s dépasse l'eau de %.0f m" % [reine.name, haut - eau])
		var oeil := Vector3(SORTIE_DU_DEFILE.x, Monde.hauteur("nord", SORTIE_DU_DEFILE.x, SORTIE_DU_DEFILE.y) + 1.7, SORTIE_DU_DEFILE.y)
		_verifier(_visible(oeil, Vector3(p.x, haut - 1.0, p.z)), "%s se voit dès la sortie du défilé" % reine.name)
	var modeles := [ouest.find_child("Modele", true, false), est.find_child("Modele", true, false)]
	_verifier(modeles[0].scale.x > 0.0 and modeles[1].scale.x < 0.0, "la seconde est la première en miroir")
	var trop_profond := []
	for i in 23:
		var z := lerpf(GUE_Z[0], GUE_Z[1], i / 22.0)
		var sol := Monde.hauteur("nord", AXE_X, z)
		if eau - sol > 0.5:
			trop_profond.append("%.0f : %.2f m" % [z, eau - sol])
	_verifier(trop_profond.is_empty(), "le gué se passe à pied, jamais plus de 50 cm d'eau %s" % [trop_profond])
	var espace: PhysicsDirectSpaceState3D = (current_scene as Node3D).get_world_3d().direct_space_state
	var genes := []
	for dx: float in [-2.5, 0.0, 2.5]:
		var de := Vector3(AXE_X + dx, eau + 1.0, GUE_Z[1] + 6.0)
		var vers := Vector3(AXE_X + dx, eau + 1.0, GUE_Z[0] - 6.0)
		var choc := espace.intersect_ray(PhysicsRayQueryParameters3D.create(de, vers, 1))
		if not choc.is_empty() and choc["collider"] is Node and (reines.values().any(func(r: Node3D) -> bool: return r.is_ancestor_of(choc["collider"]))):
			genes.append(dx)
	_verifier(genes.is_empty(), "les reines ne barrent pas le gué %s" % [genes])
	var lieu: Dictionary = EmmeneMoi.donnees()["lieux"].filter(func(l: Dictionary) -> bool: return l["id"] == "reines").front()
	var portees := get_nodes_in_group(lieu.get("groupe", "?"))
	_verifier(portees.size() == 1, "/lieu reines trouve une seule reine (%d)" % portees.size())
	if portees.size() == 1:
		var p: Vector3 = (portees[0] as Node3D).global_position + Vector3(lieu["decale"][0], 0.0, lieu["decale"][1])
		_verifier(eau - Monde.hauteur("nord", p.x, p.z) <= 0.5, "/lieu reines pose le héros au gué (%.0f ; %.0f, %.2f m d'eau)" % [p.x, p.z, eau - Monde.hauteur("nord", p.x, p.z)])
	_finir()


# Le relief ne coupe pas la ligne de l'œil au but.
func _visible(oeil: Vector3, but: Vector3) -> bool:
	var pas := int(oeil.distance_to(but) / 2.0)
	for i in range(1, pas):
		var p := oeil.lerp(but, float(i) / pas)
		if Monde.hauteur("nord", p.x, p.z) > p.y:
			return false
	return true


func _finir() -> void:
	print("RÉSULTAT : %s" % ("SUCCÈS" if _echecs == 0 else "%d ÉCHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)
