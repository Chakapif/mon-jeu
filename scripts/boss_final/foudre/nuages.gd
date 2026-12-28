extends Node3D
## =============================================================================
## nuages.gd — L'orage autour de l'arène : une mer de nuages et deux rideaux
## =============================================================================
## Trois grandes surfaces et une seule texture de bruit : presque rien à calculer,
## quelle que soit la taille. La mer passe sous l'arène et cache la carte.
## Le tonnerre de la mort de l'Élémentaire les chasse (souffler).

const NUAGE := preload("res://scripts/boss_final/foudre/nuages.gdshader")
const AVANT_TOUT := -20  # sous le rail, les cercles et les cases, transparents aussi

var _r: Dictionary = ReglagesBossFinal.lire("foudre")["nuages_d_orage"]
var _matieres: Array[ShaderMaterial] = []


func _ready() -> void:
	var bruit := creer_bruit()
	for rideau: Array in _r["rideaux_m"]:
		var tour := CylinderMesh.new()
		tour.top_radius = float(rideau[0])
		tour.bottom_radius = tour.top_radius
		tour.height = float(rideau[2]) - float(rideau[1])
		tour.cap_top = false
		tour.cap_bottom = false
		tour.radial_segments = 48
		tour.rings = 1
		_poser(tour, (float(rideau[1]) + float(rideau[2])) / 2.0, bruit, {"tours": float(rideau[3]), "derive": float(rideau[4])})
	var mer := PlaneMesh.new()
	mer.size = Vector2.ONE * 340.0
	_poser(mer, float(_r["mer_m"]), bruit, {"a_plat": 1.0})


## La texture de tous les nuages : le ciel, et ceux où l'on saute (phase_circuit.gd).
static func creer_bruit() -> NoiseTexture2D:
	var relief := FastNoiseLite.new()
	relief.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	relief.seed = 5
	relief.frequency = 0.012
	relief.fractal_octaves = 5
	var bruit := NoiseTexture2D.new()
	bruit.width = 512
	bruit.height = 512
	bruit.seamless = true
	bruit.generate_mipmaps = true
	bruit.noise = relief
	return bruit


## Ils s'éloignent et se dissipent en [param duree] secondes : le ciel est dégagé.
func souffler(duree: float) -> void:
	var souffle := create_tween()
	souffle.tween_property(self, "scale", Vector3(1.6, 1.0, 1.6), duree).set_ease(Tween.EASE_OUT)
	souffle.parallel().tween_method(_densite, 1.0, 0.0, duree)
	souffle.tween_callback(hide)


func _densite(part: float) -> void:
	for matiere in _matieres:
		matiere.set_shader_parameter("densite", part)


func _poser(forme: Mesh, hauteur: float, bruit: Texture2D, reglages: Dictionary) -> void:
	var matiere := ShaderMaterial.new()
	matiere.shader = NUAGE
	matiere.render_priority = AVANT_TOUT - _matieres.size()
	matiere.set_shader_parameter("bruit", bruit)
	for nom: String in reglages:
		matiere.set_shader_parameter(nom, reglages[nom])
	_matieres.append(matiere)
	var nappe := MeshInstance3D.new()
	nappe.mesh = forme
	nappe.material_override = matiere
	nappe.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	nappe.position.y = hauteur
	add_child(nappe)
