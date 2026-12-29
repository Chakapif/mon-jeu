extends Node
## =============================================================================
## geant_transparent.gd — Un géant ne cache jamais le héros
## =============================================================================
## Enfant d'un très gros ennemi (infernal, éléphant). Tant que son corps passe entre
## la caméra du jeu et le héros, on voit au travers ; dès qu'il ne le cache plus, il
## redevient plein. C'est la transparence de Godot (GeometryInstance3D), rien n'est
## changé dans ses matières. fondu_arbres.gd fait la même chose pour les arbres ;
## eux s'effacent aussi sur les côtés, ce qui cacherait un ennemi.
##
## Force et vitesse : « geant_transparence » (0 = jamais) et « geant_fondu_s »,
## reglages.json. Affichage seulement : ni les coups ni les zones ne changent.

## Rayon de ce qui cache la vue, autour de l'axe de son corps (m).
@export var rayon := 1.2

const POINTS := [0.3, 1.0, 1.7]  # m au-dessus des pieds du héros : jambes, buste, tête
const DEVANT := 0.6              # m du héros : plus près, il est à côté, pas devant
const ENTRE_DEUX_TRACES := 5.0   # s

var cache := false  ## il est devant le héros en ce moment

var _part := 0.0    # 0 : plein ; 1 : aussi transparent que le réglage le veut
var _morceaux: Array[GeometryInstance3D] = []
var _silence := 0.0

@onready var _geant: Node3D = get_parent()


func _process(delta: float) -> void:
	_silence = maxf(_silence - delta, 0.0)
	var avant := cache
	cache = _cache_le_heros()
	if cache and not avant and _silence <= 0.0:
		_silence = ENTRE_DEUX_TRACES
		var debug := get_node("/root/Debug")
		debug.noter("camera", "%s cache le héros : on voit au travers" % debug.id_de(_geant))
	var voulu := 1.0 if cache else 0.0
	if _part == voulu:
		return
	_part = move_toward(_part, voulu, delta / maxf(Catalogue.reglage("geant_fondu_s"), 0.001))
	if _morceaux.is_empty():
		_morceaux.assign(_geant.modele_racine.find_children("*", "GeometryInstance3D", true, false))
	for morceau in _morceaux:
		if is_instance_valid(morceau):
			morceau.transparency = _part * Catalogue.reglage("geant_transparence")


# Il en faut deux points sur trois pour commencer, un seul pour continuer : au bord, il
# clignoterait.
func _cache_le_heros() -> bool:
	if Catalogue.reglage("geant_transparence") <= 0.0 or not _geant.est_vivant():
		return false
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return false
	for heros: Node3D in get_tree().get_nodes_in_group("joueur"):
		if heros.is_ancestor_of(camera):  # une autre caméra (longue-vue, scène) montre tout
			var oeil := camera.global_position
			if _trop_loin(oeil, heros.global_position):
				return false
			var caches := POINTS.filter(func(hauteur: float) -> bool:
				return _devant(oeil, heros.global_position + Vector3.UP * hauteur)).size()
			return caches >= (1 if cache else 2)
	return false


# Le plus souvent, il n'est même pas entre les deux : inutile de regarder son corps. Aucun
# point de son corps n'est plus loin de lui que sa longueur.
func _trop_loin(oeil: Vector3, heros: Vector3) -> bool:
	var axe := _axe()
	var ici := axe[0]
	var proche := Geometry3D.get_closest_point_to_segment(ici, oeil, heros + Vector3.UP * POINTS[1])
	return ici.distance_to(proche) > axe[0].distance_to(axe[1]) + rayon + POINTS[1]


func _devant(oeil: Vector3, point: Vector3) -> bool:
	var axe := _axe()
	var proches := Geometry3D.get_closest_points_between_segments(oeil, point, axe[0], axe[1])
	return proches[0].distance_to(proches[1]) < rayon and proches[0].distance_to(point) > DEVANT


# Un corps long donne le sien (elephant.gd) ; les autres sont debout.
func _axe() -> PackedVector3Array:
	if _geant.has_method("axe_visee"):
		return _geant.axe_visee()
	var pieds := _geant.global_position
	return PackedVector3Array([pieds + Vector3.UP * rayon,
		pieds + Vector3.UP * maxf(_geant.donnees["taille_m"] - rayon, rayon)])
