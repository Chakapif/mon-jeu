extends Node3D
## =============================================================================
## force_element.gd — Une force vient sur le Sorcier, sans corps : rien que sa matière
## =============================================================================
## On les reconnaît à leur couleur et à leur mouvement : la foudre saute d'un point à l'autre,
## le vent se resserre en tournant avec ses plumes, le sable rampe, l'eau noire se cabre et
## s'enroule, le feu monte droit avec ses cendres. Des dessins seulement, aucune règle.
##     Force.venir(parent, "eau", pied, place, 0.9)
##     force.plonger(lieu, 0.4)       elle entre en lui, le frappe, et s'éteint
## Réglages : « forces » de ossature.json ; leurs teintes : « dechirure ».

const Bouffees := preload("res://scripts/boss_final/ossature/bouffees.gd")
const Coulee := preload("res://scripts/boss_final/ossature/coulee_d_eau.gd")
const TRAINE_S := 0.95     # la longueur de l'eau, en secondes de trajet
const SAUT_S := 0.12       # d'un saut de la foudre au suivant

var _esprit := ""
var _fiche: Dictionary
var _teintes: Dictionary
var _depart := Vector3.ZERO
var _place := Vector3.ZERO
var _cote := Vector3.RIGHT  # du Sorcier vers elle, à plat
var _vol_s := 1.0
var _age := 0.0
var _but := Vector3.ZERO
var _plonge_s := 0.0
var _plonge_age := 0.0
var _coulees: Array[Coulee] = []
var _vent: Node3D
var _trajet: Array[Vector4] = []  # où elle était, et quand
var _saut := -1


## [param pied] : celui du Sorcier ; [param place] : où elle s'arrête, par rapport à lui.
static func venir(parent: Node3D, esprit: String, pied: Vector3, place: Vector3, vol_s: float) -> Node3D:
	var elle := new()
	elle.name = "Force_" + esprit
	elle._esprit = esprit
	elle._fiche = ReglagesBossFinal.lire("ossature")["forces"][esprit]
	elle._teintes = ReglagesBossFinal.lire("ossature")["dechirure"][esprit]
	elle._vol_s = vol_s
	var a_plat := place.slide(Vector3.UP)
	elle._cote = a_plat.normalized()
	elle._place = pied + place
	elle._depart = pied + a_plat + elle._cote * float(elle._fiche["loin_m"]) + Vector3.UP * float(elle._fiche["haut_m"])
	elle.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF  # elle bouge à chaque image
	parent.add_child(elle)
	elle.global_position = elle._ou(0.0)
	elle._habiller()
	return elle


func plonger(but: Vector3, duree_s: float) -> void:
	_but = but
	_plonge_s = duree_s
	_depart = global_position


## La place qu'elle prend à l'écran, sans sa traîne.
func boite() -> AABB:
	var rayon := float(_fiche["rayon_m"])
	return AABB(global_position - Vector3.ONE * rayon, Vector3.ONE * rayon * 2.0)


func _process(delta: float) -> void:
	_age += delta
	if _plonge_s > 0.0:
		_plonge_age += delta
		var part := minf(_plonge_age / _plonge_s, 1.0)
		global_position = _depart.lerp(_but, part * part * part)
		if part >= 1.0:
			_frapper()
			_s_eteindre()
			return
	else:
		global_position = _ou(_age)
	if not _coulees.is_empty():
		_couler()
	if _vent != null:
		_vent.rotation.y = _age * 8.0
	if _esprit == "foudre":
		_foudroyer()


# Chacune a sa façon de venir, puis de tourner en rond en attendant son tour.
func _ou(age: float) -> Vector3:
	var part := clampf(age / _vol_s, 0.0, 1.0)
	var venu := 1.0 - pow(1.0 - part, 3.0)
	var ici := _depart.lerp(_place, venu)
	var travers := _cote.cross(Vector3.UP)
	match _esprit:
		"foudre":
			var saut := floorf(age / SAUT_S)
			ici = _depart.lerp(_place, minf(floorf(part * 5.0) / 4.0, 1.0))
			ici += Vector3(sin(saut * 12.9), sin(saut * 78.2), sin(saut * 37.7)) * 0.55
		"air":
			ici += Vector3.RIGHT.rotated(Vector3.UP, age * 7.0) * lerpf(5.0, 0.9, venu)
		"terre":
			ici += travers * sin(part * TAU * 1.5) * (1.0 - venu) * 2.5
			ici += (_cote * cos(age * 3.5) + travers * sin(age * 3.5)) * 0.9 * venu
		"eau":
			ici += Vector3.UP * sin(part * PI) * 2.5
			var large := 1.1 + 0.3 * sin(age * 3.1)
			ici += (_cote * sin(age * 5.5) + Vector3.UP * cos(age * 5.5) * 0.8 + travers * sin(age * 4.0) * 0.5) * large * venu
		"feu":
			ici += Vector3(sin(age * 9.0), sin(age * 13.0), cos(age * 11.0)) * 0.18
	return ici


