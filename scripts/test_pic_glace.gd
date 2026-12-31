extends SceneTree
## =============================================================================
## test_pic_glace.gd — Le grand pic glacé au nord des terres du Nord, le volcan au large à l'ouest
## =============================================================================
##   godot --headless --path . -s res://scripts/test_pic_glace.gd
## Deux décors lointains : posés hors du terrain, sans ombre ni collision, légers, et leur
## sommet se voit des points de vue choisis, au-dessus du relief.

const Monde := preload("res://scripts/monde/monde.gd")
const SCENE := "res://scenes/mondes/nord.tscn"
const TRIANGLES_MAX := 3000
## Chaque montagne, et d'où on doit la voir : [x, z] au sol, l'œil à 1,7 m.
const MONTAGNES := {
	"pic_glace": {"depart": [-170.0, 262.0], "gué": [-168.0, -62.0], "lac": [-158.0, 74.0]},
	"volcan": {"depart": [-170.0, 262.0], "phare": [-572.0, 172.0]},
}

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
	for id: String in MONTAGNES:
		_montagne(id, MONTAGNES[id])
	_finir()


func _montagne(id: String, points_de_vue: Dictionary) -> void:
	print("— %s" % id)
	var pic := current_scene.get_node_or_null("Lieux/" + id) as Node3D
	_verifier(pic != null, "%s est posé" % id)
	if pic == null:
		return
	var dessins := pic.find_children("*", "MeshInstance3D", true, false)
	_verifier(dessins.size() == 1, "un seul dessin (%d)" % dessins.size())
	var dessin := dessins[0] as MeshInstance3D
	var triangles := dessin.mesh.get_faces().size() / 3
	_verifier(triangles <= TRIANGLES_MAX, "%d triangles, au plus %d" % [triangles, TRIANGLES_MAX])
	_verifier(dessin.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "sans ombre")
	_verifier(dessin.material_override is ShaderMaterial, "avec sa matière de montagne lointaine")
	_verifier(pic.find_children("*", "CollisionObject3D", true, false).is_empty(), "sans collision")
	var boite := dessin.global_transform * dessin.mesh.get_aabb()
	var bords := Monde.etendue(Rect2())
	# Sa base est très large : seul son bord le plus lointain peut passer sous la fin du terrain.
	var milieu := Vector2(pic.global_position.x, pic.global_position.z)
	_verifier(not bords.has_point(milieu) and _distance_au_bord(bords, milieu) > boite.size.x * 0.4,
		"posé hors du terrain, à %.0f m de son bord" % _distance_au_bord(bords, milieu))
	var sommet := boite.get_center() + Vector3.UP * boite.size.y * 0.45
	print("sommet vers %s, %.0f m de haut au-dessus de zéro" % [sommet.round(), boite.end.y])
	var camera := root.get_camera_3d()
	for nom: String in points_de_vue:
		var p: Array = points_de_vue[nom]
		var oeil := Vector3(p[0], maxf(Monde.hauteur("nord", p[0], p[1]), -0.6) + 1.7, p[1])
		_verifier(_visible(oeil, sommet), "du %s, on voit son sommet, à %.0f m" % [nom, oeil.distance_to(sommet)])
		_verifier(camera.far > oeil.distance_to(boite.get_center()) + boite.size.length() * 0.5,
			"la caméra va jusqu'à lui depuis le %s (%.0f m)" % [nom, camera.far])


func _distance_au_bord(bords: Rect2, p: Vector2) -> float:
	return Vector2(maxf(maxf(bords.position.x - p.x, p.x - bords.end.x), 0.0),
		maxf(maxf(bords.position.y - p.y, p.y - bords.end.y), 0.0)).length()


# Le relief ne coupe pas la ligne de l'œil au sommet.
func _visible(oeil: Vector3, but: Vector3) -> bool:
	var pas := int(oeil.distance_to(but) / 3.0)
	for i in range(1, pas):
		var p := oeil.lerp(but, float(i) / pas)
		if Monde.hauteur("nord", p.x, p.z) > p.y:
			return false
	return true


func _finir() -> void:
	print("RÉSULTAT : %s" % ("SUCCÈS" if _echecs == 0 else "%d ÉCHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)
