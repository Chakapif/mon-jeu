extends RefCounted
## =============================================================================
## course_joueur.gd — Où sera le joueur, s'il continue comme ça
## =============================================================================
## Pour viser devant lui plutôt que là où il était. S'il tourne en rond autour de
## celui qui vise, sa route est un arc, pas une ligne droite :
##   var course := CourseJoueur.new(0.2)
##   course.suivre(joueur.global_position, delta)   # à chaque image
##   var ou := joueur.global_position + course.avance(1.5, 25.0)  # dans 1,5 s

const LISSAGE_VIRAGE_S := 0.4
const VIRAGE_MAX := 2.0   # rad/s
const ANGLE_MAX := 2.4    # rad : au-delà, il ne fera pas demi-tour en rond
const PAS_S := 0.1
const ALLURE_MAX := 40.0  # m/s : au-delà, il a été déplacé d'un coup, il n'a pas couru

var allure := Vector3.ZERO  ## m/s, lissée : un petit pas de côté ne la trompe pas

var _lissage_s: float
var _ici := Vector3.INF
var _virage := 0.0  # rad/s


func _init(lissage_s := 0.2) -> void:
	_lissage_s = lissage_s


func suivre(ici: Vector3, delta: float) -> void:
	var pas := (ici - _ici) / delta if _ici.is_finite() and delta > 0.0 else Vector3.ZERO
	_ici = ici
	if pas.length() > ALLURE_MAX:
		pas = Vector3.ZERO
	var avant := Vector2(allure.x, allure.z)
	allure = allure.lerp(pas, minf(delta / _lissage_s, 1.0))
	var apres := Vector2(allure.x, allure.z)
	var virage := avant.angle_to(apres) / delta if delta > 0.0 and avant.length() > 1.0 and apres.length() > 1.0 else 0.0
	_virage = lerpf(_virage, clampf(virage, -VIRAGE_MAX, VIRAGE_MAX), minf(delta / LISSAGE_VIRAGE_S, 1.0))


## Le chemin qu'il aura fait dans [param secondes], [param avance_max] mètres au
## plus. [param a_plat] : au sol, une bosse ou un saut ne compte pas.
func avance(secondes: float, avance_max: float, a_plat := true) -> Vector3:
	var course := Vector2(allure.x, allure.z)
	var chemin := Vector2.ZERO
	var reste := secondes
	var angle := 0.0
	while reste > 0.0:
		var pas := minf(reste, PAS_S)
		chemin += course.rotated(clampf(angle + _virage * pas / 2.0, -ANGLE_MAX, ANGLE_MAX)) * pas
		angle += _virage * pas
		reste -= pas
	return Vector3(chemin.x, 0.0 if a_plat else allure.y * secondes, chemin.y).limit_length(avance_max)
