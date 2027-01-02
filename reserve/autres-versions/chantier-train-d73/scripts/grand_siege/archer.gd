extends "res://scripts/grand_siege/defenseur.gd"
## =============================================================================
## archer.gd — Un des nôtres, à l'arc : il tire du mur, puis du second rempart, puis du parvis
## =============================================================================
## Il aide, il ne gagne pas : une flèche prend une part de vie. Il vise d'abord ce qu'il voit dans la
## place ou sur une échelle ; sinon, l'armée, au-delà du mur. Le mur tombé, il ne court pas à la
## salle : il reprend place derrière le second rempart, tant que la herse tient.

const Pose := preload("res://scripts/grand_siege/pose_d_archer.gd")
const ARC := preload("res://assets/armes_heros/arc.glb")
const TAILLE_ARC := 0.72
const PROFIL := deg_to_rad(68.0)  # il se met de côté pour tirer
const YEUX := 1.5

## Sa place derrière le second rempart.
var au_second_mur := Vector3.ZERO

var _pose: Pose
var _arc: Node3D
var _fleche: Node3D
var _recharge := 0.0
var _vise := 0.0         # s depuis qu'il tend la corde ; 0 : il ne vise pas
var _cible = null        # un ennemi, un soldat du flot, ou un point (Vector3)


func _ready() -> void:
	super()
	_recharge = nuit.hasard.randf() * float(_regles["arc"]["recharge_s"])


# Pas de torche : ses deux mains sont prises.
func _prendre_en_main() -> void:
	var os: Skeleton3D = _corps.find_children("*", "Skeleton3D", true, false)[0]
	_pose = Pose.new()
	os.add_child(_pose)
	_arc = ARC.instantiate()
	_arc.top_level = true
	add_child(_arc)
	_fleche = Forteresse.vue("fleche")
	_fleche.top_level = true
	_fleche.visible = false
	add_child(_fleche)
	for vue: MeshInstance3D in _arc.find_children("*", "MeshInstance3D", true, false) + _fleche.find_children("*", "MeshInstance3D", true, false):
		vue.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _tenir(delta: float) -> void:
	_jouer("attente")
	_recharge -= delta
	var arc: Dictionary = _regles["arc"]
	if _vise > 0.0:
		var la: Variant = _point_vise()
		if la == null:
			_vise = 0.0
			return
		_vise += delta
		_se_tourner_vers(la, delta)
		if _vise >= float(arc["bander_s"]):
			_decocher(la)
		return
	if _recharge <= 0.0:
		_cible = _choisir()
		_recharge = 0.6  # rien à viser : il regarde encore bientôt
		if _cible != null:
			_vise = 0.001
	elif _alerte > 0.0:
		_tourner(_regarde - global_position, delta)


func _se_tourner_vers(la: Vector3, delta: float) -> void:
	var vers := la - global_position - Vector3.UP * YEUX
	_pose.vers = vers.normalized()
	vers.y = 0.0
	rotation.y = rotate_toward(rotation.y, atan2(vers.x, vers.z) - PROFIL, delta * 6.0)


func _point_vise() -> Variant:
	if _cible is Vector3:
		return _cible
	if not is_instance_valid(_cible):
		return null
	if _cible is Node3D:
		return _cible.global_position + Vector3.UP * 1.1 if _cible.est_vivant() else null
	return _cible.ou + Vector3.UP * 1.1 if _cible.mort < 0.0 else null


# Le plus proche qu'il voit ; un vrai d'abord, le héros l'a sur les bras. Personne : l'armée.
func _choisir() -> Variant:
	var portee := float(_regles["arc"]["portee_m"])
	var vus: Array = nuit.vivants().filter(func(e: Node3D) -> bool: return e.global_position.distance_to(global_position) < portee)
	vus.sort_custom(func(a: Node3D, b: Node3D) -> bool:
		return a.global_position.distance_squared_to(global_position) < b.global_position.distance_squared_to(global_position))
	for e: Node3D in vus.slice(0, 3):
		if _voit(e.global_position + Vector3.UP * 1.1):
			return e
	var simple: Variant = nuit.flot.le_plus_pres(global_position, portee)
	if simple != null and _voit(simple.ou + Vector3.UP * 1.1):
		return simple
	if nuit.attente() or global_position.z > 20.0 or nuit.armee.front > portee:
		return null
	var x: float = global_position.x + nuit.hasard.randf_range(-12.0, 12.0)
	var z: float = -nuit.armee.front - nuit.hasard.randf_range(0.0, 8.0)
	return Vector3(x, nuit.hauteur(x, z) + 0.6, z)


