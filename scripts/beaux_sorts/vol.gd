extends Node3D
## =============================================================================
## vol.gd — Ce qu'on voit d'un sort en vol
## =============================================================================
## Suit le projectile sans en être l'enfant : quand il disparaît, la traînée
## finit de s'éteindre au lieu de s'effacer d'un coup.

const EXTINCTION := 0.7

var _beaux: Node
var _suivi: Node3D
var _genre := ""
var _camp := ""
var _coeur: Array[Node3D] = []
var _trainee: Array[CPUParticles3D] = []
var _lampe: OmniLight3D
var _force := 0.0
var _temps := randf() * 10.0
var _reste := -1.0  # temps d'extinction restant (-1 : encore en vol)


func preparer(beaux: Node, projectile: Node3D, genre: String, camp: String) -> void:
	_beaux = beaux
	_suivi = projectile
	_genre = genre
	_camp = camp
	name = "BeauVol"
	add_to_group(beaux.GROUPE_EFFETS)
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	top_level = true
	var monde := projectile.get_parent() as Node3D
	monde.add_child(self, true)
	global_position = projectile.global_position
	var r: Dictionary = beaux.reglages[genre]["vol"]
	if genre == "feu":
		_habiller_feu(r)
	else:
		_habiller_foudre(r)
	_force = r["lumiere"]
	_lampe = beaux.lampe(self, genre, camp, r["portee_lumiere"])
	# Un tir sans zone de dégâts n'a pas d'explosion : il finit petitement.
	if projectile.rayon_explosion <= 0.0:
		projectile.arrive.connect(func(point: Vector3) -> void:
			beaux.petit_impact(monde, point, genre, camp))


func _habiller_feu(r: Dictionary) -> void:
	var taille: float = r["taille"]
	_coeur.append(_beaux.particules(self, _beaux.matiere("boule", "feu", _camp, 0.55, 1.6), {
		"amount": 5, "lifetime": 0.55, "local_coords": true, "preprocess": 0.5, "angle_max": 360.0,
		"angular_velocity_min": -90.0, "angular_velocity_max": 90.0, "anim_offset_max": 1.0,
		"scale_amount_min": taille * 0.85, "scale_amount_max": taille * 1.1}))
	_coeur.append(_beaux.particules(self, _beaux.matiere("halo", "feu", _camp, 0.0, 0.8), {
		"amount": 1, "lifetime": 1.0, "local_coords": true, "preprocess": 0.5,
		"scale_amount_min": taille * 1.7, "scale_amount_max": taille * 1.7}))
	_trainee.append(_beaux.particules(self, _beaux.matiere("boule", "feu", _camp, 0.7, 1.35), {
		"amount": 34, "lifetime": r["trainee_s"], "lifetime_randomness": 0.4, "angle_max": 360.0,
		"anim_offset_max": 1.0, "emission_shape": CPUParticles3D.EMISSION_SHAPE_SPHERE,
		"emission_sphere_radius": taille * 0.16, "initial_velocity_max": 0.8,
		"gravity": Vector3.UP * 1.5, "scale_amount_min": taille * 0.55,
		"scale_amount_max": taille * 0.95,
		"color_ramp": _beaux.refroidir(_camp)}, "flamme"))
	_trainee.append(_beaux.particules(self, _beaux.matiere_trait("feu", _camp), {
		"amount": 16, "lifetime": 0.6, "lifetime_randomness": 0.5, "initial_velocity_min": 0.8,
		"initial_velocity_max": 2.6, "gravity": Vector3.DOWN * 5.0, "scale_amount_min": 0.35,
		"scale_amount_max": 0.8}, "eteint", false, Vector2(0.05, 0.3)))
	var fumee: CPUParticles3D = _beaux.particules(self, _beaux.matiere("fumee", "", _camp, 1.0, 1.0), {
		"amount": 9, "lifetime": 0.9, "angle_max": 360.0, "initial_velocity_max": 0.4,
		"gravity": Vector3.UP * 0.8, "scale_amount_min": taille * 0.7, "scale_amount_max": taille * 1.2,
		"color": Color(0.06, 0.055, 0.05, 0.28)}, "fumee")
	fumee.sorting_offset = -1.0
	_trainee.append(fumee)


func _habiller_foudre(r: Dictionary) -> void:
	var taille: float = r["taille"]
	_coeur.append(_beaux.particules(self, _beaux.matiere("halo", "foudre", _camp, 0.0, 1.3), {
		"amount": 1, "lifetime": 1.0, "local_coords": true, "preprocess": 0.5,
		"scale_amount_min": taille * 2.0, "scale_amount_max": taille * 2.0}))
	var arcs = _beaux.ArcsCorps.new()
	arcs.preparer(self, _beaux.palette_arcs(_camp), INF, taille * 0.5)
	add_child(arcs)
	_coeur.append(arcs)
	_trainee.append(_beaux.particules(self, _beaux.matiere_trait("foudre", _camp), {
		"amount": 14, "lifetime": 0.35, "lifetime_randomness": 0.5, "initial_velocity_min": 0.8,
		"initial_velocity_max": 2.6, "scale_amount_min": 0.35, "scale_amount_max": 0.8},
		"eteint", false, Vector2(0.04, 0.3)))


func _process(delta: float) -> void:
	_temps += delta
	if _reste >= 0.0:
		_reste -= delta
		if is_instance_valid(_lampe):
			_lampe.light_energy = maxf(_lampe.light_energy - delta * _force * 6.0, 0.0)
		if _reste < 0.0:
			queue_free()
		return
	if is_instance_valid(_suivi) and _suivi.is_inside_tree() and not _suivi.is_queued_for_deletion():
		global_position = _suivi.get_global_transform_interpolated().origin
		if is_instance_valid(_lampe):  # le feu respire, sans clignoter
			_lampe.light_energy = _force * (0.9 + 0.07 * sin(_temps * 13.0) + 0.05 * sin(_temps * 29.0))
		return
	_reste = EXTINCTION
	for element in _coeur:
		element.queue_free()
	for p in _trainee:
		p.emitting = false
