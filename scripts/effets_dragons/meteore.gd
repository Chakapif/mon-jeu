extends "res://scripts/effets_dragons/zone_dragon.gd"
## Une météorite de Cethiel : des braises pleuvent et l'herbe roussit là où elle tombera ; le
## rocher en feu arrive de loin ; au choc, une gerbe de feu et de terre, des dalles
## redressées, et le rocher à demi enterré qui refroidit. Le rocher, sa traînée et sa roche
## sont ceux des météorites de la carte (meteorite_vue.gd).

const Roche := preload("res://scripts/effets_zone/roche.gd")
const Vue := preload("res://scripts/meteorite_vue.gd")
const D_OU := Vector3(9.0, 28.0, 0.0)

var _grains := {}
var _rocher: Node3D
var _eclair: OmniLight3D


## Un rocher en feu et sa traînée. [param echelle] : 1 pour un rocher de 1,5 m de rayon.
static func rocher(parent: Node, echelle: float) -> Node3D:
	var chute: Node3D = Vue.CHUTE.instantiate()
	chute.top_level = true
	chute.scale = Vector3.ONE * echelle
	var pierre := MeshInstance3D.new()
	pierre.name = "Rocher"
	pierre.mesh = Vue._mesh_rocher()
	pierre.material_override = Vue._matiere_roche(0.5)
	var fissures := ShaderMaterial.new()
	fissures.shader = Vue.FISSURES
	fissures.set_shader_parameter("avance", 1.0)
	fissures.set_shader_parameter("densite", 1.6)
	fissures.set_shader_parameter("couleur", Color(1.0, 0.45, 0.1))
	pierre.material_overlay = fissures
	pierre.scale = Vector3.ONE * 1.5
	chute.add_child(pierre)
	parent.add_child(chute)
	return chute


## Le rocher arrive : il touche le sol dans [param duree] secondes.
func tomber(duree: float) -> void:
	_rocher = rocher(self, _portee / Vue.RAYON_DES_SCENES)
	_rocher.global_position = global_position + D_OU
	var chute := _rocher.create_tween().set_parallel()
	chute.tween_property(_rocher, "global_position", global_position, duree)
	chute.tween_property(_rocher.get_node("Rocher"), "rotation", Vector3(5.0, 1.0, 7.0), duree)


