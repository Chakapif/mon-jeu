extends Node3D
## =============================================================================
## pont_pierre.gd — Un vieux pont de pierre : ses matières, ses feux, ses éclats
## =============================================================================
## La forme vient d'outils/pont_pierre.py (collisions comprises). Ici, les textures du
## terrain du jeu sur ses pierres, deux braseros sur ses bornes, et ce qui saute quand une
## lame s'y plante. Le pont va le long de son axe X ; son origine est au sol de ses bouts.
##     pont.allumer(true)          les feux et leurs fumées, qu'on voit de loin
##     pont.voler_en_eclats(point) un morceau de pavé arraché
##     pont.casser(point, 0.7)     la dalle qui est là se fend, tremble, puis tombe à l'eau
##     pont.chemin(de, a)          par où passer sans tomber
## Seules les dalles au-dessus de la grande arche tombent, et jamais celle qui couperait le
## pont : il reste toujours un passage d'un bout à l'autre.

const Matieres := preload("res://scripts/lieux/matieres_pierre.gd")
const PONT := preload("res://assets/lieux/pont_pierre/pont_pierre.glb")
const BRASERO := preload("res://assets/lieux/pont_pierre/brasero.glb")
const FEU := preload("res://assets/effets/particules/fire_01.png")
const FUMEE := preload("res://assets/effets/particules/smoke_07.png")
const POUSSIERE := preload("res://assets/effets/particules/smoke_05.png")
const PARTICULE_DOUCE := preload("res://scripts/particule_douce.gdshader")
const BORNES := [Vector3(-13.7, 1.95, 3.55), Vector3(13.7, 1.95, -3.55)]
const ALLUME_S := 2.5
const LUEUR := Color("ff8a3c")
# Comme DALLES_X et DALLES_Z d'outils/pont_pierre.py.
const COLONNES := 6
const RANGS := 3
const COIN := Vector2(-4.8, -2.85)
const DALLE := Vector2(1.6, 1.9)
const AVANT := 2          # colonnes de pont plein comptées de chaque côté, pour les chemins
const MARGE_M := 0.35     # on ne marche pas plus près du bord d'un trou
const LOIN_M := 75.0      # au-delà, le pont en quelques grandes faces
const VOISINES := [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]

## Les dalles tombées, ou qui vont tomber.
var trous: Array[Vector2i] = []

var _pont: Node3D
var _chemins := AStarGrid2D.new()
var _feux: Array[Node3D] = []
var _allume := false
var _temps := 0.0
var _force := 0.0
var _attise := 0.0


func _ready() -> void:
	_pont = PONT.instantiate()
	add_child(_pont)
	Matieres.habiller(self)
	for maille: MeshInstance3D in _pont.find_children("*", "MeshInstance3D", true, false):
		if maille.name.begins_with("Loin"):
			maille.visibility_range_begin = LOIN_M
			maille.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		else:
			maille.visibility_range_end = LOIN_M
		if maille.name.begins_with("Flancs"):
			maille.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_chemins.region = Rect2i(-AVANT, 0, COLONNES + 2 * AVANT, RANGS)
	_chemins.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_chemins.update()
	poser_les_trous([])
	for place: Vector3 in BORNES:
		_feux.append(_brasero(place))


func allumer(oui: bool) -> void:
	_allume = oui
	for feu in _feux:
		for particules: CPUParticles3D in feu.find_children("*", "CPUParticles3D", true, false):
			particules.emitting = oui


## [param part] : de 0 à 1, des flammes plus hautes et plus rouges, une fumée plus large.
func attiser(part: float) -> void:
	_attise = part
	for feu in _feux:
		var flammes: CPUParticles3D = feu.get_node("Flammes")
		flammes.scale_amount_min = 1.0 + 0.5 * part
		flammes.scale_amount_max = 1.0 + 0.9 * part
		flammes.initial_velocity_max = 1.7 + 1.6 * part
		flammes.color = Color.WHITE.lerp(Color(1.0, 0.5, 0.35), part)
		feu.get_node("Fumee").scale_amount_max = 1.0 + 0.8 * part
		feu.get_node("Lampe").light_color = LUEUR.lerp(Color("ff4a1c"), part)


