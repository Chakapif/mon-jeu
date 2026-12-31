extends Node3D
## =============================================================================
## ciel.gd — La nuit du siège : le ciel, la lune derrière l'armée, la pluie, les éclairs
## =============================================================================
## Change l'environnement et la lumière de la carte. La pluie est un MultiMesh de traits qui
## suit la caméra (pluie.gdshader) : un système de particules ne sait pas s'arrêter sous un
## toit dans les deux rendus du jeu, et il coûterait plus.

const CIEL := preload("res://scripts/grand_siege/ciel.gdshader")
const Dome := preload("res://scripts/dome_magique.gd")
const PLUIE := preload("res://scripts/grand_siege/pluie.gdshader")
const TRAITS := 11000
const LUNE := Vector3(-0.62, 0.50, -0.60)  # d'où elle éclaire
const COULEUR_LUNE := Color(0.60, 0.72, 0.95)
const FORCE_LUNE := 1.1
const AMBIANTE := Color(0.40, 0.50, 0.66)
const FORCE_AMBIANTE := 0.95
const BRUME := Color(0.13, 0.155, 0.19)
## La lune est derrière l'armée : sans cet appoint, tout ce qui regarde la cour serait noir.
const FORCE_APPOINT := 0.3
## Secondes entre deux éclairs lointains.
const ECLAIRS := Vector2(9.0, 21.0)

var bruit: Texture2D
## Combien l'image est éclaircie, la nuit puis à l'aube (nuit.json, « lumiere »).
var exposition := Vector2.ONE
var toits: Array[AABB] = []  # deux au plus
## Évènements sonores (nuit.json, « sons ») : la pluie en boucle, le tonnerre après l'éclair.
var son_pluie := ""
var son_tonnerre := ""

var _environnement: Environment
var _lune: DirectionalLight3D
var _appoint := DirectionalLight3D.new()
var _pluie := ShaderMaterial.new()
var _horloge := 0.0
var _prochain := 6.0
var _eclat := 0.0
var _jour := 0.0
var _pale := 0.0
var _soleil := 0.0
var _tarie := 0.0
var _pluie_entendue := -1.0


func _init() -> void:
	name = "Ciel"


func assombrir(monde: WorldEnvironment, soleil: DirectionalLight3D) -> void:
	_environnement = Environment.new()
	var e := _environnement
	var matiere := ShaderMaterial.new()
	matiere.shader = CIEL
	matiere.set_shader_parameter("bruit", bruit)
	matiere.set_shader_parameter("lune_ou", LUNE)
	e.sky = Sky.new()
	e.sky.sky_material = matiere
	e.sky.radiance_size = Sky.RADIANCE_SIZE_128
	e.background_mode = Environment.BG_SKY
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = AMBIANTE
	e.ambient_light_energy = FORCE_AMBIANTE
	e.tonemap_mode = Environment.TONE_MAPPER_ACES
	e.tonemap_white = 6.0
	e.tonemap_exposure = exposition.x
	e.glow_enabled = true
	e.glow_intensity = 0.55
	e.glow_bloom = 0.02
	e.glow_hdr_threshold = 0.9
	e.fog_enabled = true
	e.fog_light_color = BRUME
	e.fog_density = 0.0042
	e.fog_sky_affect = 0.25
	monde.environment = e
	_lune = soleil
	_lune.light_color = COULEUR_LUNE
	_lune.light_energy = FORCE_LUNE
	_lune.shadow_enabled = true
	_lune.directional_shadow_max_distance = 70.0
	_lune.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	_lune.look_at_from_position(LUNE * 100.0, Vector3.ZERO)
	_appoint.name = "Appoint"
	_appoint.light_color = COULEUR_LUNE
	_appoint.light_energy = FORCE_APPOINT
	_appoint.light_specular = 0.0
	_appoint.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	add_child(_appoint)
	_appoint.look_at_from_position(Vector3(0.45, 0.6, 0.7) * 100.0, Vector3.ZERO)
	_pleuvoir()


