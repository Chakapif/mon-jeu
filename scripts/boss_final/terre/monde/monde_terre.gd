extends Node3D
## =============================================================================
## monde_terre.gd — Le désert où vit le Ver : dunes, ciel, lumière, vent
## =============================================================================
## Ce qu'on voit seulement : aucune collision, aucune règle. plateforme_terre.gd dit où en
## est le combat : au_sol(), sur_le_dos(), dans_le_ventre(), rendre(). L'arène reste plate et
## ronde ; les dunes commencent après son bord, là où le mur arrête les héros.
## Sur le dos, le Ver tourne en rond sans avancer : c'est tout le désert qui tourne autour.
##
## Réglages, avec deux versions (« tempete », « nuit ») : bdd/data/boss_final/monde_terre.json.
## Images et dunes : outils/monde_terre/terrain.py.

const Ciel := preload("res://scripts/boss_final/commun/ciel_de_plateforme.gd")
const Ambiance := preload("res://scripts/ambiance.gd")
const Traces := preload("res://scripts/boss_final/terre/monde/traces.gd")
const Trou := preload("res://scripts/boss_final/terre/monde/trou.gd")
const DOSSIER := "res://assets/boss_final/terre/"
const DUNES := preload("res://assets/boss_final/terre/dunes.glb")
const BUTTES := preload("res://assets/boss_final/terre/buttes.glb")
const BRUIT := preload("res://assets/boss_final/monde/bruit.webp")
const SABLE := preload("res://scripts/boss_final/terre/monde/sable.gdshader")
const VOILE := preload("res://scripts/boss_final/terre/monde/voile.gdshader")
const COUPOLE := preload("res://scripts/boss_final/terre/monde/ciel.gdshader")
const LOINTAIN := preload("res://scripts/boss_final/terre/monde/lointain.gdshader")
const TROUS := 8  # comme dans sable.gdshader
const GRIS_DU_GRAIN := 0.244  # moyenne de sable_grain.webp, en lumière linéaire

static var _simple: StandardMaterial3D

var astre: DirectionalLight3D
var traces: Node3D

var _r: Dictionary = ReglagesBossFinal.lire("monde_terre")
var _v: Dictionary = version()
var _environnement: Environment
var _ciel: Node
var _coupole: MeshInstance3D
var _tournant: Node3D       # ce qui défile quand le Ver nage : dunes, ruines, embruns
var _terrain: MeshInstance3D
var _sable: ShaderMaterial
var _gres: ShaderMaterial
var _lointaine := {}        # matière d'une ruine -> la même, vue de loin
var _habits_lointains: Array[ShaderMaterial] = []
var _nappes: MultiMeshInstance3D
var _mer: MeshInstance3D    # la mer de sable où il nage
var _tour := 0.0            # radians par seconde
var _trous: Array = []      # ceux qui s'ouvrent, sont ouverts ou se comblent


## La version choisie dans les données.
static func version() -> Dictionary:
	var tout: Dictionary = ReglagesBossFinal.lire("monde_terre")
	return tout["versions"][tout["version"]]


## La couleur moyenne du sable, pour ce qui en vole ou en sort (annonces, poussière).
static func couleur_du_sable() -> Color:
	var fiche: Dictionary = version()["sable"]
	return Color(str(fiche["sombre"])).lerp(Color(str(fiche["clair"])), 0.55)


## Le même sable pour ce qui bouge ou s'efface devant la caméra (fondu_arbres.gd) : une
## matière ordinaire de Godot, posée dans le monde.
static func sable_simple() -> StandardMaterial3D:
	if _simple == null:
		_simple = StandardMaterial3D.new()
		_simple.albedo_texture = load(DOSSIER + "sable_grain.webp")
		# L'image est un gris moyen : on le retire, pour retomber sur la couleur du sol.
		var voulue := couleur_du_sable().srgb_to_linear() / GRIS_DU_GRAIN
		voulue.a = 1.0
		_simple.albedo_color = voulue.linear_to_srgb()
		_simple.normal_enabled = true
		_simple.normal_texture = load(DOSSIER + "sable_meuble.webp")
		_simple.normal_scale = 2.0
		_simple.roughness = 1.0
		_simple.metallic_specular = 0.0
		_simple.uv1_triplanar = true
		_simple.uv1_world_triplanar = true
		_simple.uv1_scale = Vector3.ONE * 0.38
	return _simple


