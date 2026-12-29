extends Node
## =============================================================================
## signes_talents.gd — Ce qu'on voit des sorts de l'arbre de talents
## =============================================================================
## Posé par sorts_talents.gd, dont il suit les signaux. Rien ici ne touche au jeu.
## Tout est en relief, dans des matières du monde : pierre et poussière pour la charge,
## brume et éclats de glace pour le magicien, terre pour la roulade, lueurs vertes pour
## le soin. Ni violet ni noir (le Néant), ni or brûlant (la parade).

const ElanCharge := preload("res://scripts/elan_charge.gd")
const DOUCE := preload("res://scripts/particule_douce.gdshader")
const COQUE := preload("res://scripts/coque_de_givre.gdshader")
const FUMEES := [preload("res://assets/effets/particules/smoke_07.png"), preload("res://assets/effets/particules/smoke_08.png")]
const LUEUR := preload("res://assets/effets/particules/light_01.png")
const ROCHE := preload("res://assets/matieres/roche.webp")
const ROCHE_RELIEF := preload("res://assets/matieres/roche_relief.webp")

const POUSSIERE := Color(0.50, 0.44, 0.36, 0.75)
const BRUME := Color(0.72, 0.80, 0.86, 0.60)
const GLACE := Color(0.62, 0.77, 0.86)
const PIERRE := Color(0.62, 0.60, 0.57)
const TERRE := Color(0.42, 0.34, 0.25)
const VIE := Color(0.62, 0.92, 0.55, 0.85)
## Un peu plus grande que le héros : centre et demi-tailles de la coque.
const COQUE_CENTRE := Vector3(0.0, 1.05, 0.0)
const COQUE_TAILLE := Vector3(1.15, 1.35, 1.15)
## Elle se fendille quand il lui reste moins que cela.
const COQUE_FIN_S := 0.8

var _sorts: Node
var _combat: Node
var _joueur: CharacterBody3D
var _coque: MeshInstance3D
var _matiere_coque: ShaderMaterial
var _trainee: Array[CPUParticles3D] = []  # derrière lui, pendant la charge
var _incantation: CPUParticles3D          # les lueurs qui se rassemblent avant le soin
var _depart: Node3D                       # la glace dressée là où il peut revenir
var _dernier_depart := Vector3.ZERO

static var _formes := {}    # gardées : une forme par sorte d'éclat
static var _matieres := {}


func _ready() -> void:
	name = "Signes"
	_sorts = get_parent()
	_combat = _sorts.get_parent()
	_joueur = _combat.get_parent()
	var elan := ElanCharge.new()
	elan.avec_poussiere = false
	_sorts.add_child.call_deferred(elan)
	_sorts.charge_commencee.connect(_sur_charge.bind(true))
	_sorts.charge_finie.connect(_sur_charge.bind(false))
	_sorts.heurte.connect(_sur_heurt)
	_sorts.teleporte.connect(_sur_teleportation)
	_sorts.retour_change.connect(_sur_retour)
	_sorts.bulle_levee.connect(_lever_la_coque)
	_sorts.bulle_touchee.connect(_frapper_la_coque)
	_sorts.bulle_finie.connect(_briser_la_coque)
	_sorts.roule.connect(_sur_roulade)
	_sorts.soigne.connect(_sur_soin)
	_poser_les_traines.call_deferred()


func _process(_delta: float) -> void:
	if _matiere_coque != null and _sorts.protege():
		_matiere_coque.set_shader_parameter("fin", clampf(1.0 - _sorts.reste_de_bulle() / COQUE_FIN_S, 0.0, 1.0))
	if _incantation != null:
		_incantation.emitting = _combat.incante() and _combat._incantation["effet"] == "soin"


# --- La charge ----------------------------------------------------------------

func _poser_les_traines() -> void:
	for i in FUMEES.size():
		var fumee := _bouffees(FUMEES[i], POUSSIERE, 1.5, 22, 0.9)
		fumee.initial_velocity_max = 1.6
		_trainee.append(fumee)
	var cailloux := _eclats("pierre", 26, 0.9)
	cailloux.initial_velocity_min = 2.0
	cailloux.initial_velocity_max = 5.0
	cailloux.scale_amount_max = 0.16
	_trainee.append(cailloux)
	for traine in _trainee:
		traine.one_shot = false
		traine.explosiveness = 0.0
		traine.emitting = false
		traine.position.y = 0.2
		_joueur.add_child(traine)
	_incantation = _lueurs(20, 1.0)
	_incantation.one_shot = false
	_incantation.explosiveness = 0.0
	_incantation.emitting = false
	_incantation.radial_accel_min = -2.0
	_incantation.radial_accel_max = -1.0
	_joueur.add_child(_incantation)


