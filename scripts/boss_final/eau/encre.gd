extends Node3D
## =============================================================================
## encre.gd — L'encre du Kraken, et le plancton bleu qui s'allume
## =============================================================================
## Dans l'encre on ne voit plus rien : ni courants, ni oursins, ni Kraken. Tout ce
## qui remue l'eau (le joueur, ses tirs, ses sorts, le Kraken qui nage) laisse une
## traînée de plancton bleu, qui éclaire aussi les courants tout près d'elle.
##
## noircir() change l'ambiance posée sur la caméra ; la part de noir est « noir »
## (0 : eau claire, 1 : encre).

const GRAINS_MAX := 700
const LUEURS_MAX := 24   # le même nombre que dans reseau_courants.gd
const GRAIN := "shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, fog_disabled;
uniform float maintenant = 0.0;
varying float force;
void vertex() {
	// INSTANCE_CUSTOM : naissance, durée, taille.
	float age = (maintenant - INSTANCE_CUSTOM.x) / max(INSTANCE_CUSTOM.y, 0.01);
	force = (age < 0.0 || age > 1.0) ? 0.0 : 1.0 - age * age;
	VERTEX *= INSTANCE_CUSTOM.z * step(0.001, force);
	VERTEX += sin(maintenant * 1.3 + INSTANCE_CUSTOM.x * 40.0) * 0.12;
}
void fragment() {
	ALBEDO = vec3(0.15, 0.55, 1.0) * (0.4 + force);
	ALPHA = force;
}"

var reglages: Dictionary
var noir := 0.0
var ambiance: Environment

var _temps := 0.0
var _voulu := 0.0
var _eclair := 0.0
var _grains: MultiMesh
var _matiere: ShaderMaterial
var _prochain := 0
var _lueurs: Array = []       # [position (locale), naissance, durée]
var _nuage: MeshInstance3D
var _semis := {}              # nœud suivi -> dernière position semée


func preparer(valeurs: Dictionary, l_ambiance: Environment) -> void:
	reglages = valeurs
	ambiance = l_ambiance
	var bille := SphereMesh.new()
	bille.radius = 0.16
	bille.height = 0.32
	bille.radial_segments = 5
	bille.rings = 3
	_matiere = ShaderMaterial.new()
	_matiere.shader = Shader.new()
	_matiere.shader.code = GRAIN
	bille.material = _matiere
	_grains = MultiMesh.new()
	_grains.transform_format = MultiMesh.TRANSFORM_3D
	_grains.use_custom_data = true
	_grains.mesh = bille
	_grains.instance_count = GRAINS_MAX
	for i in GRAINS_MAX:
		_grains.set_instance_custom_data(i, Color(-1000.0, 1.0, 0.0, 0.0))
	var visuel := MultiMeshInstance3D.new()
	visuel.multimesh = _grains
	visuel.custom_aabb = AABB(Vector3.ONE * -90.0, Vector3.ONE * 180.0)
	visuel.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	visuel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(visuel)
	var boule := SphereMesh.new()
	boule.radius = 1.0
	boule.height = 2.0
	var encre := StandardMaterial3D.new()
	encre.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	encre.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	encre.albedo_color = Color(0.0, 0.0, 0.02, 0.8)
	encre.cull_mode = BaseMaterial3D.CULL_DISABLED
	boule.material = encre
	_nuage = MeshInstance3D.new()
	_nuage.mesh = boule
	_nuage.visible = false
	add_child(_nuage)


## L'encre sort du centre et gagne les bords en [param duree] secondes : c'est le
## temps qu'on a pour tout retenir. Ensuite, le noir.
func cracher(duree: float, depuis: Vector3, rayon: float) -> void:
	_nuage.visible = true
	_nuage.position = depuis
	_nuage.scale = Vector3.ONE * 2.0
	var grossit := create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	grossit.tween_property(_nuage, "scale", Vector3.ONE * rayon, duree).set_ease(Tween.EASE_IN)
	grossit.tween_callback(func() -> void:
		_nuage.visible = false
		noircir(1.0))


## Le tourbillon : de longues traînées noires filent vers [param point].
func aspirer(point: Vector3, rayon: float) -> void:
	var trait_noir := CylinderMesh.new()
	trait_noir.top_radius = 0.05
	trait_noir.bottom_radius = 0.5
	trait_noir.height = 9.0
	trait_noir.radial_segments = 5
	trait_noir.rings = 0
	var noir_encre := StandardMaterial3D.new()
	noir_encre.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	noir_encre.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	noir_encre.albedo_color = Color(0.01, 0.0, 0.04, 0.55)
	trait_noir.material = noir_encre
	var filets := CPUParticles3D.new()
	filets.mesh = trait_noir
	filets.amount = 90
	filets.lifetime = 2.2
	filets.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	filets.emission_ring_axis = Vector3.UP
	filets.emission_ring_radius = rayon * 0.8
	filets.emission_ring_inner_radius = rayon * 0.45
	filets.emission_ring_height = 30.0
	filets.gravity = Vector3.ZERO
	filets.radial_accel_min = -26.0
	filets.radial_accel_max = -20.0
	filets.particle_flag_align_y = true
	filets.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	filets.position = point + Vector3.UP * 28.0
	add_child(filets)


