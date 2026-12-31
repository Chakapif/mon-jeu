extends RefCounted
## =============================================================================
## chemin.gd — Le prochain pas d'une longue marche, sans rester derrière un coin de mur
## =============================================================================
## Pour les modules qui marchent avec 16_les_cinq_prisonniers/mains.gd.
##   var chemin := Chemin.new()
##   var pas := chemin.pas(heros, but)      à chaque image : le point où courir maintenant
## La route est celle de la carte des chemins. D'ordinaire il coupe les coins (LARGE_M) ; s'il n'a
## pas avancé de AVANCE_M en PIETINE_S (il glisse contre un mur, va et vient), il suit la route point
## par point (SERRE_M) pendant SERRE_S. Toujours au même endroit : un pas de côté de DETOUR_S, d'un
## côté puis de l'autre, de plus en plus loin, et ce qui l'arrête va au journal. Il lit, il n'écrit rien.

const Navigation := preload("res://scripts/navigation_ennemis.gd")
const LARGE_M := 1.4
const SERRE_M := 0.35
const PIETINE_S := 2.0
const AVANCE_M := 3.0
const SERRE_S := 6.0
const DETOUR_S := 1.2
const PORTE_M := 2.8          # à moins, du milieu d'une porte ouverte, elle l'emporte

var noter := Callable()
var serre := 0          # combien de fois il a dû serrer

var _temps := 0.0
var _derniere_image := -100
var _repere := Vector3.INF
var _repere_a := 0.0
var _serre_jusqu_a := -1.0
var _route := PackedVector3Array()
var _route_vers := Vector3.INF
var _route_a := -10.0
var _ici_serre := Vector3.INF
var _de_suite := 0
var _detour := Vector3.INF
var _detour_jusqu_a := -1.0
var _portes: Node = null
var _portes_a := -10.0


## Suivre la route point par point pendant quelques secondes.
func serrer(secondes := SERRE_S) -> void:
	_serre_jusqu_a = _temps + secondes
	_route_a = -10.0


## [param carte] : celle d'un autre monde ; sans elle, celle de la carte.
func pas(heros: CharacterBody3D, but: Vector3, carte: Node = null) -> Vector3:
	return _a_cote_des_portes(heros, _pas_de_la_route(heros, but, carte))


# Les portes de Morvan restent ouvertes dans la cour après la 12, et la carte des chemins passe au
# travers : il allait au lac et finissait au pont des sabres (047057, 047059). Il passe à côté.
func _a_cote_des_portes(heros: CharacterBody3D, pas_voulu: Vector3) -> Vector3:
	if _temps - _portes_a > 2.0 or _temps < _portes_a:
		_portes_a = _temps
		_portes = heros.get_tree().root.find_child("PortailsDeMorvan", true, false)
	if not is_instance_valid(_portes) or _portes.is_queued_for_deletion():
		return pas_voulu
	for porte: Dictionary in _portes.portails:
		var noeud: Variant = porte["noeud"]
		if not is_instance_valid(noeud) or not (noeud as Node3D).is_inside_tree():
			continue
		@warning_ignore("integer_division")
		var devie := a_cote(noeud, heros.global_position, pas_voulu, (_de_suite / 2) % 2 == 1)
		if devie != Vector3.INF:
			return devie
	return pas_voulu