func _sur_charge(commence: bool) -> void:
	for traine in _trainee:
		traine.emitting = commence
	if commence:
		_jaillir(_joueur.global_position, POUSSIERE, 1.8, 10)


func _sur_heurt(point: Vector3, sens: Vector3) -> void:
	_jaillir(point + Vector3.UP * 0.6, POUSSIERE, 2.0, 12)
	var morceaux := _poser(_eclats("pierre", 18, 1.1), point + Vector3.UP * 0.5)
	morceaux.direction = (sens + Vector3.UP * 0.7).normalized()
	morceaux.spread = 40.0
	morceaux.initial_velocity_min = 4.0
	morceaux.initial_velocity_max = 9.0


# --- La téléportation ------------------------------------------------------------

func _sur_teleportation(depart: Vector3, arrivee: Vector3, _retour: bool) -> void:
	_dernier_depart = depart
	for point: Vector3 in [depart, arrivee]:
		var brume := _jaillir(point + Vector3.UP * 0.9, BRUME, 2.1, 14)
		for bouffee in brume:
			bouffee.emission_box_extents = Vector3(0.35, 0.9, 0.35)
			bouffee.gravity = Vector3(0.0, 0.8, 0.0)
		var glace := _poser(_eclats("glace", 22, 0.9), point + Vector3.UP * 0.4)
		glace.initial_velocity_min = 2.5
		glace.initial_velocity_max = 6.0
		_eclairer(point + Vector3.UP * 1.2, Color(0.70, 0.86, 1.0), 2.5, 0.35)
	# Un filet de brume garde un instant le chemin : on comprend d'où il vient.
	var pas := ceili(depart.distance_to(arrivee) / 1.6)
	for i in range(1, pas):
		_jaillir(depart.lerp(arrivee, float(i) / pas) + Vector3.UP * 0.8, Color(BRUME, 0.3), 1.1, 2)


# Des lames de glace là où rappuyer le ramène, tant qu'il le peut.
func _sur_retour(possible: bool) -> void:
	if _depart != null:
		var ancien := _depart
		_depart = null
		var fonte := ancien.create_tween()
		fonte.tween_property(ancien, "scale", Vector3(1.0, 0.01, 1.0), 0.25)
		fonte.tween_callback(ancien.queue_free)
	if not possible:
		return
	_depart = Node3D.new()
	_depart.name = "DepartDeTeleportation"
	_depart.position = _dernier_depart
	_joueur.get_parent().add_child(_depart)
	for i in 7:
		var lame := MeshInstance3D.new()
		lame.mesh = _forme("glace", i % 3)
		lame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var angle := TAU * i / 7.0 + 0.4 * (i % 2)
		lame.position = Vector3(cos(angle), 0.0, sin(angle)) * (0.55 + 0.12 * (i % 3))
		lame.rotation = Vector3(sin(angle) * 0.35, angle, -cos(angle) * 0.35)
		lame.scale = Vector3(0.13, 0.5 + 0.2 * (i % 3), 0.13)
		_depart.add_child(lame)
	var brume := _bouffees(FUMEES[0], Color(BRUME, 0.35), 0.9, 8, 1.4)
	brume.one_shot = false
	brume.explosiveness = 0.0
	brume.position.y = 0.2
	_depart.add_child(brume)
	brume.emitting = true
	_depart.scale.y = 0.01
	_depart.create_tween().tween_property(_depart, "scale:y", 1.0, 0.2).set_ease(Tween.EASE_OUT)


# --- Le bouclier magique ------------------------------------------------------------

func _lever_la_coque() -> void:
	_retirer_la_coque()
	_matiere_coque = ShaderMaterial.new()
	_matiere_coque.shader = COQUE
	_matiere_coque.set_shader_parameter("givre", ROCHE)
	_coque = MeshInstance3D.new()
	_coque.name = "BouclierMagique"
	_coque.mesh = _forme("coque")
	_coque.material_override = _matiere_coque
	_coque.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_coque.position = COQUE_CENTRE
	_coque.scale = COQUE_TAILLE
	_joueur.add_child(_coque)
	_animer("leve", 0.0, 1.0, 0.25)
	_poser(_eclats("glace", 12, 0.6), _joueur.global_position + Vector3.UP * 0.3)
	_jaillir(_joueur.global_position + Vector3.UP * 0.3, BRUME, 1.6, 6)