## Le tourbillon : de longues traînées noires filent vers [param point].
func aspirer(point: Vector3, rayon: float) -> void:
	var trait_noir := CylinderMesh.new()
	trait_noir.top_radius = 0.05
	trait_noir.bottom_radius = 0.5
	trait_noir.height = 9.0
	trait_noir.radial_segments = 5
	trait_noir.rings = 0
	var noir_encre := StandardMaterial3D.new()
	noir_encre.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	noir_encre.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	noir_encre.albedo_color = Color(0.01, 0.0, 0.04, 0.55)
	trait_noir.material = noir_encre
	var filets := CPUParticles3D.new()
	filets.mesh = trait_noir
	filets.amount = 90
	filets.lifetime = 2.2
	filets.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	filets.emission_ring_axis = Vector3.UP
	filets.emission_ring_radius = rayon * 0.8
	filets.emission_ring_inner_radius = rayon * 0.45
	filets.emission_ring_height = 30.0
	filets.gravity = Vector3.ZERO
	filets.radial_accel_min = -26.0
	filets.radial_accel_max = -20.0
	filets.particle_flag_align_y = true
	filets.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	filets.position = point + Vector3.UP * 28.0
	add_child(filets)


func noircir(part: float) -> void:
	_voulu = part


## La foudre : toute la boule se voit pendant [param duree] secondes.
func eclairer(duree: float) -> void:
	_eclair = duree


## Le plancton remué en [param ici] (repère de la boule), pendant [param duree] s.
func remuer(ici: Vector3, duree: float, grains := 2, large := 0.7) -> void:
	for n in grains:
		var ecart := Vector3(randf() - 0.5, randf() - 0.5, randf() - 0.5) * 2.0 * large
		_grains.set_instance_transform(_prochain, Transform3D(Basis.IDENTITY, ici + ecart))
		_grains.set_instance_custom_data(_prochain,
			Color(_temps, duree * randf_range(0.7, 1.0), randf_range(0.6, 1.4), 0.0))
		_prochain = (_prochain + 1) % GRAINS_MAX
	if _lueurs.is_empty() or _lueurs[-1][0].distance_to(ici) > 4.0:
		_lueurs.append([ici, _temps, duree])
		if _lueurs.size() > LUEURS_MAX:
			_lueurs.pop_front()


## Sème sur le passage de [param noeud], un grain tous les [param pas] mètres.
func suivre(noeud: Node3D, duree: float, pas := 1.6) -> void:
	var ici := to_local(noeud.global_position + Vector3.UP)
	if not _semis.has(noeud):
		_semis[noeud] = ici
	if ici.distance_to(_semis[noeud]) >= pas:
		_semis[noeud] = ici
		if ici.length() < 80.0:
			remuer(ici, duree)


## [param presence] : ce qu'on verrait des courants en eau claire (0 à 1).
func avancer(delta: float, reseau: Node3D, presence := 1.0) -> void:
	_temps += delta
	_matiere.set_shader_parameter("maintenant", _temps)
	if _eclair > 0.0:
		_eclair -= delta
		noir = 0.0
	else:
		noir = move_toward(noir, _voulu, delta / float(reglages["fondu_s"]))
	ambiance.fog_density = lerpf(float(reglages["brouillard_clair"]), float(reglages["brouillard_noir"]), noir)
	ambiance.fog_light_color = Color(0.05, 0.28, 0.42).lerp(Color(0.0, 0.004, 0.012), noir)
	ambiance.background_color = Color(0.03, 0.2, 0.33).lerp(Color(0.0, 0.002, 0.008), noir)
	ambiance.ambient_light_energy = lerpf(0.9, 0.05, noir)
	reseau.regler_presence((1.0 - noir) * presence)
	for noeud in _semis.keys():
		if not is_instance_valid(noeud):
			_semis.erase(noeud)
	if noir <= 0.0:
		reseau.eteindre()
		return
	for tir in get_tree().get_nodes_in_group("projectiles_joueur"):
		suivre(tir, float(reglages["trainee_sort_s"]), 1.0)
	_lueurs = _lueurs.filter(func(l: Array) -> bool: return _temps - l[1] < l[2])
	var places: Array = []
	for l in _lueurs:
		var ici := to_global(l[0])
		places.append(Vector4(ici.x, ici.y, ici.z, 1.0 - (_temps - l[1]) / l[2]))
	while places.size() < LUEURS_MAX:
		places.append(Vector4.ZERO)
	reseau.eclairer(places, float(reglages["eclaire_a_m"]))