## Où marcher pour passer à côté de [param porte] en allant vers [param pas_voulu] ; INF : elle ne gêne
## pas. Elle l'emporte dès qu'il est dedans, même sans la traverser : c'est la place qu'elle prend au
## sol qu'il évite (048224, entré chez Garlon en longeant sa porte). [param autre_cote] : il est coincé.
static func a_cote(porte: Node3D, ici: Vector3, pas_voulu: Vector3, autre_cote := false) -> Vector3:
	var a := porte.to_local(ici)
	var b := porte.to_local(pas_voulu)
	if absf(a.y) > 4.0 or absf(a.z) > 8.0:
		return Vector3.INF
	var vers := Vector2(b.x - a.x, b.z - a.z)
	if vers.length() < 0.05:
		return Vector3.INF
	var long := maxf(vers.length(), 2.5)
	var gene := false
	for i in range(1, 13):
		var p := Vector2(a.x, a.z) + vers.normalized() * long * i / 12.0
		gene = gene or absf(p.x) < PORTE_M - 0.4 and absf(p.y) < 1.4
	if not gene:
		return Vector3.INF
	var bord := 1.0 if (a.x if absf(a.x) > 0.3 else b.x) >= 0.0 else -1.0
	if autre_cote:
		bord = -bord  # coincé de ce côté : par l'autre (047472)
	var devant := 1.0 if a.z >= 0.0 else -1.0
	# Déjà sur le côté : de l'autre côté de la porte s'il y va ; sinon, d'abord sur le côté.
	var z := maxf(absf(a.z), 1.8) * devant
	if a.x * bord >= PORTE_M + 0.4:
		z = -1.8 * devant if signf(b.z) != signf(a.z) else 1.8 * devant
	return porte.to_global(Vector3((PORTE_M + 1.2) * bord, 0.0, z))


func _pas_de_la_route(heros: CharacterBody3D, but: Vector3, carte: Node = null) -> Vector3:
	_temps += heros.get_physics_process_delta_time()
	var ici := heros.global_position
	if Engine.get_physics_frames() - _derniere_image > 4:
		_repere = Vector3.INF  # il ne marchait plus (un combat, un repas) : une autre marche commence
	_derniere_image = Engine.get_physics_frames()
	if _repere == Vector3.INF or _temps - _repere_a >= PIETINE_S:
		if _repere != Vector3.INF and _a_plat(ici - _repere) < AVANCE_M and _a_plat(but - ici) > AVANCE_M:
			_il_pietine(heros, but)
		_repere = ici
		_repere_a = _temps
	if _temps < _detour_jusqu_a:
		return _detour
	if _route_vers.distance_to(but) > 1.0 or _temps - _route_a > 1.0:
		_route_vers = but
		_route_a = _temps
		if carte == null:
			carte = Navigation.pour(heros)
		_route = carte.chemin(ici, but) if carte != null and carte.est_prete() else PackedVector3Array()
	var assez := SERRE_M if _temps < _serre_jusqu_a else LARGE_M
	# Le plus avancé des points déjà rejoints : jamais en arrière.
	while not _route.is_empty() and _a_plat(_route[0] - ici) <= assez:
		_route.remove_at(0)
	return _route[0] if not _route.is_empty() else but


func _il_pietine(heros: CharacterBody3D, but: Vector3) -> void:
	var ici := heros.global_position
	_de_suite = _de_suite + 1 if _ici_serre != Vector3.INF and _a_plat(ici - _ici_serre) < 6.0 else 1
	if _de_suite == 1:
		_ici_serre = ici
	serre += 1
	serrer()
	if _de_suite < 2:
		return
	var vers := ((_route[0] if not _route.is_empty() else but) - ici) * Vector3(1, 0, 1)
	var cote := vers.normalized().rotated(Vector3.UP, (1.9 if _de_suite % 2 == 0 else -1.9))
	_detour = ici + cote * 8.0
	_detour_jusqu_a = _temps + DETOUR_S * minf(1.0 + 0.5 * (_de_suite - 2), 3.0)
	if noter.is_valid() and _de_suite <= 6:
		var rayon := PhysicsRayQueryParameters3D.create(ici + Vector3.UP * 0.6, ici + Vector3.UP * 0.6 + vers.normalized() * 2.0)
		rayon.exclude = [heros.get_rid()]
		var choc := heros.get_world_3d().direct_space_state.intersect_ray(rayon)
		noter.call("piétine en %s (%d de suite), vers %s, arrêté par %s : il fait un écart" % [ici.snappedf(0.1), _de_suite,
			(ici + vers).snappedf(0.1), str(choc["collider"].get_path()).right(70) if not choc.is_empty() else "rien de visible"])


static func _a_plat(v: Vector3) -> float:
	return Vector2(v.x, v.z).length()