func _frapper_la_coque() -> void:
	if _coque == null:
		return
	_animer("coup", 1.0, 0.0, 0.4)
	_poser(_eclats("glace", 10, 0.7), _joueur.global_position + COQUE_CENTRE)
	_eclairer(_joueur.global_position + COQUE_CENTRE, Color(0.70, 0.86, 1.0), 1.8, 0.2)


# Éclatée par un coup, elle part au loin ; finie, elle tombe autour de lui.
func _briser_la_coque(eclatee: bool) -> void:
	if _coque == null:
		return
	var coque := _coque
	var ici := coque.global_position
	_coque = null
	coque.reparent(_joueur.get_parent())  # les morceaux restent où ils sont tombés
	coque.global_position = ici
	var duree := 0.8 if eclatee else 0.6
	_matiere_coque.set_shader_parameter("force", 1.6 if eclatee else 0.35)
	_matiere_coque.set_shader_parameter("efface", duree)
	var chute := _animer("eclate", 0.0, duree, duree)
	chute.tween_callback(coque.queue_free)
	_matiere_coque = null
	if eclatee:
		_poser(_eclats("glace", 30, 1.0), ici).initial_velocity_max = 9.0
		_eclairer(ici, Color(0.70, 0.86, 1.0), 3.5, 0.3)


func _retirer_la_coque() -> void:
	if _coque != null:
		_coque.queue_free()
		_coque = null


func _animer(reglage: String, de: float, a: float, duree: float) -> Tween:
	var matiere := _matiere_coque
	var anime := _joueur.create_tween()
	anime.tween_method(func(v: float) -> void: matiere.set_shader_parameter(reglage, v), de, a, duree)
	return anime


# --- Roulade et soin -------------------------------------------------------------------

# Il part en arrière : la terre est jetée devant.
func _sur_roulade(depart: Vector3) -> void:
	for bouffee in _jaillir(depart + Vector3.UP * 0.2, POUSSIERE, 1.6, 12):
		bouffee.direction = _combat._devant()
		bouffee.spread = 60.0
		bouffee.initial_velocity_max = 3.0
	var terre := _poser(_eclats("terre", 20, 0.8), depart + Vector3.UP * 0.2)
	terre.direction = (_combat._devant() + Vector3.UP * 0.6).normalized()
	terre.spread = 45.0
	terre.scale_amount_max = 0.14


func _sur_soin() -> void:
	var lueurs := _lueurs(46, 1.5)
	lueurs.explosiveness = 0.55
	_joueur.add_child(lueurs)
	lueurs.finished.connect(lueurs.queue_free)
	lueurs.emitting = true
	_eclairer(_joueur.global_position + Vector3.UP * 1.2, Color(0.60, 1.0, 0.55), 2.2, 0.9)


# Elles montent en tournant autour de lui.
func _lueurs(nombre: int, duree: float) -> CPUParticles3D:
	var lueurs := _bouffees(LUEUR, VIE, 0.22, nombre, duree)
	lueurs.local_coords = true
	lueurs.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	lueurs.emission_ring_axis = Vector3.UP
	lueurs.emission_ring_radius = 0.85
	lueurs.emission_ring_inner_radius = 0.55
	lueurs.emission_ring_height = 0.6
	lueurs.position.y = 0.4
	lueurs.spread = 12.0
	lueurs.gravity = Vector3(0.0, 0.6, 0.0)
	lueurs.initial_velocity_min = 0.7
	lueurs.initial_velocity_max = 1.5
	lueurs.tangential_accel_min = 1.5
	lueurs.tangential_accel_max = 3.0
	return lueurs


# --- Matières et particules --------------------------------------------------------------

func _eclairer(point: Vector3, couleur: Color, force: float, duree: float) -> void:
	var lampe := OmniLight3D.new()
	lampe.light_color = couleur
	lampe.light_energy = force
	lampe.omni_range = 7.0
	lampe.position = point
	_joueur.get_parent().add_child(lampe)
	var baisse := lampe.create_tween()
	baisse.tween_property(lampe, "light_energy", 0.0, duree)
	baisse.tween_callback(lampe.queue_free)


