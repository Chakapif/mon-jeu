extends Node
## =============================================================================
## boule_de_fumee.gd — Pendant la Dispersion du Tisseombre, le héros n'est plus qu'une fumée
## =============================================================================
## Son corps entier disparaît (arme, bouclier, cape et ombre : tout est sous « Knight ») ;
## une fumée sombre et violette, sans forme, prend sa place, le suit et traîne un peu. Il
## se défait en fumée à l'entrée et se reforme d'un coup net à la sortie. Chaque image, on
## regarde si la Dispersion dure encore : fin, coupure, mort, façon quittée, carte quittée,
## il revient toujours. Posée par signes_tisseombre.gd. Réglages : data/boule_de_fumee.json.
## Planche d'images de vraie fumée : Unity Labs (CC0), celle de la fumée du draugr.

const CHEMIN := "res://scripts/bdd/data/boule_de_fumee.json"
const PLANCHE := preload("res://assets/effets/unity_labs/fumee_8x8.webp")

var _regles: Node  # tisseombre.gd
var _joueur: CharacterBody3D
var _fiche: Dictionary
var _boule := CPUParticles3D.new()
var _matiere := StandardMaterial3D.new()
var _teintes := Gradient.new()
var _fondu := Gradient.new()
var _caches: Array = []  # [ce qu'on a caché, était-il visible]
var _avant := Vector3.INF
var _vitesse := Vector3.ZERO


func _init(regles: Node, joueur: CharacterBody3D) -> void:
	name = "BouleDeFumee"
	_regles = regles
	_joueur = joueur
	_fiche = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN))


func _ready() -> void:
	# Une matière qui ne dépend pas de la lumière : on la lit de nuit comme de jour.
	_matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_matiere.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_matiere.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	_matiere.billboard_keep_scale = true
	_matiere.particles_anim_h_frames = 8
	_matiere.particles_anim_v_frames = 8
	_matiere.particles_anim_loop = true
	_matiere.albedo_texture = PLANCHE
	_matiere.vertex_color_use_as_albedo = true
	_matiere.cull_mode = BaseMaterial3D.CULL_DISABLED
	_matiere.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA  # jamais l'écran entier
	_matiere.distance_fade_min_distance = 0.3
	_matiere.distance_fade_max_distance = 1.0
	var teintes: Array = _fiche["teintes"]
	_teintes.set_color(0, Color(str(teintes[0])))
	_teintes.set_color(1, Color(str(teintes[1])))
	var opacite := float(_fiche["opacite"])
	_fondu.offsets = PackedFloat32Array([0.0, 0.18, 0.65, 1.0])
	_fondu.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, opacite), Color(1, 1, 1, opacite * 0.7), Color(1, 1, 1, 0)])
	_regler(_boule, int(_fiche["nombre"]), float(_fiche["vie_s"]))
	_boule.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_boule.emission_sphere_radius = _fiche["rayon_m"]
	_boule.spread = 60.0
	_boule.gravity = Vector3(0.0, 0.3, 0.0)
	_boule.tangential_accel_min = float(_fiche["roule"]) * 0.5
	_boule.tangential_accel_max = _fiche["roule"]
	_boule.radial_accel_min = -float(_fiche["resserre"])
	_boule.radial_accel_max = -float(_fiche["resserre"]) * 0.5
	_boule.damping_min = 1.0
	_boule.damping_max = 1.6
	_boule.preprocess = _fiche["vie_s"]  # pleine dès qu'elle naît : la Dispersion est courte
	_boule.emitting = false
	_joueur.add_child(_boule)


func _exit_tree() -> void:
	if not _caches.is_empty():
		_se_reformer("façon quittée", false)
	if is_instance_valid(_boule):
		_boule.queue_free()


## Vrai tant qu'il n'est qu'une fumée.
func est_fumee() -> bool:
	return not _caches.is_empty()