func _habiller() -> void:
	var rayon := float(_fiche["rayon_m"])
	EclatsElement.tourner(self, str(_fiche["eclats_en"]), rayon, int(_fiche["eclats"]), float(_fiche["taille"]))
	match _esprit:
		"foudre":
			var coeur := Bouffees.planche(Bouffees.FUMEE, Vector2.ONE, 0.0)
			coeur.set_shader_parameter("halo", 1.0)
			coeur.set_shader_parameter("energie", 1.4)
			coeur.set_shader_parameter("recolore", 1.0)
			for nom: String in ["sombre", "milieu", "clair"]:
				coeur.set_shader_parameter(nom, Color.WHITE if nom == "clair" else Color(_teintes["lumiere"]))
			Bouffees.souffler(self, coeur, 5, 0.18, Vector2(1.0, 1.7) * rayon, true)
		"air":
			_trainer(["sombre", "milieu", "clair"], 0.1, Vector2(0.8, 1.8), 0.3)
			_vent = Bouffees.tourbillon(self, Color(_teintes["clair"]), 1.6)
			_vent.scale = Vector3(1.5, 0.9, 1.5) * rayon
		"terre":
			_trainer(["sombre", "milieu", "clair"], 0.8, Vector2(0.7, 1.5)).gravity = Vector3.DOWN * 0.8
		"eau":
			for part: float in [0.3, 0.17]:
				var coulee := Coulee.new(rayon * part, _teintes)
				add_child(coulee)
				_coulees.append(coulee)
			_couler()
			var embruns := _trainer(["noire", "milieu", "ecume"], 0.4, Vector2(0.12, 0.4))
			embruns.gravity = Vector3.DOWN * 6.0
			embruns.initial_velocity_max = 1.8
		"feu":
			var flammes := Bouffees.souffler(self, Bouffees.planche(Bouffees.FLAMME, Vector2(16, 4), 0.3),
				int(_fiche["images"]), 0.55, Vector2(1.1, 2.2) * rayon, true)
			flammes.angle_min = -30.0
			flammes.angle_max = 30.0
			flammes.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
			flammes.emission_sphere_radius = rayon * 0.35
			flammes.gravity = Vector3.UP * 6.0
			var cendres := _trainer(["sombre", "milieu", "clair"], 0.5, Vector2(0.8, 1.7))
			cendres.gravity = Vector3.UP * 3.5
	if float(_fiche["lampe"]) > 0.0:
		var lampe := OmniLight3D.new()
		lampe.light_color = Color(_teintes["lumiere"])
		lampe.light_energy = float(_fiche["lampe"])
		lampe.omni_range = 9.0
		add_child(lampe)


# La fumée qu'elle laisse derrière elle, à ses teintes.
func _trainer(noms: Array, opacite: float, tailles: Vector2, clarte := 1.0) -> CPUParticles3D:
	var rayon := float(_fiche["rayon_m"])
	var habit := Bouffees.poudre(noms.map(func(nom: String) -> String: return _teintes[nom]), opacite, clarte)
	var fumee := Bouffees.souffler(self, habit, int(_fiche["images"]), float(_fiche["traine_s"]), tailles * rayon, true)
	fumee.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	fumee.emission_sphere_radius = rayon * 0.5
	fumee.initial_velocity_max = 0.8
	return fumee


# L'eau suit le chemin de sa tête.
func _couler() -> void:
	_trajet.push_front(Vector4(global_position.x, global_position.y, global_position.z, _age))
	while _trajet.size() > 2 and _trajet[-2].w < _age - TRAINE_S:
		_trajet.pop_back()
	var points := PackedVector3Array()
	var a_cote := PackedVector3Array()  # la seconde coulée s'enroule autour de la première
	var k := 0
	for i in Coulee.POINTS:
		var quand := _age - TRAINE_S * i / (Coulee.POINTS - 1)
		while k < _trajet.size() - 1 and _trajet[k + 1].w > quand:
			k += 1
		var avant := _trajet[mini(k + 1, _trajet.size() - 1)]
		var ici := avant.lerp(_trajet[k], clampf(inverse_lerp(avant.w, _trajet[k].w, quand), 0.0, 1.0)) if avant.w < _trajet[k].w else avant
		points.append(Vector3(ici.x, ici.y, ici.z))
		a_cote.append(points[i] + Vector3(sin(quand * 9.0), cos(quand * 9.0), cos(quand * 7.0)) * 0.38)
	_coulees[0].suivre(points)
	_coulees[1].suivre(a_cote)


