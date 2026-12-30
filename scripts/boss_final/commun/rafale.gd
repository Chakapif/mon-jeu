extends MeshInstance3D
## =============================================================================
## rafale.gd — Une rafale devant les yeux : on change de monde derrière elle
## =============================================================================
## Une bulle de sable, de brume ou de cendre, autour de la tête du héros et de sa caméra :
## rien n'est dessiné sur l'écran. Elle couvre tout, puis se déchire et disparaît seule.

const RAFALE := preload("res://scripts/boss_final/commun/rafale.gdshader")
const BRUIT := preload("res://assets/boss_final/monde/bruit.webp")


## [param vient_s] : le temps qu'elle met à couvrir la vue ; 0 : elle y est déjà.
static func poser(joueur: Node3D, teinte: Color, vient_s: float, tient_s: float, part_s: float) -> void:
	var rafale: MeshInstance3D = new()
	joueur.add_child(rafale)
	rafale._souffler(teinte, vient_s, tient_s, part_s)


func _souffler(teinte: Color, vient_s: float, tient_s: float, part_s: float) -> void:
	var bulle := SphereMesh.new()
	bulle.radius = 10.0
	bulle.height = 20.0
	bulle.radial_segments = 16
	bulle.rings = 8
	mesh = bulle
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var matiere := ShaderMaterial.new()
	matiere.shader = RAFALE
	matiere.render_priority = 100
	matiere.set_shader_parameter("bruit", BRUIT)
	matiere.set_shader_parameter("teinte", teinte)
	matiere.set_shader_parameter("ombre", teinte.darkened(0.45))
	matiere.set_shader_parameter("cache", 0.0 if vient_s > 0.0 else 1.0)
	material_override = matiere
	var fondu := create_tween()
	if vient_s > 0.0:
		fondu.tween_property(matiere, "shader_parameter/cache", 1.0, vient_s)
	fondu.tween_interval(tient_s)
	fondu.tween_property(matiere, "shader_parameter/cache", 0.0, part_s)
	fondu.tween_callback(queue_free)