## Le sable pris au pied d'une ruine devient le nôtre. À appeler avant fondu_arbres.gd.
static func ensabler(ruine: Node3D) -> void:
	for morceau: MeshInstance3D in ruine.find_children("*", "MeshInstance3D", true, false):
		for i in morceau.mesh.get_surface_count():
			if str(morceau.mesh.surface_get_material(i).resource_name) == "sable":
				morceau.set_surface_override_material(i, sable_simple())


## Une bosse de sable poussé d'en dessous : raide au milieu, le bord couché sur le sol.
static func bosse(rayon: float, haut: float) -> ArrayMesh:
	var bruit := FastNoiseLite.new()
	bruit.seed = 3
	bruit.frequency = 0.55
	bruit.fractal_octaves = 3
	var outil := SurfaceTool.new()
	outil.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tours := 14
	var cotes := 36
	for i in tours + 1:
		var part := float(i) / tours
		for j in cotes + 1:
			var angle := float(j % cotes) / cotes * TAU
			var r := rayon * 1.4 * part * (1.0 + 0.10 * bruit.get_noise_2d(sin(angle) * 2.0, cos(angle) * 2.0) * part)
			var ici := Vector3(sin(angle) * r, 0.0, cos(angle) * r)
			var y := pow(0.5 + 0.5 * cos(minf(part, 1.0) * PI), 0.65) * haut * 0.94
			y += (0.30 * bruit.get_noise_2d(ici.x * 1.3, ici.z * 1.3) + 0.10 * bruit.get_noise_2d(ici.x * 4.0, ici.z * 4.0)) * haut * (1.0 - part)
			outil.set_smooth_group(0)
			outil.add_vertex(ici + Vector3.UP * (y - 0.05 * part))
	for i in tours:
		for j in cotes:
			var a := i * (cotes + 1) + j
			var b := a + cotes + 1
			for k: int in [a, a + 1, b, a + 1, b + 1, b]:
				outil.add_index(k)
	outil.generate_normals()
	return outil.commit()


func _ready() -> void:
	_ciel = Ciel.new()
	add_child(_ciel)
	_poser_l_astre()
	_poser_la_coupole()
	_tournant = Node3D.new()
	add_child(_tournant)
	_poser_les_dunes()
	_poser_les_lointains()
	_nappes = _creer_les_nappes()
	add_child(_nappes)
	traces = Traces.new()
	traces.vers_astre = _vers_l_astre()
	add_child(traces)
	visible = false


# --- Où en est le combat ------------------------------------------------------------

func au_sol(joueurs: Array) -> void:
	_montrer(joueurs, _v["brume"])
	_tour = 0.0
	_tournant.rotation.y = 0.0
	_tournant.position.y = 0.0
	if _mer != null:
		_mer.visible = false
	_nappes.position.y = 0.0
	traces.suivre(joueurs)


## [param allure] : mètres par seconde qui filent sous le Ver ; [param rayon] : celui de
## sa ronde ; [param hauteur] : où est le sable sous lui.
func sur_le_dos(joueurs: Array, allure: float, rayon: float, hauteur: float) -> void:
	_montrer(joueurs, _v["brume_du_dos"])
	if _mer == null:
		_mer = _creer_la_mer(rayon)
		_tournant.add_child(_mer)
	_mer.visible = true
	# La mer de sable recouvre l'arène ; les dunes en sortent plus loin.
	_mer.position.y = hauteur + float(_r["mer"]["dunes_baissees_m"])
	_tournant.position.y = -float(_r["mer"]["dunes_baissees_m"])
	_nappes.position.y = hauteur
	_tour = -allure / rayon
	traces.suivre([])


## Le ventre a sa propre nuit : le monde s'en va.
func dans_le_ventre() -> void:
	rendre()


func rendre() -> void:
	visible = false
	traces.suivre([])
	_ciel.rendre()


func _process(delta: float) -> void:
	if not visible:
		return
	if _tour != 0.0:
		_tournant.rotation.y = wrapf(_tournant.rotation.y + _tour * delta, 0.0, TAU)
	if not _trous.is_empty():
		_percer_le_sol()


## Un trou s'ouvre en [param centre] (monde). Rend le nœud : combler() le referme.
func creuser(centre: Vector3, rayon: float) -> Node3D:
	_percer_le_sol()  # oublie ceux qui ont fini de se combler
	if _trous.size() == TROUS:
		var presque: Array = _trous.filter(func(t) -> bool: return t.se_comble)
		var parti: Node3D = presque[0] if not presque.is_empty() else _trous[0]
		_trous.erase(parti)
		parti.queue_free()
	var trou := Trou.new()
	add_child(trou)
	trou.global_position = Vector3(centre.x, global_position.y, centre.z)
	trou.creuser(self, rayon)
	_trous.append(trou)
	_percer_le_sol()
	return trou