# Un éclair relie chacun de ses sauts, un autre part au hasard.
func _foudroyer() -> void:
	var saut := int(_age / SAUT_S)
	if saut == _saut:
		return
	var avant := _ou(maxf(_saut, 0) * SAUT_S)
	_saut = saut
	var rayon := float(_fiche["rayon_m"])
	Bouffees.eclair(self, avant if avant.distance_to(global_position) > 0.6 else global_position + _au_hasard(rayon * 1.6),
		global_position, 0.22)
	Bouffees.eclair(self, global_position, global_position + _au_hasard(rayon * 2.6), 0.14)


static func _au_hasard(rayon: float) -> Vector3:
	return Vector3(randfn(0, 1), randfn(0, 1), randfn(0, 1)).normalized() * rayon


# Elle le frappe : un trait de sa matière, de là où elle a plongé jusqu'à lui, une gerbe là où
# elle entre, et un éclair de sa lumière. Posés à côté d'elle : elle s'éteint aussitôt.
func _frapper() -> void:
	var coup: Dictionary = ReglagesBossFinal.lire("ossature")["forces"]["coup"]
	var ici := Node3D.new()
	ici.name = "Coup_" + _esprit
	get_parent().add_child(ici)
	ici.global_position = _but
	var lampe := OmniLight3D.new()
	lampe.light_color = Color(_teintes["lumiere"])
	lampe.light_energy = float(coup["lampe"])
	lampe.omni_range = float(coup["portee_m"])
	ici.add_child(lampe)
	var vie := float(coup["vie_s"])
	if _esprit != "foudre":  # son éclair la relie déjà à lui
		var habit := _habit_du_coup()
		var rayon := float(_fiche["rayon_m"])
		var trait := Bouffees.souffler(ici, habit, int(coup["grains"]), vie, Vector2(0.35, 0.8) * rayon)
		trait.emission_shape = CPUParticles3D.EMISSION_SHAPE_POINTS
		var points := PackedVector3Array()
		for i in 12:
			points.append(_depart.lerp(_but, i / 11.0) - _but)
		trait.emission_points = points
		trait.direction = (_but - _depart).normalized()
		trait.spread = 12.0
		trait.initial_velocity_min = float(coup["vitesse"]) * 0.3
		trait.initial_velocity_max = float(coup["vitesse"]) * 0.6
		var gerbe := Bouffees.souffler(ici, habit, int(coup["gerbe"]), vie, Vector2(0.25, 0.6) * rayon)
		gerbe.direction = (_depart - _but).normalized()
		gerbe.spread = 70.0
		gerbe.initial_velocity_min = float(coup["vitesse"]) * 0.5
		gerbe.initial_velocity_max = float(coup["vitesse"])
		gerbe.damping_min = float(coup["vitesse"])
		gerbe.damping_max = float(coup["vitesse"]) * 1.5
	var fin := ici.create_tween()
	fin.tween_property(lampe, "light_energy", 0.0, float(coup["lampe_s"])).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	fin.tween_interval(maxf(vie - float(coup["lampe_s"]), 0.0) + 0.3)
	fin.tween_callback(ici.queue_free)


# Sa matière : des flammes pour le feu, la poudre de ses teintes pour les autres.
func _habit_du_coup() -> ShaderMaterial:
	if _esprit == "feu":
		return Bouffees.planche(Bouffees.FLAMME, Vector2(16, 4), 0.9)
	var noms: Array = ["noire", "milieu", "ecume"] if _esprit == "eau" else ["sombre", "milieu", "clair"]
	return Bouffees.poudre(noms.map(func(nom: String) -> String: return _teintes[nom]), 0.9, 1.4)


# Elle est entrée : il ne reste que sa traîne, qui s'efface d'elle-même.
func _s_eteindre() -> void:
	set_process(false)
	for enfant in get_children():
		if enfant is CPUParticles3D:
			enfant.emitting = false
		else:
			enfant.queue_free()
	var fin := create_tween()
	fin.tween_interval(float(_fiche["traine_s"]) + 0.6)
	fin.tween_callback(queue_free)