func _process(delta: float) -> void:
	_temps += delta
	_force = move_toward(_force, 1.0 if _allume else 0.0, delta / ALLUME_S)
	for i in _feux.size():
		var lampe: OmniLight3D = _feux[i].get_node("Lampe")
		lampe.visible = _force > 0.01
		lampe.light_energy = _force * (1.0 + 0.8 * _attise) * (2.6 + 0.5 * sin(_temps * 9.0 + i * 2.0) + 0.35 * sin(_temps * 23.0 + i))
		var braises: StandardMaterial3D = _feux[i].get_meta("braises")
		braises.emission_energy_multiplier = _force * (1.5 + 0.3 * sin(_temps * 5.0 + i))


## Des éclats de pavé et un nuage de poussière, dans [param vers].
func voler_en_eclats(point: Vector3, vers := Vector3.UP) -> void:
	var racine := Node3D.new()
	add_child(racine)
	racine.global_position = point
	var caillou := BoxMesh.new()
	caillou.size = Vector3(0.16, 0.09, 0.12)
	caillou.material = Matieres.pierre("pierre")
	var eclats := _particules(racine, caillou, 26, 1.1)
	eclats.direction = (vers + Vector3.UP * 1.4).normalized()
	eclats.spread = 38.0
	eclats.initial_velocity_min = 3.0
	eclats.initial_velocity_max = 7.5
	eclats.gravity = Vector3.DOWN * 14.0
	eclats.angular_velocity_min = -500.0
	eclats.angular_velocity_max = 500.0
	eclats.particle_flag_rotate_y = true
	eclats.scale_amount_min = 0.25
	eclats.scale_amount_max = 1.3
	eclats.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	var nuage := _particules(racine, _bouffee(1.5, POUSSIERE), 12, 1.3)
	nuage.color = Color(0.42, 0.39, 0.35, 0.55)
	nuage.spread = 70.0
	nuage.initial_velocity_min = 0.6
	nuage.initial_velocity_max = 2.2
	nuage.gravity = Vector3.UP * 0.25
	nuage.damping_min = 1.5
	nuage.damping_max = 2.5
	nuage.scale_amount_curve = _courbe([0.35, 1.0, 1.35])
	nuage.color_ramp = _fondu(Color.WHITE)
	for particules: CPUParticles3D in [eclats, nuage]:
		particules.one_shot = true
		particules.explosiveness = 0.95
		particules.emitting = true
	get_tree().create_timer(2.6, false).timeout.connect(racine.queue_free)


# --- Les dalles ------------------------------------------------------------------------

## La dalle sous ce point se fend, tremble [param dans_s] secondes, et tombe. Faux si elle
## tient : hors de l'arche, déjà tombée, dernière qui laisse passer, ou sous [param sauf].
func casser(point: Vector3, dans_s: float, sauf := Vector3.INF) -> bool:
	var case := _case(point)
	if not _sur_l_arche(point) or case in trous or sauf.is_finite() and _case(sauf) == case or not _laisse_passer(case):
		return false
	trous.append(case)
	_chemins.set_point_solid(case, true)
	_montrer()
	_trembler(case, dans_s)
	return true


## Ces dalles-là manquent, les autres sont en place, tout de suite.
func poser_les_trous(voulus: Array) -> void:
	trous.assign(voulus)
	for x in COLONNES:
		for z in RANGS:
			var case := Vector2i(x, z)
			_chemins.set_point_solid(case, case in trous)
			_solide(case, not case in trous)
	_montrer()


func est_un_trou(point: Vector3, marge := 0.0) -> bool:
	var ici := _a_plat(point)
	return trous.any(func(case: Vector2i) -> bool:
		return Rect2(COIN + Vector2(case) * DALLE, DALLE).grow(marge).has_point(ici))


