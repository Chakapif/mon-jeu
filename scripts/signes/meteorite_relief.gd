extends "res://scripts/meteorite_vue.gd"
## =============================================================================
## meteorite_relief.gd — Une météorite en vraie roche, annoncée par le sol lui-même
## =============================================================================
## Carte d'essai (signes.gd). Même chute, même durée, même cratère que
## meteorite_vue.gd, dont elle hérite ; seule la matière change. Plus de disque ni de
## liseré rouge : la terre sèche, se fend, fume et tremble de plus en plus sous ce qui
## arrive, et une braise mince suit le bord exact de ce qui blesse. Au choc, des dalles du
## vrai sol se dressent autour du cratère : l'annonce et le coup sont ceux de effets_zone.
## Le feu et la fumée sont ceux de beaux_sorts.gd : pas un de plus à charger.

const DALLES := preload("res://scenes/effets_zone/choc.tscn")
const Roche := preload("res://scripts/effets_zone/roche.gd")
const BLOC := preload("res://scripts/signes/roche_brulee.gdshader")
const TERRE := preload("res://scripts/signes/cratere_brule.gdshader")
const BRUIT := preload("res://assets/effets/effets_zone/bruit.png")
const MATIERE := "meteorite"  # sa ligne dans les « matieres » de effets_zone.json

static var _bloc: ArrayMesh

var _annonce: Node3D
var _beaux: Node


## Vrai si cette carte a de quoi la montrer.
static func possible(arbre: SceneTree) -> bool:
	return arbre.get_first_node_in_group("beaux_sorts") != null


func _ready() -> void:
	_beaux = get_tree().get_first_node_in_group("beaux_sorts")
	_meteorite.tombee.connect(_sur_choc.unbind(1))
	_annonce = DALLES.instantiate()
	_annonce.forme = "cratere"
	_annonce.boss = MATIERE
	# Celles que lance le héros ont une teinte : rien à esquiver pour lui.
	_annonce.geste = "aucun" if "teinte" in _meteorite else "esquiver"
	if _annonce.geste == "esquiver":
		_annonce.add_to_group("annonce_sol")  # l'écran ne tremble pas tant qu'elle se lit
	_annonce.relief = _annonce.relief_du_monde(self)
	add_child(_annonce)
	var zone: Array = _annonce.rond(_rayon)
	_annonce.annoncer(Transform3D(Basis.IDENTITY, global_position), zone[0], zone[1], global_position)
	_depart = global_position + _d_ou_elle_vient() * LOIN + Vector3.UP * HAUT
	_chute = _creer_chute()
	add_child(_chute)


func _physics_process(delta: float) -> void:
	if _meteorite.etape == _meteorite.Etape.ANNONCE:
		_annonce.suivre(clampf(_meteorite.temps / float(_meteorite.reglages["annonce_s"]), 0.0, 1.0))
	super(delta)


# Le bloc, le feu qui l'enveloppe, et sa fumée qui reste en l'air derrière lui.
func _creer_chute() -> Node3D:
	var chute := Node3D.new()
	chute.name = "Chute"
	chute.top_level = true
	chute.position = _depart
	var part := _rayon / RAYON_DES_SCENES
	var bloc := MeshInstance3D.new()
	bloc.name = "Rocher"
	bloc.mesh = _maille_du_bloc()
	bloc.scale = Vector3.ONE * 1.45 * part
	bloc.material_override = _roche(1.0)
	chute.add_child(bloc)
	var fumee: CPUParticles3D = _beaux.particules(chute, _beaux.matiere("fumee", "", "joueur", 1.0, 1.0), {
		"name": "Fumee", "amount": 80, "lifetime": 2.4, "local_coords": false,
		"emission_shape": CPUParticles3D.EMISSION_SHAPE_SPHERE, "emission_sphere_radius": 0.5 * part,
		"scale_amount_min": 3.0 * part, "scale_amount_max": 5.5 * part, "angle_max": 360.0,
		"initial_velocity_max": 0.9, "gravity": Vector3.UP * 0.5, "color": Color(0.17, 0.15, 0.14, 0.62)}, "fumee")
	fumee.sorting_offset = -2.0
	_beaux.particules(chute, _beaux.matiere("explosion_sombre", "feu", "joueur", 1.0, 1.7), {
		"name": "Feu", "amount": 46, "lifetime": 0.55, "local_coords": false,
		"emission_shape": CPUParticles3D.EMISSION_SHAPE_SPHERE, "emission_sphere_radius": 0.7 * part,
		"scale_amount_min": 2.6 * part, "scale_amount_max": 4.4 * part, "angle_max": 360.0,
		"initial_velocity_max": 1.6}, "flamme")
	var lumiere := OmniLight3D.new()
	lumiere.name = "Lumiere"
	lumiere.light_color = Color(1.0, 0.52, 0.2)
	lumiere.light_energy = 5.0
	lumiere.omni_range = 26.0
	chute.add_child(lumiere)
	return chute