func _percer_le_sol() -> void:
	_trous = _trous.filter(func(t) -> bool: return is_instance_valid(t) and not t.is_queued_for_deletion())
	var places := PackedVector4Array()
	for trou in _trous:
		places.append(Vector4(trou.position.x, trou.position.z, trou.rayon, trou.ouvert))
	_sable.set_shader_parameter("nombre_trous", places.size())
	places.resize(TROUS)
	_sable.set_shader_parameter("trous", places)


# --- Ciel et lumière ------------------------------------------------------------------

func _montrer(joueurs: Array, brume: Dictionary) -> void:
	visible = true
	for trou in _trous:  # un sable lisse à chaque changement d'endroit
		if is_instance_valid(trou):
			trou.queue_free()
	_percer_le_sol()
	if _environnement == null:
		_environnement = _creer_l_environnement()
	_environnement.fog_depth_begin = float(brume["debut_m"])
	_environnement.fog_depth_end = float(brume["fin_m"])
	_environnement.fog_depth_curve = float(brume["courbe"])
	_environnement.fog_density = float(brume["opacite"])
	for habit in _habits_lointains:
		habit.set_shader_parameter("portee_m", float(brume["portee_lointains_m"]))
	_ciel.poser(joueurs, _environnement, astre, float(_r["vue_m"]))


# Celui de la carte, pour garder ses réglages d'image, avec notre brume et nos couleurs.
func _creer_l_environnement() -> Environment:
	var carte := get_world_3d().environment
	var ici: Environment = carte.duplicate() if carte != null else Environment.new()
	ici.sky = null
	ici.background_mode = Environment.BG_COLOR
	ici.background_color = Color(str(_v["ciel"]["horizon"]))
	ici.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	ici.ambient_light_color = Color(str(_v["ambiante"]["couleur"]))
	ici.ambient_light_energy = float(_v["ambiante"]["energie"])
	ici.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	ici.fog_enabled = true
	ici.fog_mode = Environment.FOG_MODE_DEPTH
	ici.fog_light_color = Color(str(_v["ciel"]["horizon"]))
	ici.fog_light_energy = 1.0
	ici.fog_sun_scatter = float(_v["brume"]["soleil"])
	ici.fog_sky_affect = 0.0
	return ici


func _vers_l_astre() -> Vector3:
	return Ambiance.direction(float(_v["astre"]["azimut_deg"]), float(_v["astre"]["hauteur_deg"]))


func _poser_l_astre() -> void:
	astre = DirectionalLight3D.new()
	astre.name = "Astre"
	astre.light_color = Color(str(_v["astre"]["couleur"]))
	astre.light_energy = float(_v["astre"]["energie"])
	astre.shadow_enabled = true
	astre.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	astre.directional_shadow_max_distance = 80.0
	astre.directional_shadow_split_1 = 0.28
	astre.shadow_blur = 1.4
	astre.shadow_normal_bias = 0.6
	astre.shadow_bias = 0.05
	add_child(astre)
	astre.basis = Basis.looking_at(-_vers_l_astre())


func _poser_la_coupole() -> void:
	var habit := ShaderMaterial.new()
	habit.shader = COUPOLE
	_regler_le_ciel(habit)
	var forme := SphereMesh.new()
	forme.radius = float(_r["vue_m"]) * 0.93
	forme.height = forme.radius * 2.0
	forme.radial_segments = 32
	forme.rings = 16
	_coupole = MeshInstance3D.new()
	_coupole.name = "Coupole"
	_coupole.mesh = forme
	_coupole.material_override = habit
	_coupole.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_coupole.extra_cull_margin = 16384.0  # elle suit la caméra dans son shader
	_coupole.sorting_offset = -10000.0    # derrière tout ce qui est transparent
	add_child(_coupole)


# Les réglages de ciel.gdshaderinc.
func _regler_le_ciel(habit: ShaderMaterial) -> void:
	var fiche: Dictionary = _v["ciel"]
	habit.set_shader_parameter("bruit", BRUIT)
	for nom: String in ["haut", "horizon", "nuage", "mur", "mur_clair", "astre"]:
		habit.set_shader_parameter(nom, Color(str(fiche[nom])))
	for nom: String in ["astre_force", "astre_deg", "astre_flou", "halo", "couvert", "force_etoiles", "mur_haut", "mur_large"]:
		habit.set_shader_parameter(nom, float(fiche[nom]))
	if float(fiche["force_etoiles"]) > 0.0:
		habit.set_shader_parameter("etoiles", load("res://assets/ciel/etoiles.webp"))
	habit.set_shader_parameter("vers_astre", _vers_l_astre())
	habit.set_shader_parameter("vers_mur", Ambiance.direction(float(fiche["mur_azimut_deg"]), 0.0))