## Vrai si on va tout droit de l'un à l'autre sans trou.
func libre(de: Vector3, a: Vector3) -> bool:
	if trous.is_empty():
		return true
	var pas := maxi(ceili(de.distance_to(a) / 0.3), 1)
	return range(1, pas + 1).all(func(i: int) -> bool: return not est_un_trou(de.lerp(a, float(i) / pas), MARGE_M))


## Où marcher maintenant pour aller de [param de] à [param a]. [param de] s'il n'y a pas de chemin.
func chemin(de: Vector3, a: Vector3) -> Vector3:
	if libre(de, a):
		return a
	var cases := _chemins.get_id_path(_case(de), _case(a))
	# La plus lointaine qu'on atteint tout droit ; à défaut, la suivante.
	for i in range(cases.size() - 1, 0, -1):
		var milieu := _milieu(cases[i], de)
		if i == 1 or libre(de, milieu):
			return milieu
	return de


## Le dernier endroit solide sur le trajet de [param de] à [param a].
func jusqu_au_bord(de: Vector3, a: Vector3) -> Vector3:
	for i in range(10, 0, -1):
		var ici := de.lerp(a, i / 10.0)
		if not est_un_trou(ici, MARGE_M):
			return ici
	return de


## Le milieu de la dalle solide la plus proche de ce point, ou ce point s'il l'est.
func solide_pres_de(point: Vector3) -> Vector3:
	if not est_un_trou(point, MARGE_M):
		return point
	var meilleur := point
	var court := INF
	for x in range(-1, COLONNES + 1):
		for z in RANGS:
			var ici := _milieu(Vector2i(x, z), point)
			if not Vector2i(x, z) in trous and ici.distance_to(point) < court:
				court = ici.distance_to(point)
				meilleur = ici
	return meilleur


func _a_plat(point: Vector3) -> Vector2:
	var ici := to_local(point)
	return Vector2(ici.x, ici.z)


func _sur_l_arche(point: Vector3) -> bool:
	return Rect2(COIN, DALLE * Vector2(COLONNES, RANGS)).has_point(_a_plat(point))


func _case(point: Vector3) -> Vector2i:
	var case := Vector2i(((_a_plat(point) - COIN) / DALLE).floor())
	return case.clamp(Vector2i(-AVANT, 0), Vector2i(COLONNES + AVANT - 1, RANGS - 1))


func _milieu(case: Vector2i, a_la_hauteur_de: Vector3) -> Vector3:
	var ici := COIN + (Vector2(case) + Vector2.ONE * 0.5) * DALLE
	return to_global(Vector3(ici.x, to_local(a_la_hauteur_de).y, ici.y))


func _laisse_passer(case: Vector2i) -> bool:
	_chemins.set_point_solid(case, true)
	var passe := not _chemins.get_id_path(Vector2i(-AVANT, 1), Vector2i(COLONNES + AVANT - 1, 1)).is_empty()
	_chemins.set_point_solid(case, false)
	return passe


func _morceau(case: Vector2i, quoi: String) -> MeshInstance3D:
	return _pont.get_node("Dalle_%d_%d_%s" % [case.x, case.y, quoi])


func _solide(case: Vector2i, oui: bool) -> void:
	for forme: CollisionShape3D in _pont.get_node("Dalle_%d_%d" % [case.x, case.y]).find_children("*", "CollisionShape3D", true, false):
		forme.set_deferred("disabled", not oui)


# Entier, le milieu du pont est d'un seul tenant : bien moins à dessiner.
func _montrer() -> void:
	for matiere: String in ["pave", "terre", "mur"]:
		_pont.get_node("Milieu_" + matiere).visible = trous.is_empty()
		for x in COLONNES:
			for z in RANGS:
				_morceau(Vector2i(x, z), matiere).visible = not trous.is_empty() and not Vector2i(x, z) in trous
	_pont.get_node("FlancsAutour").visible = not trous.is_empty()
	for x in COLONNES:
		for z in RANGS:
			var case := Vector2i(x, z)
			_pont.get_node("Flancs_%d_%d" % [x, z]).visible = not case in trous \
				and VOISINES.any(func(vers: Vector2i) -> bool: return case + vers in trous)


