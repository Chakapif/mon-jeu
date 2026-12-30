extends Node3D
## Un feu des vivants : la flamme (flamme.gdshader) et sa lumière. Éteint, il ne reste rien.
##     var feu := Flamme.poser(brasero, Vector3(0, 0.75, 0), 1.3, 12.0)
##     feu.force = 0.4      # de 0 (éteint) à 1

const SHADER := preload("res://scripts/grand_siege/flamme.gdshader")
const CHAUD := Color(1.0, 0.56, 0.24)
const FROID := Color(0.42, 0.74, 1.0)

var force := 1.0:
	set(v):
		force = clampf(v, 0.0, 1.0)
		_matiere.set_shader_parameter("force", force)
		visible = force > 0.02

var _matiere := ShaderMaterial.new()
var _lampe: OmniLight3D
var _energie := 0.0
var _decale := randf() * 50.0


static func poser(objet: Node3D, ou: Vector3, taille: float, portee := 0.0, energie := 2.4, froide := false) -> Node3D:
	var feu: Node3D = (load("res://scripts/grand_siege/flamme.gd") as GDScript).new()
	feu.position = ou
	feu._batir(taille, portee, energie, froide)
	objet.add_child(feu)
	return feu


func _batir(taille: float, portee: float, energie: float, froide: bool) -> void:
	_matiere.shader = SHADER
	if froide:  # les morts
		_matiere.set_shader_parameter("coeur", Color(0.82, 0.95, 1.0))
		_matiere.set_shader_parameter("bord", Color(0.16, 0.5, 0.78))
	var carre := QuadMesh.new()
	carre.size = Vector2(0.9, 1.25)
	carre.center_offset = Vector3(0, 0.6, 0)
	carre.material = _matiere
	var vue := MeshInstance3D.new()
	vue.mesh = carre
	vue.scale = Vector3.ONE * taille
	vue.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	vue.extra_cull_margin = taille
	add_child(vue)
	if portee > 0.0:
		_lampe = OmniLight3D.new()
		_lampe.light_color = FROID if froide else CHAUD
		_lampe.omni_range = portee
		_lampe.omni_attenuation = 1.2
		_lampe.position.y = 0.9 * taille
		_lampe.distance_fade_enabled = true
		_lampe.distance_fade_begin = 70.0
		_lampe.distance_fade_length = 20.0
		add_child(_lampe)
	_energie = energie


func _process(_delta: float) -> void:
	if _lampe != null:
		var t := Time.get_ticks_msec() / 1000.0 + _decale
		_lampe.light_energy = _energie * force * (0.86 + 0.09 * sin(t * 11.0) + 0.05 * sin(t * 23.7))
