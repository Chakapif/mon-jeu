extends Node3D
## =============================================================================
## effet_lance.gd — Un effet d'objet lancé, de l'éclat à ce qui en reste
## =============================================================================
## Il compte son âge et le donne à ses matières : tout le mouvement est dans les
## shaders. Fabriqué par effets_lances.gd ; s'efface tout seul.

var age := 0.0
var duree := 5.0
var effet := ""            # « effet » de l'objet : "givre", "attirer"...
var rayon := 0.0
var pied := Vector3.ZERO   # le sol, sous le point d'arrivée
var normale := Vector3.UP  # celle du sol, à cet endroit

var _partagees := {}                     # nom -> matière commune à tous les ennemis pris
var _matieres: Array[ShaderMaterial] = []
var _fumees: Array[ShaderMaterial] = []  # celles qui s'ouvrent autour du héros
var _cristaux: Array = []                # [matière, retard] de Glacilux
var _suites: Array = []                  # [âge, geste], dans l'ordre


## [param matiere] recevra l'âge de l'effet.
func suivre(matiere: ShaderMaterial, fumee := false) -> void:
	_matieres.append(matiere)
	if fumee:
		_fumees.append(matiere)


func suivre_cristaux(matiere: ShaderMaterial, retard: float) -> void:
	_cristaux.append([matiere, retard])


## La matière [param nom] de cet effet, fabriquée une seule fois : vingt ennemis gelés
## d'un coup n'en demandent pas vingt.
func partagee(nom: String, fabriquer: Callable) -> ShaderMaterial:
	if not _partagees.has(nom):
		_partagees[nom] = fabriquer.call()
	return _partagees[nom]


## [param geste] est appelé quand l'effet atteint [param quand] secondes.
func plus_tard(quand: float, geste: Callable) -> void:
	_suites.append([quand, geste])
	_suites.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])


func _ready() -> void:
	avancer(0.0)


func _process(delta: float) -> void:
	avancer(delta)


func avancer(delta: float) -> void:
	age += delta
	for matiere in _matieres:
		matiere.set_shader_parameter("age", age)
	for cristal: Array in _cristaux:
		cristal[0].set_shader_parameter("gx_time", maxf(age - cristal[1], 0.0))
	if not _fumees.is_empty():
		var heros := _heros_regarde()
		for matiere in _fumees:
			matiere.set_shader_parameter("heros", heros)
	while not _suites.is_empty() and age >= _suites[0][0]:
		_suites.pop_front()[1].call()
	if age >= duree:
		queue_free()


# Le buste du héros que suit la caméra de cet écran : le plus près d'elle.
func _heros_regarde() -> Vector3:
	var camera := get_viewport().get_camera_3d()
	var trouve := Vector3(0.0, -10000.0, 0.0)
	for heros: Node3D in get_tree().get_nodes_in_group("joueur"):
		var buste := heros.get_global_transform_interpolated().origin + Vector3.UP
		if camera == null or buste.distance_to(camera.global_position) < trouve.distance_to(camera.global_position):
			trouve = buste
	return trouve
