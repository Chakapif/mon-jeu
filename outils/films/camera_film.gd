extends Camera3D
## =============================================================================
## camera_film.gd — La caméra d'observateur des films
## =============================================================================
## Une caméra posée dans le décor, pour ce qui se voit mieux de côté ou de loin. L'écran
## dit alors « vue d'observateur » : on ne la voit pas en jouant. film.gd la crée.
##   camera.suivre(ennemi)                    marche devant lui et contourne les troncs
##   camera.suivre(ou_est_le_groupe, 9.0)     une fonction qui rend un point, et la distance
##   camera.fixe(de, a, 7.0, ce_qu_elle_regarde)   glisse de « de » à « a » en 7 secondes
##   camera.rendre()                          la vue du joueur revient

const HAUTEUR := 2.4
const DECOR_ET_ARBRES := 1 | 4
const ECARTS := [0.0, 0.3, -0.3, 0.6, -0.6, 0.9, -0.9, 1.2, -1.2, 1.6, -1.6, 2.0, -2.0, 2.5, -2.5]

var _joueur: CharacterBody3D
var _textes: Node
var _plan := {}
var _regard := Vector3.INF


func preparer(joueur: CharacterBody3D, textes: Node) -> void:
	_joueur = joueur
	_textes = textes
	fov = 60.0
	far = joueur.camera_rig._camera.far
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF


## Vrai quand elle filme à la place de la vue du joueur.
func filme() -> bool:
	return not _plan.is_empty()


## [param quoi] : un nœud, ou une fonction qui rend un point.
func suivre(quoi: Variant, loin := 6.5) -> void:
	_commencer({"quoi": quoi, "loin": loin, "angle": 0.5, "sens": Vector3.ZERO, "avant": _ou(quoi), "cache_s": 0.0})


## [param quoi] : un point, un nœud, ou une fonction qui rend un point.
func fixe(de: Vector3, a: Vector3, duree: float, quoi: Variant) -> void:
	_commencer({"quoi": quoi, "de": de, "a": a, "duree": duree, "t": 0.0})


func rendre() -> void:
	_plan = {}
	_textes.observateur(false)
	_joueur.camera_rig.rotation.y = _joueur.cap + PI
	_joueur.camera_rig._camera.current = true


func sol(lieu: Vector3) -> Vector3:
	var rayon := PhysicsRayQueryParameters3D.create(Vector3(lieu.x, lieu.y + 60.0, lieu.z), Vector3(lieu.x, lieu.y - 60.0, lieu.z), 1, [_joueur.get_rid()])
	var touche := get_world_3d().direct_space_state.intersect_ray(rayon)
	return lieu if touche.is_empty() else touche.position


func _commencer(plan: Dictionary) -> void:
	_plan = plan
	_regard = Vector3.INF
	current = true
	_textes.observateur(true)
	_filmer(0.0)
	print("PLAN %d de %s vers %s : %s" % [Engine.get_process_frames(), global_position.round(), _regard.round(),
		"dégagé" if _vue_libre(global_position, _regard) else "quelque chose cache la vue"])


func _process(delta: float) -> void:
	if filme():
		_filmer(delta)


# Un nœud disparu (un ennemi mort) : elle continue de regarder où il était.
func _ou(quoi: Variant) -> Vector3:
	if quoi is Callable:
		return quoi.call()
	if quoi is Vector3:
		return quoi
	return quoi.global_position if is_instance_valid(quoi) else _plan.get("avant", _regard)


func _filmer(delta: float) -> void:
	var la := _ou(_plan["quoi"])
	var place: Vector3
	if _plan.has("de"):
		_plan["t"] = minf(_plan["t"] + delta, _plan["duree"])
		place = _plan["de"].lerp(_plan["a"], smoothstep(0.0, 1.0, _plan["t"] / _plan["duree"]))
	else:
		_suivre_sa_marche(la, delta)
		place = _place_de_suivi(la, _plan["angle"])
		la += Vector3.UP * 1.2
	if _regard == Vector3.INF:
		_regard = la
		global_position = place
	_regard = _regard.lerp(la, minf(delta * 3.0, 1.0))
	global_position = place if _plan.has("de") else global_position.lerp(place, minf(delta * 3.0, 1.0))
	if global_position.distance_to(_regard) > 0.1:
		look_at(_regard)


# Elle se tient devant lui, dans le sens où il marche. Caché un quart de seconde par un
# tronc, il se filme d'un autre angle.
func _suivre_sa_marche(la: Vector3, delta: float) -> void:
	var pas: Vector3 = la - _plan["avant"]
	_plan["avant"] = la
	pas.y = 0.0
	if _plan["sens"] == Vector3.ZERO:
		var vers := _joueur.global_position - la
		vers.y = 0.0
		_plan["sens"] = vers.normalized() if vers.length() > 0.5 else Vector3.BACK
		_chercher_un_angle(la)
	elif delta > 0.0 and pas.length() > 0.01 and pas.length() < 1.0:
		var sens: Vector3 = _plan["sens"].lerp(pas.normalized(), minf(delta * 1.5, 1.0))
		if sens.length() > 0.1:
			_plan["sens"] = sens.normalized()
	_plan["cache_s"] = 0.0 if _vue_libre(global_position, la) else _plan["cache_s"] + delta
	if _plan["cache_s"] > 0.25:
		_plan["cache_s"] = 0.0
		_chercher_un_angle(la)


func _place_de_suivi(la: Vector3, angle: float) -> Vector3:
	var place: Vector3 = la + _plan["sens"].rotated(Vector3.UP, angle) * _plan["loin"]
	place.y = maxf(la.y, sol(place).y) + HAUTEUR
	return place


func _chercher_un_angle(la: Vector3) -> void:
	var angle: float = _plan["angle"]
	for ecart: float in ECARTS:
		if absf(angle + ecart) < 2.6 and _vue_libre(_place_de_suivi(la, angle + ecart), la):
			_plan["angle"] = angle + ecart
			return


func _vue_libre(place: Vector3, la: Vector3) -> bool:
	var boule := SphereShape3D.new()
	boule.radius = 0.5
	var demande := PhysicsShapeQueryParameters3D.new()
	demande.shape = boule
	demande.collision_mask = DECOR_ET_ARBRES
	demande.exclude = [_joueur.get_rid()]
	demande.transform.origin = place
	var espace := get_world_3d().direct_space_state
	if not espace.intersect_shape(demande, 1).is_empty():
		return false
	demande.motion = (la + Vector3.UP * 1.4 - place) * 0.85
	return espace.cast_motion(demande)[0] >= 0.99
