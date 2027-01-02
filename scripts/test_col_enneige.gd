extends SceneTree
## =============================================================================
## test_col_enneige.gd — Le col enneigé des terres du Nord
## =============================================================================
##   godot --headless --path . -s res://scripts/test_col_enneige.gd
## Ses neuf roches posées sur le relief, couvertes de neige, qui arrêtent le héros ; la neige au
## sol et la neige au vent ; le passage du milieu reste libre.

const Monde := preload("res://scripts/monde/monde.gd")
const SCENE := "res://scenes/mondes/nord.tscn"
const ROCHES := 9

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
	var lieu := current_scene.get_node_or_null("Lieux/col_enneige") as Node3D
	_verifier(lieu != null, "le col est posé")
	if lieu == null:
		_finir()
		return
	var col := lieu.get_child(0) as Node3D
	var roches := col.find_children("Roche*", "", false, false)
	_verifier(roches.size() == ROCHES, "%d roches" % roches.size())
	var couvertes := 0
	var arretent := 0
	var posees := 0
	for roche: Node3D in roches:
		var dessin := roche.get_node_or_null("Roche") as MeshInstance3D
		if dessin != null and dessin.material_override is ShaderMaterial \
				and float((dessin.material_override as ShaderMaterial).get_shader_parameter("couche_seuil")) <= 1.0:
			couvertes += 1
		if not roche.find_children("*", "StaticBody3D", true, false).is_empty():
			arretent += 1
		if dessin != null:
			var boite := dessin.global_transform * dessin.get_aabb()
			var sol := Monde.hauteur("nord", roche.global_position.x, roche.global_position.z)
			if boite.position.y < sol + 0.1:
				posees += 1
	_verifier(couvertes == ROCHES, "toutes couvertes de neige sur le dessus (%d)" % couvertes)
	_verifier(arretent == ROCHES, "toutes arrêtent le héros (%d)" % arretent)
	_verifier(posees == ROCHES, "toutes posées dans le sol, aucune ne flotte (%d)" % posees)
	var nappe := col.get_node_or_null("NeigeAuSol") as MeshInstance3D
	_verifier(nappe != null and nappe.mesh.get_faces().size() / 3 > 2000, "la neige au sol, sur le relief")
	if nappe != null:
		var milieu := nappe.global_position
		var sous := Monde.hauteur("nord", milieu.x, milieu.z)
		var faces := nappe.mesh.get_faces()
		var proche := INF
		for p: Vector3 in faces:
			if Vector2(p.x, p.z).length() < 1.6:
				proche = minf(proche, absf(nappe.global_position.y + p.y - sous))
		_verifier(proche < 0.3, "elle suit le relief au milieu (%.2f m d'écart)" % proche)
	_verifier(col.get_node_or_null("NeigeAuVent") is GPUParticles3D, "la neige au vent")
	var espace := (current_scene as Node3D).get_world_3d().direct_space_state
	var de := col.global_transform * Vector3(0, 0, 30)
	var vers := col.global_transform * Vector3(0, 0, -30)
	var libre := true
	for k in 13:
		var a := de.lerp(vers, k / 13.0)
		var b := de.lerp(vers, (k + 1) / 13.0)
		a.y = Monde.hauteur("nord", a.x, a.z) + 1.2
		b.y = Monde.hauteur("nord", b.x, b.z) + 1.2
		var choc := espace.intersect_ray(PhysicsRayQueryParameters3D.create(a, b))
		if not choc.is_empty() and col.is_ancestor_of(choc["collider"]):
			libre = false
			print("    bute sur %s vers %s" % [choc["collider"].get_parent().name, (choc["position"] as Vector3).round()])
	_verifier(libre, "le passage du milieu est libre, sur 60 m")
	_finir()


func _finir() -> void:
	print("RÉSULTAT : %s" % ("SUCCÈS" if _echecs == 0 else "%d ÉCHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)