func _semer() -> Dictionary:
	var braises := PackedFloat32Array()
	for i in int(fiche["braises"]):
		var p := un_point()
		var haut := hasard.randf_range(5.0, 10.0)
		var duree := hasard.randf_range(0.9, 1.4)
		Nuees.grain(braises, p + Vector3(1.6, haut, 0.0), Vector3(-1.6, -haut, 0.0) / duree, hasard.randf_range(0.0, 1.5), duree,
			hasard.randf_range(0.05, 0.12), Vector3.ZERO, hasard.randf(), 0.0, 0.0, 2.2)
	var fumees := PackedFloat32Array()
	for i in int(fiche["fumees"]):
		Nuees.grain(fumees, un_point() + Vector3.UP * 0.2, Vector3(0, hasard.randf_range(0.5, 1.1), 0), hasard.randf_range(0.0, 1.5),
			hasard.randf_range(1.2, 1.8), hasard.randf_range(0.7, 1.4), Vector3(0, 0.3, hasard.randf_range(-0.6, 0.6)), hasard.randf(), 0.9)
	var feu := PackedFloat32Array()
	for i in int(fiche["gerbe"]):
		var sens := Vector2.RIGHT.rotated(hasard.randf() * TAU) * hasard.randf()
		Nuees.grain(feu, Vector3(sens.x, 0.4, sens.y), Vector3(sens.x * 5.0, hasard.randf_range(2.0, 7.5), sens.y * 5.0), hasard.randf() * 0.12,
			hasard.randf_range(0.45, 0.9), hasard.randf_range(1.8, 3.4), Vector3(0, 1.6, hasard.randf_range(-2, 2)), hasard.randf(), 0.5, hasard.randf())
	var flammes := PackedFloat32Array()
	for i in int(fiche["flammes"]):
		var p := un_point() * Vector3(0.75, 1.0, 0.75)
		Nuees.grain(flammes, p, Vector3.ZERO, hasard.randf_range(0.05, 0.3), hasard.randf_range(1.0, 3.0), hasard.randf_range(1.0, 2.4),
			Vector3.ZERO, hasard.randf(), 0.0, 0.0, hasard.randf_range(0.8, 1.2))
	var pierres := PackedFloat32Array()
	# Le premier : le rocher lui-même, à demi enterré.
	Nuees.grain(pierres, Vector3(0.0, -0.1, 0.0), Vector3.ZERO, 0.0, float(fiche["reste_s"]) * 0.8, 2.0, Vector3.ZERO, 0.37)
	for i in int(fiche["pierres"]):
		var p := un_point()
		var dehors := Vector3(p.x, 0, p.z).normalized()
		Nuees.grain(pierres, p * 0.6, dehors * hasard.randf_range(1.5, 5.5) + Vector3.UP * hasard.randf_range(3.5, 9.0), hasard.randf() * 0.05,
			hasard.randf_range(2.0, 4.5), hasard.randf_range(0.12, 0.5), Vector3(16, 0, hasard.randf_range(3, 10)), hasard.randf())
	var dalles := PackedFloat32Array()
	for i in int(fiche["dalles"]):
		var sens := Vector2.RIGHT.rotated((i + hasard.randf() * 0.6) * TAU / int(fiche["dalles"]))
		var p := sens * _portee * hasard.randf_range(0.6, 0.82)
		Nuees.grain(dalles, Vector3(p.x, sol(p) - 0.1, p.y), Vector3(sens.x, 0, sens.y) * hasard.randf_range(0.35, 0.8), hasard.randf() * 0.05,
			hasard.randf_range(2.4, 3.6), hasard.randf_range(0.7, 1.5), Vector3(0, 0, hasard.randf() * TAU), hasard.randf(), 0, 0, hasard.randf_range(1.5, 2.4))
	var fumee := PackedFloat32Array()
	for i in int(fiche["nuage"]):
		var sens := Vector2.RIGHT.rotated(hasard.randf() * TAU)
		Nuees.grain(fumee, Vector3(sens.x, 0.5, sens.y), Vector3(sens.x * hasard.randf_range(0.5, 4.0), hasard.randf_range(0.6, 5.0), sens.y * hasard.randf_range(0.5, 4.0)),
			hasard.randf() * 0.25, hasard.randf_range(1.4, 3.2), hasard.randf_range(1.4, 2.8), Vector3(0, 1.6, hasard.randf_range(-0.8, 0.8)), hasard.randf(), 0.9)
	return {"braises": braises, "fumees": fumees, "feu": feu, "flammes": flammes, "pierres": pierres, "dalles": dalles, "fumee": fumee}


func _montrer(grains: Dictionary) -> void:
	_grains = grains
	nuee(Nuees.ETINCELLES, Nuees.carre(), grains["braises"], teintes({"teinte": "feu", "coeur": "coeur"}).merged({"boucle_s": 1.5}))
	nuee(Nuees.FUMEE, Nuees.carre(), grains["fumees"], teintes({"teinte": "fumee", "lueur": "braise"}).merged({"boucle_s": 1.8, "braise": 0.7, "opacite": 0.5}))


func _frapper() -> void:
	if is_instance_valid(_rocher):
		_rocher.get_node("Rocher").visible = false
		_rocher.get_node("Lumiere").visible = false
		for traine: CPUParticles3D in [_rocher.get_node("Feu"), _rocher.get_node("Fumee")]:
			traine.emitting = false
		_rocher.create_tween().tween_callback(_rocher.queue_free).set_delay(Vue.TRAINEE)
	var roche := teintes({"teinte": "roche", "lueur": "braise"})
	var feu := teintes({"teinte": "feu", "coeur": "coeur"}).merged({"teinter": matiere["teinter"]})
	nuee_du_coup(Nuees.PIQUES, Roche.pic(6, 2), _grains["dalles"], roche.merged({"chaud": 0.7}))
	nuee_du_coup(Nuees.PIERRES, Nuees.caillou(2), _grains["pierres"], roche.merged({"chaud": 1.0}))
	nuee_du_coup(Nuees.FUMEE, Nuees.carre(), _grains["fumee"], teintes({"teinte": "fumee", "lueur": "feu"}).merged({"braise": 0.9, "opacite": 0.6}))
	nuee_du_coup(Nuees.FLAMMES, Nuees.carre(), _grains["flammes"], feu)
	nuee_du_coup(Nuees.FEU, Nuees.carre(), _grains["feu"], feu.merged({"image_1": 13.0}))
	_eclair = OmniLight3D.new()
	_eclair.light_color = Color(matiere["feu"])
	_eclair.light_energy = 5.0
	_eclair.omni_range = 14.0
	_eclair.position = Vector3.UP * 2.0
	add_child(_eclair)
	_eclair.create_tween().tween_property(_eclair, "light_energy", 0.0, 0.9)
