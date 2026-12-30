extends MeshInstance3D
## =============================================================================
## fil_ombre.gd — Un fil d'ombre tendu entre le héros et ce qu'il touche
## =============================================================================
## Un seul ruban, un seul dessin, face à la caméra ; il pend, tremble, puis s'amincit et
## disparaît. Godot n'a pas de ruban tout fait (voir aussi effets_heros/trainee.gd).
##     monde.add_child(FilOmbre.tendre(heros, cible, 0.35, 0.12, couleurs))

const MATIERE := preload("res://scripts/fil_ombre.gdshader")
const MORCEAUX := 14
const HAUTEUR := Vector3(0.0, 1.15, 0.0)

var _bouts: Array[WeakRef] = []           # l'un ou l'autre peut disparaître avant le fil
var _places: Array[Vector3] = []          # sa dernière place connue
var _duree := 0.35
var _largeur := 0.12
var _age := 0.0
var _creux := 0.0
var _matiere := ShaderMaterial.new()


static func tendre(depart: Node3D, cible: Node3D, duree: float, largeur: float, couleurs: Dictionary) -> MeshInstance3D:
	var fil: MeshInstance3D = (load("res://scripts/fil_ombre.gd") as GDScript).new()
	for bout: Node3D in [depart, cible]:
		fil._bouts.append(weakref(bout))
		fil._places.append(bout.global_position + HAUTEUR)
	fil._duree = duree
	fil._largeur = largeur
	fil._creux = randf_range(-0.5, 0.5)
	fil._matiere.set_shader_parameter("coeur", Color(str(couleurs["coeur"])))
	fil._matiere.set_shader_parameter("bord", Color(str(couleurs["bord_du_fil"])))
	fil._matiere.set_shader_parameter("lueur", Color(str(couleurs["bord"])))
	return fil


func _init() -> void:
	mesh = ImmediateMesh.new()
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	top_level = true  # les points sont donnés dans le monde
	_matiere.shader = MATIERE
	material_override = _matiere


func _ready() -> void:
	global_transform = Transform3D.IDENTITY


func _process(delta: float) -> void:
	_age += delta
	if _age >= _duree:
		queue_free()
		return
	for i in 2:
		var bout := _bouts[i].get_ref() as Node3D
		if bout != null and bout.is_inside_tree():
			_places[i] = bout.get_global_transform_interpolated().origin + HAUTEUR
	_matiere.set_shader_parameter("vie", 1.0 - _age / _duree)
	_dessiner(_places[0], _places[1])


func _dessiner(a: Vector3, b: Vector3) -> void:
	var maillage := mesh as ImmediateMesh
	maillage.clear_surfaces()
	var camera := get_viewport().get_camera_3d()
	if camera == null or a.distance_to(b) < 0.1:
		return
	var cote := (b - a).cross(Vector3.UP).normalized() * _creux
	var avant := a - (b - a) / MORCEAUX
	maillage.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in MORCEAUX + 1:
		var part := float(i) / MORCEAUX
		var arc := sin(part * PI)
		var ici := a.lerp(b, part) + cote * arc + Vector3.DOWN * arc * 0.25 \
			+ Vector3.UP * sin(part * 17.0 + _age * 40.0) * 0.05 * arc
		var travers := (ici - avant).cross(camera.global_position - ici).normalized() * _largeur * 0.5
		for bout: float in [0.0, 1.0]:
			maillage.surface_set_uv(Vector2(bout, part * a.distance_to(b)))
			maillage.surface_add_vertex(ici + travers * (bout * 2.0 - 1.0))
		avant = ici
	maillage.surface_end()
