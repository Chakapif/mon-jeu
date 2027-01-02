extends SceneTree
## =============================================================================
## test_canyon_de_lave.gd — Le canyon de lave des terres du Nord
## =============================================================================
##   godot --headless --path . -s res://scripts/test_canyon_de_lave.gd
## Ses falaises et ses rochers posés sur le relief, qui arrêtent le héros ; la coulée qui suit son
## lit, brûle au milieu et pas sur la route ; ses lueurs et ses braises ; la route reste libre.

const Monde := preload("res://scripts/monde/monde.gd")
const SCENE := "res://scenes/mondes/nord.tscn"
const ROCHES := 11
## La route, dans le repère du lieu : x, et de z à z.
const ROUTE := [1.0, 40.0, -60.0]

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
	var lieu := current_scene.get_node_or_null("Lieux/canyon_de_lave") as Node3D
	_verifier(lieu != null, "le canyon est posé")
	if lieu == null:
		_finir()
		return
	var canyon := lieu.get_child(0) as Node3D
	var roches := canyon.find_children("Roche*", "", false, false)
	_verifier(roches.size() == ROCHES, "%d roches" % roches.size())
	var bonnes := 0
	for roche: Node3D in roches:
		var dessin := roche.get_node_or_null("Roche") as MeshInstance3D
		var boite := dessin.global_transform * dessin.get_aabb() if dessin != null else AABB()
		if dessin != null and dessin.material_override is ShaderMaterial \
				and not roche.find_children("*", "StaticBody3D", true, false).is_empty() \
				and boite.position.y < Monde.hauteur("nord", roche.global_position.x, roche.global_position.z) + 0.1:
			bonnes += 1
	_verifier(bonnes == ROCHES, "chacune avec sa matière brûlée, arrête le héros, posée dans le sol (%d)" % bonnes)
	var coulee := canyon.get_node_or_null("Coulee") as MeshInstance3D
	_verifier(coulee != null and coulee.mesh.get_faces().size() / 3 > 400, "la coulée, en ruban")
	var cours: PackedVector4Array = canyon.get("cours")
	var milieu := cours[cours.size() / 2]
	var dans := canyon.to_global(Vector3(milieu.x, 0, milieu.z))
	dans.y = Monde.hauteur("nord", dans.x, dans.z)
	var route := canyon.to_global(Vector3(ROUTE[0], 0, milieu.z))
	route.y = Monde.hauteur("nord", route.x, route.z)
	_verifier(canyon.dans_la_lave(dans), "au milieu de la coulée, la lave brûle")
	_verifier(not canyon.dans_la_lave(route), "sur la route, à côté, elle ne brûle pas")
	_verifier(not canyon.dans_la_lave(dans + Vector3.UP * 2.0), "en sautant par-dessus, elle ne brûle pas")
	var lueurs := canyon.find_children("Lueur*", "OmniLight3D", false, false)
	_verifier(lueurs.size() == 4, "ses %d lueurs rouges" % lueurs.size())
	_verifier(canyon.get_node_or_null("Braises") is GPUParticles3D, "les braises qui montent")
	var espace := (current_scene as Node3D).get_world_3d().direct_space_state
	var de := canyon.global_transform * Vector3(ROUTE[0], 0, ROUTE[1])
	var vers := canyon.global_transform * Vector3(ROUTE[0], 0, ROUTE[2])
	var libre := true
	for k in 20:
		var a := de.lerp(vers, k / 20.0)
		var b := de.lerp(vers, (k + 1) / 20.0)
		a.y = Monde.hauteur("nord", a.x, a.z) + 1.2
		b.y = Monde.hauteur("nord", b.x, b.z) + 1.2
		var choc := espace.intersect_ray(PhysicsRayQueryParameters3D.create(a, b))
		if not choc.is_empty() and canyon.is_ancestor_of(choc["collider"]):
			libre = false
			print("    bute sur %s vers %s" % [choc["collider"].get_parent().name, (choc["position"] as Vector3).round()])
	_verifier(libre, "la route le long de la coulée est libre, sur 100 m")
	_finir()


func _finir() -> void:
	print("RÉSULTAT : %s" % ("SUCCÈS" if _echecs == 0 else "%d ÉCHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)
