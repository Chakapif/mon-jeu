extends MeshInstance3D
## =============================================================================
## fil.gd — Le fil de foudre que le joueur tire derrière lui
## =============================================================================
## Il garde le chemin suivi. On y retrouve le point situé à tant de mètres du
## début : c'est ainsi que l'Élémentaire le remonte. couper() l'écourte.

const Formes := preload("res://scripts/boss_final/foudre/formes.gd")
const PAS := 0.5
const DEMI_LARGEUR := 0.13

var points := PackedVector3Array()
var longueurs := PackedFloat32Array()  # mètres depuis le début, un par point

var _dessin := ImmediateMesh.new()


func _init() -> void:
	mesh = _dessin
	top_level = true
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	material_override = Formes.lumineuse(Formes.couleur("case"))


func longueur() -> float:
	return longueurs[-1] if not longueurs.is_empty() else 0.0


## Allonge le fil jusqu'à [param point] (dans le monde).
func suivre(point: Vector3) -> void:
	if not points.is_empty() and points[-1].distance_to(point) < PAS:
		return
	longueurs.append(longueur() + (points[-1].distance_to(point) if not points.is_empty() else 0.0))
	points.append(point)
	_dessiner()


func point_a(metres: float) -> Vector3:
	if points.is_empty():
		return Vector3.ZERO
	var i := longueurs.bsearch(metres)
	if i <= 0:
		return points[0]
	if i >= points.size():
		return points[-1]
	var part := (metres - longueurs[i - 1]) / maxf(longueurs[i] - longueurs[i - 1], 0.001)
	return points[i - 1].lerp(points[i], part)


## Ne garde que les [param metres] premiers mètres.
func couper(metres: float) -> void:
	while not longueurs.is_empty() and longueurs[-1] > metres + 0.001:
		longueurs.remove_at(longueurs.size() - 1)
		points.remove_at(points.size() - 1)
	_dessiner()


func _dessiner() -> void:
	_dessin.clear_surfaces()
	Formes.ruban(_dessin, points, DEMI_LARGEUR)
