extends RefCounted
## =============================================================================
## chemin.gd — Le prochain pas d'une longue marche, sans rester derrière un coin de mur
## =============================================================================
## Pour les modules qui marchent avec 16_les_cinq_prisonniers/mains.gd.
##   var chemin := Chemin.new()
##   var pas := chemin.pas(heros, but)      à chaque image : le point où courir maintenant
## La route est celle de la carte des chemins. D'ordinaire il coupe les coins (LARGE_M) ; s'il n'a
## pas avancé de AVANCE_M en PIETINE_S (il glisse contre un mur, va et vient), il suit la route point
## par point (SERRE_M) pendant SERRE_S. Il lit, il n'écrit rien.

const Navigation := preload("res://scripts/navigation_ennemis.gd")
const LARGE_M := 1.4
const SERRE_M := 0.35
const PIETINE_S := 2.0
const AVANCE_M := 3.0
const SERRE_S := 6.0

var serre := 0          # combien de fois il a dû serrer

var _temps := 0.0
var _repere := Vector3.INF
var _repere_a := 0.0
var _serre_jusqu_a := -1.0
var _route := PackedVector3Array()
var _route_vers := Vector3.INF
var _route_a := -10.0


func pas(heros: CharacterBody3D, but: Vector3) -> Vector3:
	_temps += heros.get_physics_process_delta_time()
	var ici := heros.global_position
	if _repere == Vector3.INF or _temps - _repere_a >= PIETINE_S:
		if _repere != Vector3.INF and _a_plat(ici - _repere) < AVANCE_M and _a_plat(but - ici) > AVANCE_M and _temps > _serre_jusqu_a:
			_serre_jusqu_a = _temps + SERRE_S
			_route_a = -10.0
			serre += 1
		_repere = ici
		_repere_a = _temps
	if _route_vers.distance_to(but) > 1.0 or _temps - _route_a > 1.0:
		_route_vers = but
		_route_a = _temps
		var carte: Node = Navigation.pour(heros)
		_route = carte.chemin(ici, but) if carte != null and carte.est_prete() else PackedVector3Array()
	var assez := SERRE_M if _temps < _serre_jusqu_a else LARGE_M
	# Le plus avancé des points déjà rejoints : jamais en arrière.
	while not _route.is_empty() and _a_plat(_route[0] - ici) <= assez:
		_route.remove_at(0)
	return _route[0] if not _route.is_empty() else but


static func _a_plat(v: Vector3) -> float:
	return Vector2(v.x, v.z).length()