func _process(delta: float) -> void:
	if not is_instance_valid(_joueur):
		return
	if delta > 0.0:
		var ici := _joueur.global_position
		if _avant != Vector3.INF:
			var vitesse := (ici - _avant) / delta
			_vitesse = _vitesse.lerp(vitesse if vitesse.length() < 25.0 else Vector3.ZERO, minf(1.0, delta * 10.0))
		_avant = ici
	var mort: bool = _joueur.get_node("StatsVitales").est_mort()
	var voulu: bool = is_instance_valid(_regles) and _regles.disperse() and not mort
	if voulu and _caches.is_empty():
		_se_defaire()
	elif not voulu and not _caches.is_empty():
		_se_reformer("mort" if mort else "fin de la Dispersion")
	if _boule.emitting:
		# Une bouffée garde une part de sa vitesse : quand il court, la fumée s'étire derrière lui.
		var depart := Vector3.UP * 0.25 + _vitesse * float(_fiche["suit"])
		_boule.direction = depart.normalized()
		_boule.initial_velocity_min = maxf(0.0, depart.length() - 0.2)
		_boule.initial_velocity_max = depart.length() + 0.2
		_boule.global_basis = Basis()


# Le corps se défait : tout ce qui se voit de lui disparaît, ombre comprise.
func _se_defaire() -> void:
	var corps: Node3D = _joueur.get_node("Knight")
	var visibles: Array[Node] = [corps]
	# Et tout ce qui se dessine ailleurs sur lui : la cape, la fumée de la forme…
	for morceau: GeometryInstance3D in _joueur.find_children("*", "GeometryInstance3D", true, false):
		if morceau.is_visible_in_tree() and morceau != _boule and not morceau.has_meta("bouffee") \
				and not corps.is_ancestor_of(morceau):
			visibles.append(morceau)
	for morceau: Node3D in visibles:
		_caches.append([morceau, morceau.visible])
		morceau.visible = false
	_boule.visible = true
	_boule.restart()
	_boule.emitting = true
	_bouffee("entree_s")
	_joueur.get_node("/root/Debug").noter("tisseombre", "dispersion : il n'est plus qu'une fumée (%d morceaux cachés)" % _caches.size())


# Il revient d'un coup net : chaque morceau comme il était.
func _se_reformer(raison: String, eclat := true) -> void:
	for c: Array in _caches:
		if is_instance_valid(c[0]):
			c[0].visible = c[1]
	_caches.clear()
	if is_instance_valid(_boule):
		_boule.emitting = false
		_boule.visible = false  # d'un coup : l'éclat de sortie fait le passage
	if eclat:
		_bouffee("sortie_s")
	if is_instance_valid(_joueur) and _joueur.is_inside_tree():
		_joueur.get_node("/root/Debug").noter("tisseombre", "dispersion : il se reforme (%s)" % raison)


# Un éclat de fumée à l'entrée et à la sortie, qui se dissipe aussitôt.
func _bouffee(vie: String) -> void:
	var b := CPUParticles3D.new()
	var regle: Dictionary = _fiche["bouffee"]
	_regler(b, int(regle["nombre"]), float(regle[vie]))
	b.set_meta("bouffee", true)
	b.one_shot = true
	b.explosiveness = 0.9
	b.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	b.emission_box_extents = Vector3(0.3, 0.8, 0.25)
	b.direction = Vector3.UP
	b.spread = 180.0
	b.initial_velocity_min = float(regle["vitesse_m_s"]) * 0.5
	b.initial_velocity_max = regle["vitesse_m_s"]
	b.damping_min = 4.0
	b.damping_max = 6.0
	b.finished.connect(b.queue_free)
	_joueur.add_child(b)
	b.global_basis = Basis()
	b.emitting = true


func _regler(f: CPUParticles3D, nombre: int, vie: float) -> void:
	var carre := QuadMesh.new()
	carre.material = _matiere
	f.mesh = carre
	f.amount = nombre
	f.lifetime = vie
	f.local_coords = false
	f.position = Vector3.UP * float(_fiche["hauteur_m"])
	f.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	f.angle_max = 360.0
	f.angular_velocity_min = -60.0
	f.angular_velocity_max = 60.0
	f.anim_speed_min = 0.8
	f.anim_speed_max = 1.2
	f.scale_amount_min = _fiche["taille_m"][0]
	f.scale_amount_max = _fiche["taille_m"][1]
	var courbe := Curve.new()
	courbe.max_value = 2.0
	courbe.add_point(Vector2(0.0, 0.6))
	courbe.add_point(Vector2(1.0, 1.3))
	f.scale_amount_curve = courbe
	f.color_initial_ramp = _teintes
	f.color_ramp = _fondu
