extends RefCounted
## =============================================================================
## pilotage_avion.gd — Où va l'avion du soldat. Rien sur ce qu'il tire
## =============================================================================
## « pilotage » dans soldat_du_futur.json choisit qui le mène :
##   cercle   il tourne seul autour du combat ; A et D resserrent ou élargissent
##   libre    le joueur le pilote : A et D tournent, W et S changent la vitesse
## Dans les deux cas, la souris reste au canon (avion.gd). Il garde sa hauteur, et ne
## s'éloigne pas du combat au-delà de « loin_max_m ».

const Calques := preload("res://scripts/calques.gd")
const MONTEE_M := 15.0      # une île ou un sommet sur sa route : il passe plus haut
const MONTEES_MAX := 5

var centre: Vector3
var place: Vector3
var cap := 0.0              # radians autour de Y, 0 vers +Z

var _fiche: Dictionary
var _libre := false
var _rayon := 0.0
var _angle := 0.0
var _hauteur := 0.0
var _vitesse := 0.0


func _init(fiche: Dictionary, ici: Vector3, espace: PhysicsDirectSpaceState3D) -> void:
	_fiche = fiche
	centre = ici
	_libre = fiche["pilotage"] == "libre"
	_rayon = fiche["cercle"]["rayon_m"]
	_hauteur = fiche["cercle"]["hauteur_m"]
	_vitesse = fiche["libre"]["vitesse"] if _libre else fiche["cercle"]["vitesse"]
	_angle = randf() * TAU
	for i in MONTEES_MAX:
		if _route_libre(espace):
			break
		_hauteur += MONTEE_M
	place = _sur_le_cercle()
	cap = _angle + PI / 2.0


func avancer(delta: float) -> void:
	var lateral := Input.get_axis("pivoter_gauche", "pivoter_droite")
	if not _libre:
		var cercle: Dictionary = _fiche["cercle"]
		_rayon = clampf(_rayon + lateral * float(cercle["resserre_par_s"]) * delta, cercle["rayon_min_m"], cercle["rayon_max_m"])
		_angle += _vitesse / _rayon * delta
		place = _sur_le_cercle()
		cap = _angle + PI / 2.0
		return
	var libre: Dictionary = _fiche["libre"]
	_vitesse = clampf(_vitesse + Input.get_axis("reculer", "avancer") * float(libre["accelere"]) * delta, libre["vitesse_min"], libre["vitesse_max"])
	var tourne := -lateral * deg_to_rad(libre["tourne_deg_s"])
	var ecart := place - centre
	ecart.y = 0.0
	# Trop loin du combat, il revient de lui-même.
	if ecart.length() > float(libre["loin_max_m"]):
		tourne = clampf(angle_difference(cap, atan2(-ecart.x, -ecart.z)), -1.0, 1.0) * deg_to_rad(libre["tourne_deg_s"])
	cap += tourne * delta
	place += Vector3(sin(cap), 0.0, cos(cap)) * _vitesse * delta


func _sur_le_cercle() -> Vector3:
	return centre + Vector3(sin(_angle) * _rayon, _hauteur, cos(_angle) * _rayon)


# Rien de solide entre le ciel au-dessus du combat et chaque point du cercle.
func _route_libre(espace: PhysicsDirectSpaceState3D) -> bool:
	var haut := centre + Vector3.UP * _hauteur
	for i in 16:
		var point := haut + Vector3(sin(TAU * i / 16.0), 0.0, cos(TAU * i / 16.0)) * float(_fiche["cercle"]["rayon_max_m"])
		if not espace.intersect_ray(PhysicsRayQueryParameters3D.create(haut, point, Calques.DECOR)).is_empty():
			return false
	return true
