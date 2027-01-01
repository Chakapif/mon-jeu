extends SubViewportContainer
## =============================================================================
## plateau.gd — Un modèle sur un socle, cadré tout seul, qui tourne ; la souris le guide
## =============================================================================
## Son propre petit monde (SubViewport.own_world_3d) : ni la carte, ni sa lumière. Chaque modèle est
## ramené à la même taille à l'écran, d'une pièce de monnaie à un château. Un seul à la fois.

const TAILLE := 2.0          # m : la plus grande mesure du modèle, une fois ramené
const OUVERTURE := 32.0      # degrés, de haut en bas
const HAUTEUR := 0.2         # rad : la vue de départ, un peu au-dessus
const SOURIS := 0.008        # rad par point
const POINTS_LUS := 1500     # au plus par morceau, pour mesurer un corps qui bouge
const REPOS := ["idle", "attente", "repos"]

var tour_s := 14.0           # pour un tour complet
var modele: Node3D

var _pivot := Node3D.new()
var _camera := Camera3D.new()
var _vue := SubViewport.new()
var _boite := AABB()
var _hauteur := HAUTEUR
var _zoom := 1.0
var _tenu := false
var _a_remesurer := false
var _images := 0
var _guide := false          # la souris l'a pris : il ne tourne plus seul


func _init() -> void:
	stretch = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF  # tout bouge à chaque image
	mouse_filter = Control.MOUSE_FILTER_STOP
	_vue.own_world_3d = true
	_vue.msaa_3d = Viewport.MSAA_2X
	_vue.handle_input_locally = false
	add_child(_vue)
	_vue.add_child(_pivot)
	_camera.fov = OUVERTURE
	_camera.near = 0.02
	_camera.far = 60.0
	_vue.add_child(_camera)
	_eclairer()
	var socle := MeshInstance3D.new()
	var disque := CylinderMesh.new()
	disque.top_radius = TAILLE * 0.62
	disque.bottom_radius = TAILLE * 0.66
	disque.height = 0.08
	socle.mesh = disque
	socle.position.y = -0.041
	var pierre := StandardMaterial3D.new()
	pierre.albedo_color = Color("#3a3632")
	pierre.roughness = 0.95
	socle.material_override = pierre
	_vue.add_child(socle)


func _eclairer() -> void:
	var soleil := DirectionalLight3D.new()
	soleil.rotation_degrees = Vector3(-42.0, 35.0, 0.0)
	soleil.light_color = Color("#fff1dc")
	soleil.light_energy = 1.15
	soleil.shadow_enabled = true
	soleil.directional_shadow_max_distance = 14.0
	_vue.add_child(soleil)
	var ciel := ProceduralSkyMaterial.new()
	ciel.sky_top_color = Color("#5f7f9f")
	ciel.sky_horizon_color = Color("#b9c2c6")
	ciel.ground_bottom_color = Color("#2b2723")
	ciel.ground_horizon_color = Color("#8a8a86")
	var air := Environment.new()
	air.sky = Sky.new()
	air.sky.sky_material = ciel
	air.background_mode = Environment.BG_COLOR   # le ciel éclaire et se reflète, on ne le voit pas
	air.background_color = Color("#211e1b")
	air.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	air.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	air.ambient_light_energy = 0.8
	air.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var monde := WorldEnvironment.new()
	monde.environment = air
	_vue.add_child(monde)


## Prend le modèle et le cadre. Faux s'il n'a rien à montrer : il est alors libéré.
func poser(venu: Node3D) -> bool:
	vider()
	modele = venu
	_pivot.add_child(modele)
	_hauteur = HAUTEUR
	_zoom = 1.0
	_guide = false
	if not _cadrer():
		vider()
		return false
	# Son geste ne prend qu'à l'image suivante : on ne le montre, et on ne le mesure pour de bon, qu'après.
	_a_remesurer = _faire_son_geste()
	_pivot.visible = not _a_remesurer
	return true


func _cadrer() -> bool:
	var tour := _pivot.rotation
	_pivot.transform = Transform3D.IDENTITY
	_boite = mesurer(modele)
	var grand := maxf(_boite.size.y, Vector2(_boite.size.x, _boite.size.z).length())
	if grand <= 0.0 or not is_finite(grand):
		return false
	modele.global_position -= Vector3(_boite.get_center().x, _boite.position.y, _boite.get_center().z)
	_pivot.scale = Vector3.ONE * TAILLE / grand
	_pivot.rotation = tour
	_placer_la_camera()
	return true


## Le modèle s'en va, avec ses images si le jeu ne s'en sert pas.
func vider() -> void:
	if is_instance_valid(modele):
		modele.free()
	modele = null
	_a_remesurer = false
	_images = 0
	_pivot.transform = Transform3D.IDENTITY
	_pivot.visible = true