# Une bouffée d'un seul coup, dans les deux dessins de fumée.
func _jaillir(point: Vector3, couleur: Color, taille: float, nombre: int) -> Array[CPUParticles3D]:
	var deux: Array[CPUParticles3D] = []
	for fumee: Texture2D in FUMEES:
		deux.append(_poser(_bouffees(fumee, couleur, taille, maxi(nombre / 2, 1), 1.1), point))
	return deux


# Dans le monde, d'un seul coup, et il se retire tout seul.
func _poser(particules: CPUParticles3D, point: Vector3) -> CPUParticles3D:
	particules.position = point
	particules.finished.connect(particules.queue_free)
	_joueur.get_parent().add_child(particules)
	particules.emitting = true
	return particules


func _particules(forme: Mesh, nombre: int, duree: float) -> CPUParticles3D:
	var particules := CPUParticles3D.new()
	particules.emitting = false
	particules.one_shot = true
	particules.explosiveness = 0.95
	particules.local_coords = false
	particules.mesh = forme
	particules.amount = nombre
	particules.lifetime = duree
	particules.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	particules.direction = Vector3.UP
	return particules


func _bouffees(image: Texture2D, couleur: Color, taille: float, nombre: int, duree: float) -> CPUParticles3D:
	var carre := QuadMesh.new()
	carre.size = Vector2.ONE * taille
	carre.material = _matiere_douce(image)
	var bouffees := _particules(carre, nombre, duree)
	bouffees.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	bouffees.emission_box_extents = Vector3(0.4, 0.2, 0.4)
	bouffees.spread = 80.0
	bouffees.gravity = Vector3(0.0, 0.3, 0.0)
	bouffees.initial_velocity_min = 0.3
	bouffees.initial_velocity_max = 1.3
	bouffees.angle_max = 360.0
	bouffees.angular_velocity_max = 40.0
	bouffees.scale_amount_min = 0.6
	bouffees.color = couleur
	var fondu := Gradient.new()
	fondu.set_color(0, Color.WHITE)
	fondu.set_color(1, Color(1.0, 1.0, 1.0, 0.0))
	bouffees.color_ramp = fondu
	return bouffees


# Des morceaux de vraie matière, qui retombent.
func _eclats(sorte: String, nombre: int, duree: float) -> CPUParticles3D:
	var eclats := _particules(_forme(sorte), nombre, duree)
	eclats.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	eclats.emission_sphere_radius = 0.5
	eclats.particle_flag_rotate_y = true
	eclats.spread = 70.0
	eclats.gravity = Vector3(0.0, -12.0, 0.0)
	eclats.initial_velocity_min = 2.0
	eclats.initial_velocity_max = 5.0
	eclats.angle_max = 360.0
	eclats.angular_velocity_min = -400.0
	eclats.angular_velocity_max = 400.0
	eclats.scale_amount_min = 0.05
	eclats.scale_amount_max = 0.2
	var fonte := Curve.new()
	fonte.add_point(Vector2(0.0, 1.0))
	fonte.add_point(Vector2(0.7, 1.0))
	fonte.add_point(Vector2(1.0, 0.0))
	eclats.scale_amount_curve = fonte
	return eclats


static func _matiere_douce(image: Texture2D) -> ShaderMaterial:
	if not _matieres.has(image):
		var matiere := ShaderMaterial.new()
		matiere.shader = DOUCE
		matiere.set_shader_parameter("image", image)
		_matieres[image] = matiere
	return _matieres[image]


static func _matiere(sorte: String) -> StandardMaterial3D:
	if not _matieres.has(sorte):
		var matiere := StandardMaterial3D.new()
		matiere.albedo_texture = ROCHE
		matiere.normal_enabled = true
		matiere.normal_texture = ROCHE_RELIEF
		matiere.uv1_triplanar = true
		matiere.uv1_scale = Vector3.ONE * 0.6
		matiere.albedo_color = {"pierre": PIERRE, "terre": TERRE, "glace": GLACE}[sorte]
		matiere.roughness = 0.95
		if sorte == "glace":
			matiere.roughness = 0.2
			matiere.metallic_specular = 0.8
			matiere.emission_enabled = true
			matiere.emission = GLACE
			matiere.emission_energy_multiplier = 0.35
		_matieres[sorte] = matiere
	return _matieres[sorte]


# « pierre », « terre », « glace » : un morceau irrégulier, de rayon 1. « coque » : la
# sphère de plaques du bouclier magique.
static func _forme(sorte: String, numero := 0) -> Mesh:
	var cle := "%s %d" % [sorte, numero]
	if not _formes.has(cle):
		_formes[cle] = _creer_coque() if sorte == "coque" else _creer_eclat(sorte, numero)
	return _formes[cle]