func _sur_choc() -> void:
	_annonce.remove_from_group("annonce_sol")
	_annonce.frapper()
	_chute.global_position = global_position
	_chute.get_node("Rocher").visible = false
	_chute.get_node("Lumiere").visible = false
	for traine: CPUParticles3D in [_chute.get_node("Feu"), _chute.get_node("Fumee")]:
		traine.emitting = false
	_chute.create_tween().tween_callback(_chute.queue_free).set_delay(TRAINEE)
	_beaux.exploser(self, global_position + Vector3.UP * 0.5, _rayon, "joueur")
	_gerbe()
	_creer_cratere()
	_fumee = _beaux.particules(self, _beaux.matiere("fumee", "", "joueur", 1.0, 1.0), {
		"name": "Fumee", "amount": 9, "lifetime": 4.0, "lifetime_randomness": 0.3, "position": Vector3.UP * 0.3,
		"emission_shape": CPUParticles3D.EMISSION_SHAPE_SPHERE, "emission_sphere_radius": _rayon * 0.35,
		"direction": Vector3.UP, "spread": 14.0, "initial_velocity_min": 0.7, "initial_velocity_max": 1.5,
		"scale_amount_min": _rayon * 0.35, "scale_amount_max": _rayon * 0.7, "angle_max": 360.0,
		"gravity": Vector3(0.25, 0.15, 0.1), "color": Color(0.24, 0.22, 0.21, 0.34)}, "fumee")


# La terre qu'elle arrache monte droit, puis retombe en s'ouvrant.
func _gerbe() -> void:
	var terre: CPUParticles3D = _beaux.particules(self, _beaux.matiere("fumee", "", "joueur", 1.0, 1.0), {
		"amount": 20, "lifetime": 1.9, "lifetime_randomness": 0.35, "explosiveness": 0.94,
		"emission_shape": CPUParticles3D.EMISSION_SHAPE_SPHERE, "emission_sphere_radius": _rayon * 0.3,
		"direction": Vector3.UP, "spread": 26.0, "initial_velocity_min": _rayon * 0.9,
		"initial_velocity_max": _rayon * 2.9, "damping_min": _rayon * 0.4, "damping_max": _rayon * 0.9,
		"scale_amount_min": _rayon * 0.4, "scale_amount_max": _rayon * 0.95, "angle_max": 360.0,
		"gravity": Vector3.DOWN * 7.0, "color": Color(0.30, 0.24, 0.18, 0.8)}, "fumee", true)
	terre.sorting_offset = -1.5
	terre.create_tween().tween_callback(terre.queue_free).set_delay(3.0)


func _creer_cratere() -> void:
	super()
	_sol_brule = terre()
	$Cratere.material_override = _sol_brule


func _poser_les_pierres(bourrelet: PackedVector3Array) -> void:
	super(bourrelet)
	_pierres.multimesh.mesh = _maille_du_bloc()
	_pierres.material_override = _roche(0.0)


## La terre calcinée du cratère.
static func terre() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = TERRE
	m.set_shader_parameter("roche", ROCHE)
	m.set_shader_parameter("bruit", BRUIT)
	return m


# [param feu] : 1 pour le bloc qui tombe, 0 pour ses éclats, qui ne font que tiédir.
static func _roche(feu: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = BLOC
	m.set_shader_parameter("roche", ROCHE)
	m.set_shader_parameter("bruit", BRUIT)
	m.set_shader_parameter("feu", feu)
	return m


# Une vraie pierre : une boule creusée par deux bruits et tranchée par quelques plans, lisse
# partout sauf aux cassures. Rayon 1 ; la même pour toutes.
static func _maille_du_bloc() -> ArrayMesh:
	if _bloc != null:
		return _bloc
	var hasard := RandomNumberGenerator.new()
	hasard.seed = 21
	var coupes: Array[Plane] = []
	for i in 9:
		coupes.append(Plane(Vector3(hasard.randfn(), hasard.randfn(), hasard.randfn()).normalized(), hasard.randf_range(0.66, 0.86)))
	var bosses := FastNoiseLite.new()
	bosses.seed = 4
	bosses.frequency = 1.1
	bosses.fractal_octaves = 4
	var boule := SphereMesh.new()
	boule.radius = 1.0
	boule.height = 2.0
	boule.radial_segments = 32
	boule.rings = 16
	var brut := boule.get_mesh_arrays()
	var points: PackedVector3Array = brut[Mesh.ARRAY_VERTEX]
	for i in points.size():
		var p := points[i] * (1.0 + 0.16 * bosses.get_noise_3dv(points[i]))
		for coupe in coupes:
			var de_trop := coupe.distance_to(p)
			if de_trop > 0.0:
				p -= coupe.normal * de_trop * 0.93
		points[i] = p * (1.0 + 0.05 * bosses.get_noise_3dv(p * 3.0))
	brut[Mesh.ARRAY_VERTEX] = points
	brut[Mesh.ARRAY_NORMAL] = null
	brut[Mesh.ARRAY_TANGENT] = null
	var outil := SurfaceTool.new()
	outil.create_from_arrays(brut)
	outil.generate_normals()
	_bloc = outil.commit()
	return _bloc