# Sa pose de repos, en boucle, sans changer l'animation : le jeu peut avoir la même en mémoire. Faux s'il n'en a pas.
func _faire_son_geste() -> bool:
	var bouge := false
	for lecteur: AnimationPlayer in modele.find_children("*", "AnimationPlayer", true, false):
		var gestes := Array(lecteur.get_animation_list()).filter(func(nom: String) -> bool: return nom != "RESET")
		if gestes.is_empty():
			continue
		var voulu: String = gestes[0]
		for nom: String in gestes:
			if REPOS.any(func(mot: String) -> bool: return mot in nom.to_lower()):
				voulu = nom
				break
		lecteur.animation_finished.connect(func(_nom: StringName) -> void: lecteur.play(voulu))
		lecteur.play(voulu)
		bouge = true
	return bouge


func _process(delta: float) -> void:
	if modele == null:
		return
	if _a_remesurer:
		_images += 1
		if _images < 2:
			return
		_images = 0
		_a_remesurer = false
		_pivot.visible = true
		_cadrer()
	if not _guide:
		_pivot.rotation.y += TAU / tour_s * delta
	_placer_la_camera()


# Tout le modèle tient dans l'image, quel que soit son tour et la forme de la fenêtre.
func _placer_la_camera() -> void:
	var taille := _boite.size * _pivot.scale.x
	var large := Vector2(taille.x, taille.z).length() / 2.0
	var demi := deg_to_rad(OUVERTURE) / 2.0
	var cote := atan(tan(demi) * size.x / maxf(size.y, 1.0))
	var recul := (maxf(taille.y / 2.0 / tan(demi), large / tan(cote)) + large) * 1.1 * _zoom
	var centre := Vector3.UP * taille.y / 2.0
	_camera.position = centre + Vector3(0.0, sin(_hauteur), cos(_hauteur)) * recul
	_camera.basis = Basis.looking_at(centre - _camera.position)


func _gui_input(evenement: InputEvent) -> void:
	var bouton := evenement as InputEventMouseButton
	var geste := evenement as InputEventMouseMotion
	if bouton != null:
		if bouton.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
			_tenu = bouton.pressed
		elif bouton.pressed and bouton.button_index == MOUSE_BUTTON_WHEEL_UP:
			_zoom = maxf(_zoom / 1.12, 0.35)
		elif bouton.pressed and bouton.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_zoom = minf(_zoom * 1.12, 2.5)
		accept_event()
	elif geste != null and _tenu:
		_guide = true
		_pivot.rotation.y += geste.relative.x * SOURIS
		_hauteur = clampf(_hauteur + geste.relative.y * SOURIS, -0.1, 1.45)
		accept_event()


# --- Mesurer -------------------------------------------------------------------------------------

## La place que prend ce qu'on voit, dans le monde. Un corps à squelette se mesure dans sa pose : sa maille
## seule peut être dans une autre unité.
static func mesurer(racine: Node3D) -> AABB:
	var boite := AABB()
	var vide := true
	var mailles := racine.find_children("*", "MeshInstance3D", true, false)
	if racine is MeshInstance3D:
		mailles.append(racine)
	for maille: MeshInstance3D in mailles:
		if maille.mesh == null or maille.mesh.get_surface_count() == 0 or not _se_voit(maille, racine):
			continue
		var squelette := maille.get_node_or_null(maille.skeleton) as Skeleton3D
		var sienne := _dans_sa_pose(maille, squelette) if maille.skin != null and squelette != null \
			else maille.global_transform * maille.mesh.get_aabb()
		boite = sienne if vide else boite.merge(sienne)
		vide = false
	return boite


# Visible lui-même, sans regarder au-dessus de [param racine] : le socle le cache le temps de le mesurer.
static func _se_voit(maille: Node3D, racine: Node3D) -> bool:
	var n: Node = maille
	while n != null:
		if n is Node3D and not n.visible:
			return false
		if n == racine:
			return true
		n = n.get_parent()
	return true


static func _dans_sa_pose(maille: MeshInstance3D, squelette: Skeleton3D) -> AABB:
	var poses: Array[Transform3D] = []
	for i in maille.skin.get_bind_count():
		var os := maille.skin.get_bind_bone(i)
		if os < 0:
			os = squelette.find_bone(maille.skin.get_bind_name(i))
		poses.append(maille.global_transform * (squelette.get_bone_global_pose(os) * maille.skin.get_bind_pose(i) if os >= 0 else Transform3D.IDENTITY))
	var boite := AABB()
	var vide := true
	for s in maille.mesh.get_surface_count():
		var tout := maille.mesh.surface_get_arrays(s)
		var points: PackedVector3Array = tout[Mesh.ARRAY_VERTEX]
		var liens = tout[Mesh.ARRAY_BONES]
		var poids = tout[Mesh.ARRAY_WEIGHTS]
		var par: int = liens.size() / points.size() if liens != null and not points.is_empty() else 0
		for i in range(0, points.size(), maxi(points.size() / POINTS_LUS, 1)):
			var fort := 0
			for k in range(1, par):
				if poids[i * par + k] > poids[i * par + fort]:
					fort = k
			var point: Vector3 = (poses[liens[i * par + fort]] if par > 0 and liens[i * par + fort] < poses.size() else maille.global_transform) * points[i]
			boite = AABB(point, Vector3.ZERO) if vide else boite.expand(point)
			vide = false
	return boite