# Elle tremble et fume avant de partir : le temps d'en descendre.
func _trembler(case: Vector2i, dans_s: float) -> void:
	var bloc := RigidBody3D.new()
	bloc.freeze = true
	bloc.collision_layer = 0
	var milieu := COIN + (Vector2(case) + Vector2.ONE * 0.5) * DALLE
	bloc.position = Vector3(milieu.x, 1.8, milieu.y)
	for quoi: String in ["pave", "terre", "mur"]:
		_ajouter_au_bloc(bloc, _morceau(case, quoi))
	_ajouter_au_bloc(bloc, _pont.get_node("Flancs_%d_%d" % [case.x, case.y]))
	var forme := CollisionShape3D.new()
	forme.shape = BoxShape3D.new()
	forme.shape.size = Vector3(1.0, 0.5, 1.2)
	bloc.add_child(forme)
	add_child(bloc)
	var ici := bloc.position
	var secousse := bloc.create_tween()
	var fois := maxi(roundi(dans_s / 0.06), 1)
	for i in fois:
		var part := float(i + 1) / fois
		secousse.tween_property(bloc, "position", ici + Vector3(randfn(0.0, 0.012), -0.05 * part, randfn(0.0, 0.012)), 0.06)
	secousse.tween_callback(_lacher_la_dalle.bind(bloc, case))


func _ajouter_au_bloc(bloc: RigidBody3D, modele: MeshInstance3D) -> void:
	var copie := modele.duplicate() as MeshInstance3D
	copie.visible = true
	copie.position = -bloc.position
	bloc.add_child(copie)


func _lacher_la_dalle(bloc: RigidBody3D, case: Vector2i) -> void:
	if not case in trous:  # le pont a été remis en état entre-temps
		bloc.queue_free()
		return
	_solide(case, false)
	voler_en_eclats(bloc.global_position)
	get_node("/root/Sons").jouer("rocher_casse", bloc.global_position)
	bloc.freeze = false
	bloc.angular_velocity = Vector3(randf_range(-1.2, 1.2), 0.0, randf_range(-1.2, 1.2))
	get_tree().create_timer(5.0, false).timeout.connect(bloc.queue_free)


## Trop loin pour en voir les détails : ni ombre, ni lampe.
func alleger(loin: bool) -> void:
	set_process(not loin)
	for maille: MeshInstance3D in _pont.find_children("*", "MeshInstance3D", true, false):
		if not maille.name.begins_with("Loin") and not maille.name.begins_with("Flancs"):
			maille.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if loin else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	if loin:
		for feu in _feux:
			feu.get_node("Lampe").visible = false


# --- Les feux --------------------------------------------------------------------------