func _voit(la: Vector3) -> bool:
	var rayon := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 1.75, la, Calques.DECOR)
	if nuit.heros() != null:
		rayon.exclude = [nuit.heros().get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(rayon).is_empty()


func _decocher(la: Vector3) -> void:
	var visee: Variant = _cible
	var part := float(_regles["arc"]["part"])
	nuit.noter("un archer en (%.1f, %.1f, %.1f) tire sur %s, à %.0f m" % [global_position.x, global_position.y, global_position.z, _qui(visee), global_position.distance_to(la)])
	# Un nœud se garde de loin : il peut disparaître pendant que la flèche vole.
	var garde: Variant = weakref(visee) if visee is Node else visee
	var arc_en_main: Vector3 = _pose.main_gauche.origin
	if arc_en_main.distance_to(global_position) > 3.0:  # hors de l'image, sa pose date d'une autre place
		arc_en_main = global_position + Vector3.UP * YEUX
	nuit.fleches.tirer(arc_en_main, la, func() -> void: _toucher(garde.get_ref() if garde is WeakRef else garde, part))
	_vise = 0.0
	_recharge = float(_regles["arc"]["recharge_s"]) * nuit.hasard.randf_range(0.8, 1.25)


func _toucher(visee: Variant, part: float) -> void:
	if visee is Vector3:
		nuit.noter("une flèche tombe dans l'armée, en (%.0f, %.0f)" % [visee.x, visee.z])
		return
	if not is_instance_valid(visee) or (visee is Node3D and not visee.est_vivant()) or (not visee is Node3D and visee.mort >= 0.0):
		nuit.noter("une flèche manque : %s est déjà à terre" % _qui(visee))
		return
	if visee is Node3D:
		# Un chef ou une brute n'est pas à eux : la flèche y compte dix fois moins.
		var compte := part if nuit.est_un_soldat(visee) else part * 0.1
		nuit.blesser(visee, maxi(roundi(visee.pv_max * compte), 1), "un archer", "une flèche")
		nuit.compter_un_coup("nos archers", not visee.est_vivant())
		marquer_le_coup(visee, null, global_position)
	else:
		nuit.flot.blesser(visee, part, "un archer", "une flèche")
		nuit.compter_un_coup("nos archers", visee.mort >= 0.0)
		marquer_le_coup(null, visee, global_position)


func _ce_qu_il_faisait() -> String:
	var heros: Node3D = nuit.heros()
	var loin := "le héros à %.0f m" % heros.global_position.distance_to(global_position) if heros != null else "sans héros"
	var la: Variant = _point_vise() if _vise > 0.0 else null
	if la != null:
		return "archer, il visait %s à %.0f m, %s" % [_qui(_cible), global_position.distance_to(la), loin]
	return "archer, il ne visait rien, " + loin


func _qui(visee: Variant) -> String:
	if visee is Vector3:
		return "l'armée"
	if not is_instance_valid(visee):
		return "un ennemi disparu"
	if visee is Node3D:
		return get_node("/root/Debug").id_de(visee)
	return "le soldat %d de la foule" % visee.numero


func _process(delta: float) -> void:
	var tend := _vise > 0.0 and etat != Etat.A_TERRE and etat != Etat.COURT
	_pose.tension = move_toward(_pose.tension, 1.0 if tend else 0.0, delta * 3.5)
	var main: Vector3 = _pose.main_gauche.origin
	var vers: Vector3 = _pose.vers if _pose.tension > 0.5 else global_basis.z
	# L'arc est debout dans sa main ; il pend le long du corps quand il ne tire pas.
	var haut := Vector3.UP.slerp((-global_basis.z + Vector3.UP * 0.4).normalized(), 0.45 * (1.0 - _pose.tension))
	var devant: Vector3 = (vers - haut * vers.dot(haut)).normalized()
	_arc.visible = etat != Etat.A_TERRE
	_arc.global_transform = Transform3D(Basis(-devant, haut.cross(-devant), haut).orthonormalized().scaled(Vector3.ONE * TAILLE_ARC), main + devant * 0.10)
	_fleche.visible = _pose.tension > 0.8 and _vise > 0.0
	if _fleche.visible:
		_fleche.global_transform = Transform3D(Basis(Quaternion(Vector3.UP, (main - _pose.main_droite).normalized())), _pose.main_droite)


func se_replier() -> void:
	if etat == Etat.A_TERRE:
		return
	if au_second_mur != Vector3.ZERO and not nuit.suite.herse_perdue():
		if global_position.z < 40.0:
			_vise = 0.0
			_courir_a(au_second_mur, Etat.DEBOUT)
		return
	if etat != Etat.A_LA_SALLE:
		_vise = 0.0
		_courir_a(a_la_salle, Etat.A_LA_SALLE)