func _pleuvoir() -> void:
	_pluie.shader = PLUIE
	var hauts := Vector2.ZERO
	for i in mini(toits.size(), 2):
		var t := toits[i]
		_pluie.set_shader_parameter("toit_a" if i == 0 else "toit_b", Vector4(t.position.x, t.position.z, t.end.x, t.end.z))
		hauts[i] = t.end.y
	_pluie.set_shader_parameter("toits_y", hauts)
	var goutte := QuadMesh.new()
	goutte.size = Vector2(2.0, 1.0)
	goutte.material = _pluie
	var tas := MultiMesh.new()
	tas.transform_format = MultiMesh.TRANSFORM_3D
	tas.use_custom_data = true
	tas.mesh = goutte
	tas.instance_count = TRAITS
	var hasard := RandomNumberGenerator.new()
	hasard.seed = 5
	for i in TRAITS:
		tas.set_instance_transform(i, Transform3D.IDENTITY)
		tas.set_instance_custom_data(i, Color(hasard.randf(), hasard.randf(), hasard.randf(), hasard.randf()))
	tas.custom_aabb = AABB(Vector3(-500, -100, -500), Vector3(1000, 300, 1000))
	var vue := MultiMeshInstance3D.new()
	vue.name = "Pluie"
	vue.add_to_group(Dome.PAS_UN_OBSTACLE)
	vue.multimesh = tas
	vue.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(vue)


## Le jour se lève, [param part] de 0 à 1 : la pluie cesse, une lumière d'or entre dans la gorge.
func aube(part: float) -> void:
	if _environnement == null or part == _jour or part > 0.0 and part < 1.0 and part < _jour + 0.02:
		return  # par petits pas : le ciel se recalcule à chaque changement
	_jour = part
	palir(1.0 - part if part > 0.0 else 0.0)
	var e := _environnement
	e.tonemap_exposure = lerpf(exposition.x, exposition.y, part)
	e.fog_light_color = BRUME.lerp(Color(0.62, 0.45, 0.33), part)
	_eclairer()
	var ciel := e.sky.sky_material as ShaderMaterial
	ciel.set_shader_parameter("haut", Color(0.10, 0.13, 0.18).lerp(Color(0.30, 0.38, 0.50), part))
	ciel.set_shader_parameter("bas", Color(0.22, 0.27, 0.33).lerp(Color(0.98, 0.62, 0.36), part))
	_mouiller()


## L'aube approche, [param part] de 0 à 1 : l'est pâlit. Qui perd la nuit voit ce qu'il lui manquait.
func palir(part: float) -> void:
	part = snappedf(part, 0.05)  # le ciel se recalcule à chaque changement
	if part != _pale and _environnement != null:
		_pale = part
		_environnement.sky.sky_material.set_shader_parameter("pale", part)


# La lune s'éteint, puis le soleil, bas derrière la crête, borde d'or les pierres et couche les ombres
# vers la cour. Sans charge (_soleil à 0), le jour se lève comme avant.
func _eclairer() -> void:
	var e := _environnement
	var part := _jour
	e.ambient_light_color = AMBIANTE.lerp(Color(0.72, 0.64, 0.58), maxf(part, 0.75 * _soleil))
	e.ambient_light_energy = lerpf(FORCE_AMBIANTE, 0.8, part) * (1.0 - 0.4 * _soleil * (1.0 - part))
	_appoint.light_energy = lerpf(FORCE_APPOINT, 0.0, maxf(part, _soleil))
	if _soleil > 0.0:
		var monte := clampf((_soleil - 0.3) / 0.7, 0.0, 1.0)
		_lune.light_color = COULEUR_LUNE if monte == 0.0 else Color(1.0, 0.64, 0.34).lerp(Color(1.0, 0.74, 0.48), part)
		_lune.light_energy = FORCE_LUNE * (1.0 - _soleil / 0.3) if monte == 0.0 else lerpf(0.0, lerpf(2.4, 1.5, part), monte)
		_lune.directional_shadow_max_distance = 70.0 if monte == 0.0 else 130.0
		_lune.look_at_from_position((LUNE if monte == 0.0 else Vector3(0.625, lerpf(0.20, 0.34, part), -0.752)) * 100.0, Vector3.ZERO)
		return
	_lune.directional_shadow_max_distance = 70.0
	_lune.light_color = COULEUR_LUNE.lerp(Color(1.0, 0.74, 0.48), part)
	_lune.light_energy = FORCE_LUNE * (1.0 - part) if part < 0.4 else lerpf(FORCE_LUNE * 0.6, 1.5, (part - 0.4) / 0.6)
	if part == 0.0:
		_lune.look_at_from_position(LUNE * 100.0, Vector3.ZERO)
	elif part >= 0.4:
		_lune.look_at_from_position(Vector3(0.58, lerpf(0.12, 0.34, part), -0.69) * 100.0, Vector3.ZERO)