# --- Le sable ---------------------------------------------------------------------------

func _habit_de_sable(dunes_m: float) -> ShaderMaterial:
	var habit := ShaderMaterial.new()
	habit.shader = SABLE
	habit.set_shader_parameter("bruit", BRUIT)
	for nom: String in ["grain", "rides", "meuble"]:
		habit.set_shader_parameter(nom, load(DOSSIER + "sable_" + nom + ".webp"))
	habit.set_shader_parameter("dunes", load(DOSSIER + "dunes_relief.webp"))
	habit.set_shader_parameter("dunes_m", dunes_m)
	for nom: String in ["clair", "sombre", "poussiere"]:
		habit.set_shader_parameter(nom, Color(str(_v["sable"][nom])))
	habit.set_shader_parameter("relief", float(_v["sable"]["relief"]))
	habit.set_shader_parameter("vent_rad", deg_to_rad(float(_r["vent"]["deg"])))
	habit.set_shader_parameter("vent_force", float(_v["vent"]["force"]))
	habit.set_shader_parameter("vent_allure", float(_v["vent"]["allure_m_s"]))
	return habit


func _poser_les_dunes() -> void:
	var modele := DUNES.instantiate()
	_terrain = modele.get_node("terrain")
	var crete: MeshInstance3D = modele.get_node("embruns")
	_sable = _habit_de_sable(600.0)
	_terrain.material_override = _sable
	_terrain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF  # son ombre est dans sa pente
	crete.material_override = _voile(float(_v["vent"]["embruns"]), true)
	crete.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for morceau: MeshInstance3D in [_terrain, crete]:
		morceau.owner = null
		morceau.reparent(_tournant, false)
	modele.free()


func _voile(opacite: float, crete := false) -> ShaderMaterial:
	var habit := ShaderMaterial.new()
	habit.shader = VOILE
	var angle := deg_to_rad(float(_r["vent"]["deg"]))
	habit.set_shader_parameter("bruit", BRUIT)
	habit.set_shader_parameter("teinte", Color(str(_v["sable"]["envol"])))
	habit.set_shader_parameter("opacite", opacite)
	habit.set_shader_parameter("crete", crete)
	habit.set_shader_parameter("vent", Vector2(cos(angle), sin(angle)))
	habit.set_shader_parameter("allure", float(_v["vent"]["allure_m_s"]))
	return habit


# Les nappes qui filent au ras du sol : presque rien près du héros, pour ne pas voiler le
# bord d'une annonce.
func _creer_les_nappes() -> MultiMeshInstance3D:
	var carre := QuadMesh.new()
	carre.size = Vector2.ONE
	var lot := MultiMesh.new()
	lot.transform_format = MultiMesh.TRANSFORM_3D
	lot.use_custom_data = true
	lot.mesh = carre
	lot.instance_count = int(_v["vent"]["nappes"])
	var hasard := RandomNumberGenerator.new()
	hasard.seed = 5
	for i in lot.instance_count:
		lot.set_instance_transform(i, Transform3D.IDENTITY)
		lot.set_instance_custom_data(i, Color(hasard.randf(), hasard.randf(), hasard.randf(), hasard.randf()))
	var noeud := MultiMeshInstance3D.new()
	noeud.name = "Nappes"
	noeud.multimesh = lot
	noeud.material_override = _voile(float(_v["vent"]["opacite"]))
	noeud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	noeud.custom_aabb = AABB(Vector3(-60, -2, -60), Vector3(120, 8, 120))
	return noeud