func _brasero(place: Vector3) -> Node3D:
	var racine := Node3D.new()
	add_child(racine)
	racine.position = place
	var cuve: Node3D = BRASERO.instantiate()
	racine.add_child(cuve)
	Matieres.habiller(cuve)
	for maille: MeshInstance3D in cuve.find_children("*", "MeshInstance3D", true, false):
		if maille.mesh.surface_get_material(0).resource_name == "charbon":
			var braises: StandardMaterial3D = maille.get_surface_override_material(0)
			braises.emission_enabled = true
			braises.emission = Color("a82a08")
			racine.set_meta("braises", braises)
	var flammes := _particules(racine, _carre(0.62, FEU, Color.WHITE), 34, 0.75)
	flammes.name = "Flammes"
	flammes.position.y = 0.75
	flammes.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	flammes.emission_sphere_radius = 0.24
	flammes.initial_velocity_min = 0.7
	flammes.initial_velocity_max = 1.7
	flammes.gravity = Vector3.UP * 1.6
	flammes.spread = 10.0
	flammes.angle_max = 360.0
	flammes.scale_amount_curve = _courbe([0.75, 1.0, 0.15])
	flammes.color_ramp = _rampe([[0.0, Color(1.0, 0.62, 0.22, 0.0)], [0.15, Color(1.0, 0.55, 0.18, 0.5)],
		[0.5, Color(0.85, 0.27, 0.05, 0.4)], [1.0, Color(0.3, 0.05, 0.01, 0.0)]])
	var escarbilles := _particules(racine, _carre(0.045, FEU, Color(1.0, 0.5, 0.15)), 16, 2.4)
	escarbilles.position.y = 0.9
	escarbilles.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	escarbilles.emission_sphere_radius = 0.25
	escarbilles.initial_velocity_min = 1.0
	escarbilles.initial_velocity_max = 2.8
	escarbilles.gravity = Vector3(0.35, 0.5, 0.1)
	escarbilles.spread = 22.0
	escarbilles.color_ramp = _fondu(Color.WHITE)
	# Le signe de loin : une fumée noire, droite, plus haute que les arbres.
	var fumee := _particules(racine, _bouffee(1.3, FUMEE), 26, 9.0)
	fumee.name = "Fumee"
	fumee.color = Color(0.05, 0.047, 0.045, 0.75)
	fumee.position.y = 1.5
	fumee.initial_velocity_min = 1.7
	fumee.initial_velocity_max = 2.3
	fumee.gravity = Vector3(0.09, 0.03, 0.04)
	fumee.spread = 4.0
	fumee.angle_max = 360.0
	fumee.angular_velocity_min = -12.0
	fumee.angular_velocity_max = 12.0
	fumee.scale_amount_curve = _courbe([0.35, 1.5, 2.6])
	fumee.color_ramp = _rampe([[0.0, Color(1, 1, 1, 0)], [0.08, Color(1, 1, 1, 0.9)], [0.6, Color(1, 1, 1, 0.55)], [1.0, Color(1, 1, 1, 0)]])
	var lampe := OmniLight3D.new()
	lampe.name = "Lampe"
	lampe.position.y = 1.2
	lampe.light_color = LUEUR
	lampe.omni_range = 11.0
	lampe.omni_attenuation = 1.3
	racine.add_child(lampe)
	return racine


func _particules(parent: Node3D, forme: Mesh, nombre: int, vie: float) -> CPUParticles3D:
	var particules := CPUParticles3D.new()
	particules.mesh = forme
	particules.amount = nombre
	particules.lifetime = vie
	particules.direction = Vector3.UP
	particules.emitting = false
	particules.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(particules)
	return particules


# Une image qui brille : son fond noir n'ajoute rien.
func _carre(cote: float, image: Texture2D, couleur: Color) -> QuadMesh:
	var matiere := StandardMaterial3D.new()
	matiere.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	matiere.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	matiere.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	matiere.billboard_keep_scale = true
	matiere.vertex_color_use_as_albedo = true
	matiere.albedo_texture = image
	matiere.albedo_color = couleur
	var carre := QuadMesh.new()
	carre.size = Vector2.ONE * cote
	carre.material = matiere
	return carre


# Le fond noir de ces images sert de transparence (particule_douce.gdshader).
func _bouffee(cote: float, image: Texture2D) -> QuadMesh:
	var matiere := ShaderMaterial.new()
	matiere.shader = PARTICULE_DOUCE
	matiere.set_shader_parameter("image", image)
	var carre := QuadMesh.new()
	carre.size = Vector2.ONE * cote
	carre.material = matiere
	return carre


func _courbe(valeurs: Array) -> Curve:
	var courbe := Curve.new()
	courbe.max_value = 4.0
	for i in valeurs.size():
		courbe.add_point(Vector2(float(i) / (valeurs.size() - 1), valeurs[i]))
	return courbe


func _fondu(couleur: Color) -> Gradient:
	return _rampe([[0.0, couleur], [0.4, couleur], [1.0, Color(couleur, 0.0)]])


func _rampe(points: Array) -> Gradient:
	var rampe := Gradient.new()
	rampe.offsets = PackedFloat32Array(points.map(func(p: Array) -> float: return p[0]))
	rampe.colors = PackedColorArray(points.map(func(p: Array) -> Color: return p[1]))
	return rampe