## La pluie s'arrête avant le jour, [param part] de 0 à 1.
func tarir(part: float) -> void:
	_tarie = part
	_mouiller()


func _mouiller() -> void:
	_pluie.set_shader_parameter("force", _force_de_la_pluie())


func _force_de_la_pluie() -> float:
	return minf(clampf(1.0 - _jour * 1.6, 0.0, 1.0), 1.0 - _tarie)


# La pluie s'entend autant qu'elle se voit ; elle se tait quand on quitte la nuit. Regardé à
# chaque image : la couche des sons provisoires peut arriver après le ciel.
func _bruit_de_pluie(force: float) -> void:
	var sons := get_node_or_null("/root/Sons")
	if son_pluie != "" and sons != null and sons.evenements.has(son_pluie):
		sons.regler_boucle(son_pluie, force)
		if (force > 0.0) != (_pluie_entendue > 0.0) or _pluie_entendue < 0.0:
			get_node("/root/Debug").noter("sons", "pluie du siège : %s (%s, force %.2f)" % [
				"on l'entend" if force > 0.0 else "elle se tait", son_pluie, force])
		_pluie_entendue = force


func _exit_tree() -> void:
	_bruit_de_pluie(0.0)


## Le soleil perce derrière la crête, [param part] de 0 à 1.
func percer(part: float) -> void:
	part = snappedf(part, 0.04)  # le ciel se recalcule à chaque changement
	if part != _soleil and _environnement != null:
		_soleil = part
		_environnement.sky.sky_material.set_shader_parameter("soleil", part)
		# La brume monte du sol mouillé et prend la lumière.
		_environnement.fog_height = 6.0
		_environnement.fog_height_density = 0.055 * part
		_eclairer()


## Un éclair au loin : le ciel et la lune blanchissent, deux fois de suite.
func eclair() -> void:
	_eclat = 1.0
	var sons := get_node_or_null("/root/Sons")
	if son_tonnerre != "" and sons != null and sons.evenements.has(son_tonnerre) and is_inside_tree():
		# L'orage est loin : le tonnerre arrive après la lumière.
		get_tree().create_timer(randf_range(0.8, 2.5)).timeout.connect(func() -> void: sons.jouer(son_tonnerre))


func _process(delta: float) -> void:
	_horloge += delta
	_pluie.set_shader_parameter("horloge", _horloge)
	if _force_de_la_pluie() != _pluie_entendue:
		_bruit_de_pluie(_force_de_la_pluie())
	_prochain -= delta
	if _prochain <= 0.0 and _jour == 0.0:
		_prochain = randf_range(ECLAIRS.x, ECLAIRS.y)
		eclair()
	if _eclat > 0.0 and _environnement != null:
		_eclat = maxf(_eclat - delta * 1.7, 0.0)
		var f := _eclat * _eclat * (0.55 + 0.45 * signf(sin(_eclat * 23.0)))
		_environnement.background_energy_multiplier = 1.0 + 2.6 * f
		_lune.light_energy = FORCE_LUNE * (1.0 + 1.8 * f)