# La mer de sable du rodéo : des vagues basses, et deux talus que le Ver rejette de chaque
# côté de sa ronde. Son bord plonge sous les dunes.
func _creer_la_mer(rayon: float) -> MeshInstance3D:
	var bruit := FastNoiseLite.new()
	bruit.seed = 8
	bruit.frequency = 0.045
	bruit.fractal_octaves = 3
	var fin := rayon * float(_r["mer"]["jusqu_ou"])
	var tours := 44
	var cotes := 144
	var outil := SurfaceTool.new()
	outil.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in tours + 1:
		var r := fin * float(i) / tours
		for j in cotes + 1:
			var angle := float(j % cotes) / cotes * TAU
			var ici := Vector3(sin(angle) * r, 0.0, cos(angle) * r)
			var pres := absf(r - rayon)
			var haut := 1.1 * bruit.get_noise_2d(ici.x, ici.z) * smoothstep(4.0, 12.0, pres)
			haut += 0.8 * exp(-pow((pres - 7.0) / 1.9, 2.0)) * (0.8 + 0.7 * bruit.get_noise_2d(ici.x * 3.0, ici.z * 3.0))
			haut -= 7.0 * smoothstep(0.86, 1.0, r / fin)
			outil.add_vertex(ici + Vector3.UP * haut)
	for i in tours:
		for j in cotes:
			var a := i * (cotes + 1) + j
			var b := a + cotes + 1
			for k: int in [a, a + 1, b, a + 1, b + 1, b]:
				outil.add_index(k)
	outil.generate_normals()
	var noeud := MeshInstance3D.new()
	noeud.name = "Mer"
	noeud.mesh = outil.commit()
	noeud.material_override = _habit_de_sable(0.0)
	noeud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return noeud


# --- Au loin ----------------------------------------------------------------------------

# Des buttes de grès, et des ruines colossales à demi enfouies : elles donnent l'échelle.
func _poser_les_lointains() -> void:
	var Formes := load("res://scripts/boss_final/terre/formes_ver.gd")
	for fiche: Array in _r["lointains"]:
		var noeud: Node3D = _butte(fiche[0]) if str(fiche[0]).begins_with("Butte") else Formes.ruine("res://" + str(fiche[0]))
		var angle := deg_to_rad(float(fiche[1]))
		var loin := float(fiche[2])
		noeud.position = Vector3(sin(angle) * loin, float(fiche[4]), cos(angle) * loin)
		noeud.rotation_degrees = Vector3(float(fiche[5]), float(fiche[6]), float(fiche[7]))
		noeud.scale = Vector3.ONE * float(fiche[3])
		if not noeud is MeshInstance3D:
			_vieillir(noeud)
		else:
			(noeud as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_tournant.add_child(noeud)


func _butte(nom: String) -> Node3D:
	if _gres == null:
		_gres = _habit_lointain(load(DOSSIER + "gres.webp"), load(DOSSIER + "gres_relief.webp"), Color(str(_v["gres"])))
		_gres.set_shader_parameter("carreau_m", 18.0)  # un banc de grès fait des mètres
		_gres.set_shader_parameter("bancs", 1.0)
	var modele := BUTTES.instantiate()
	var butte: MeshInstance3D = modele.get_node(nom)
	modele.remove_child(butte)
	butte.owner = null
	modele.free()
	butte.material_override = _gres
	return butte


# La même pierre que les ruines de l'arène, mais vue de loin, à travers la poussière.
func _vieillir(ruine: Node3D) -> void:
	for morceau: MeshInstance3D in ruine.find_children("*", "MeshInstance3D", true, false):
		morceau.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for i in morceau.mesh.get_surface_count():
			var habit := morceau.get_active_material(i) as StandardMaterial3D
			if habit == null:
				continue
			if not _lointaine.has(habit):
				_lointaine[habit] = _habit_lointain(habit.albedo_texture, habit.normal_texture, habit.albedo_color.darkened(0.4))
				_lointaine[habit].set_shader_parameter("carreau_m", 0.0)
			morceau.set_surface_override_material(i, _lointaine[habit])


func _habit_lointain(couleur: Texture2D, relief: Texture2D, teinte: Color) -> ShaderMaterial:
	var habit := ShaderMaterial.new()
	habit.shader = LOINTAIN
	_regler_le_ciel(habit)
	habit.set_shader_parameter("astre_force", 0.0)  # le soleil lui-même ne se voit pas à travers
	habit.set_shader_parameter("force_etoiles", 0.0)
	habit.set_shader_parameter("couleur", couleur)
	habit.set_shader_parameter("relief", relief)
	habit.set_shader_parameter("teinte", teinte)
	habit.set_shader_parameter("soleil", Color(str(_v["astre"]["couleur"])))
	habit.set_shader_parameter("soleil_force", float(_v["astre"]["energie"]))
	habit.set_shader_parameter("ambiante", Color(str(_v["ambiante"]["couleur"])))
	habit.set_shader_parameter("ambiante_force", float(_v["ambiante"]["energie"]))
	_habits_lointains.append(habit)
	return habit