# Vingt faces, aux sommets déplacés au hasard ; la glace est en lame, plus haute que large.
static func _creer_eclat(sorte: String, numero: int) -> ArrayMesh:
	var hasard := RandomNumberGenerator.new()
	hasard.seed = 7 + numero
	var points: Array[Vector3] = []
	for sommet in _sommets():
		var point := sommet * hasard.randf_range(0.65, 1.0)
		points.append(point * Vector3(0.45, 1.3, 0.45) if sorte == "glace" else point * Vector3(1.0, 0.7, 0.85))
	var outil := SurfaceTool.new()
	outil.begin(Mesh.PRIMITIVE_TRIANGLES)
	outil.set_smooth_group(-1)
	for face in _faces():
		for i in face:
			outil.add_vertex(points[i])
	outil.generate_normals()
	outil.set_material(_matiere(sorte))
	return outil.commit()


# Quatre-vingts plaques un peu rentrées sur elles-mêmes : une fente entre deux.
static func _creer_coque() -> ArrayMesh:
	var hasard := RandomNumberGenerator.new()
	hasard.seed = 11
	var sommets := _sommets()
	var milieux := {}
	var outil := SurfaceTool.new()
	outil.begin(Mesh.PRIMITIVE_TRIANGLES)
	outil.set_smooth_group(-1)
	for face in _faces():
		var m: Array[Vector3] = []
		for i in 3:
			var paire := [mini(face[i], face[(i + 1) % 3]), maxi(face[i], face[(i + 1) % 3])]
			if not milieux.has(paire):
				var ecart := Vector3(hasard.randf_range(-1, 1), hasard.randf_range(-1, 1), hasard.randf_range(-1, 1)) * 0.14
				milieux[paire] = ((sommets[paire[0]] + sommets[paire[1]]) / 2.0 + ecart).normalized()
			m.append(milieux[paire])
		_plaque(outil, [sommets[face[0]], m[0], m[2]], hasard.randf())
		_plaque(outil, [m[0], sommets[face[1]], m[1]], hasard.randf())
		_plaque(outil, [m[2], m[1], sommets[face[2]]], hasard.randf())
		_plaque(outil, [m[0], m[1], m[2]], hasard.randf())
	outil.generate_normals()
	return outil.commit()


static func _plaque(outil: SurfaceTool, coins: Array, hasard: float) -> void:
	var centre: Vector3 = (coins[0] + coins[1] + coins[2]) / 3.0
	var bords := [Vector2(0.0, 0.0), Vector2(1.0, 0.0), Vector2(0.0, 1.0)]
	for i in 3:
		var coin: Vector3 = centre.lerp(coins[i], 0.93)
		outil.set_color(Color((centre.x + 1.0) / 2.0, (centre.y + 1.0) / 2.0, (centre.z + 1.0) / 2.0, hasard))
		outil.set_uv(bords[i])
		outil.set_uv2(Vector2(coin.x + coin.z, coin.y) * 0.5)
		outil.add_vertex(coin)


static func _sommets() -> Array[Vector3]:
	var or_ := (1.0 + sqrt(5.0)) / 2.0
	var points: Array[Vector3] = []
	for p: Vector3 in [Vector3(-1, or_, 0), Vector3(1, or_, 0), Vector3(-1, -or_, 0), Vector3(1, -or_, 0),
			Vector3(0, -1, or_), Vector3(0, 1, or_), Vector3(0, -1, -or_), Vector3(0, 1, -or_),
			Vector3(or_, 0, -1), Vector3(or_, 0, 1), Vector3(-or_, 0, -1), Vector3(-or_, 0, 1)]:
		points.append(p.normalized())
	return points


# Vues de dehors, dans le sens des aiguilles d'une montre (Godot).
static func _faces() -> Array:
	return [[0, 5, 11], [0, 1, 5], [0, 7, 1], [0, 10, 7], [0, 11, 10], [1, 9, 5], [5, 4, 11], [11, 2, 10],
		[10, 6, 7], [7, 8, 1], [3, 4, 9], [3, 2, 4], [3, 6, 2], [3, 8, 6], [3, 9, 8], [4, 5, 9], [2, 11, 4],
		[6, 10, 2], [8, 7, 6], [9, 1, 8]]
