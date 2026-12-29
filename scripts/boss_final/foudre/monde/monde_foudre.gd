extends Node3D
## =============================================================================
## monde_foudre.gd — Le ciel d'orage, le jour pâle, les pics et les éclairs lointains
## =============================================================================
## Ce qu'on voit seulement : aucune collision, aucune règle. plateforme.gd appelle
## montrer(), degager() quand le tonnerre chasse l'orage, et rendre().
## Un éclair lointain n'est jamais une attaque : il tombe à plus de 200 m, derrière les
## montagnes, et la lumière monte et descend sans à-coup (confort : au plus un toutes les
## quatre secondes). Réglages : bdd/data/boss_final/monde_foudre.json.

const Ciel := preload("res://scripts/boss_final/commun/ciel_de_plateforme.gd")
const Ambiance := preload("res://scripts/ambiance.gd")
const Formes := preload("res://scripts/boss_final/foudre/formes.gd")
const COUPOLE := preload("res://scripts/boss_final/foudre/monde/ciel_orage.gdshader")
const BRUIT := preload("res://assets/boss_final/monde/bruit.webp")
const IMAGES := "res://assets/boss_final/foudre/"
const ROCHERS := preload("res://assets/boss_final/foudre/rochers.glb")

var nuages: Node3D  # nuages.gd, posés par l'arène

var _r: Dictionary = ReglagesBossFinal.lire("monde_foudre")
var _ciel: Node
var _environnement: Environment
var _jour: DirectionalLight3D
var _lueur: DirectionalLight3D
var _habit: ShaderMaterial
var _trait: MeshInstance3D
var _hasard := RandomNumberGenerator.new()
var _attente := 3.0
var _ou := Vector3.FORWARD
var _passe := INF     # secondes depuis le début de l'éclair
var _force := 0.0


func _ready() -> void:
	_hasard.seed = 9
	_ciel = Ciel.new()
	add_child(_ciel)
	_jour = _lumiere(_r["jour"])
	_jour.shadow_enabled = true
	_jour.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	_jour.directional_shadow_max_distance = 70.0
	_jour.directional_shadow_split_1 = 0.3
	_jour.basis = Basis.looking_at(-Ambiance.direction(float(_r["jour"]["azimut_deg"]), float(_r["jour"]["hauteur_deg"])))
	_lueur = _lumiere(_r["eclairs"])
	_poser_la_coupole()
	_poser_les_montagnes()
	_trait = MeshInstance3D.new()
	_trait.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_trait.material_override = Formes.lumineuse(Color(str(_r["eclairs"]["couleur"])))
	_trait.material_override.disable_fog = true
	add_child(_trait)
	visible = false


## Le pic de roche qui porte une plateforme. [param nom] : une maille de rochers.glb.
static func pic(nom: String) -> MeshInstance3D:
	var modele := ROCHERS.instantiate()
	var rocher: MeshInstance3D = modele.get_node(nom)
	modele.remove_child(rocher)
	rocher.owner = null
	modele.free()
	var pierre := Formes.pierre(Formes.couleur("case"))
	pierre.set_shader_parameter("roche", load(IMAGES + "roche_noire.webp"))
	pierre.set_shader_parameter("relief", load(IMAGES + "roche_noire_relief.webp"))
	pierre.set_shader_parameter("carreau", 5.5)
	# Son image est plus claire que celle des pavés : même pierre, un ton plus sombre.
	var ton := Formes.couleur("pierre").srgb_to_linear() * 0.24
	pierre.set_shader_parameter("pierre", Color(ton, 1.0).linear_to_srgb())
	rocher.material_override = pierre
	rocher.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return rocher


## La couleur des nuages, pour ce qui en sort.
func brume() -> Color:
	return Color(str(_r["lambeaux"]["teinte"]))


func montrer(joueurs: Array) -> void:
	visible = true
	_habit.set_shader_parameter("centre", global_position)
	if _environnement == null:
		_environnement = _creer_l_environnement()
	_ciel.poser(joueurs, _environnement, _jour, float(_r["vue_m"]))


func rendre() -> void:
	visible = false
	_ciel.rendre()


## L'orage s'ouvre en [param duree] secondes : les étoiles, et le silence.
func degager(duree: float) -> void:
	_attente = INF
	create_tween().tween_method(func(part: float) -> void:
		_habit.set_shader_parameter("degage", part), 0.0, 1.0, duree * 1.5)


func _process(delta: float) -> void:
	if not visible:
		return
	_attente -= delta
	if _attente <= 0.0:
		_tonner()
	if _passe < 1.4:
		_passe += delta
		# Un coup, puis sa réplique plus faible.
		_force = maxf(_bosse(_passe, 0.05, 0.42), 0.55 * _bosse(_passe - 0.38, 0.10, 0.75))
		_trait.visible = _passe < 0.22
		_allumer(_force)


static func _bosse(t: float, monte: float, descend: float) -> float:
	return smoothstep(0.0, monte, t) * pow(1.0 - smoothstep(monte, monte + descend, t), 1.6)


func _tonner() -> void:
	var fiche: Dictionary = _r["eclairs"]
	_attente = _hasard.randf_range(float(fiche["toutes_les_s"][0]), float(fiche["toutes_les_s"][1]))
	_passe = 0.0
	var angle := _hasard.randf() * TAU
	_ou = Vector3(sin(angle), _hasard.randf_range(0.14, 0.34), cos(angle)).normalized()
	_lueur.basis = Basis.looking_at(-Vector3(_ou.x, 0.55, _ou.z).normalized())
	_dessiner(Vector3(sin(angle), 0.0, cos(angle)) * float(fiche["loin_m"]))


func _allumer(force: float) -> void:
	_habit.set_shader_parameter("eclair", Vector4(_ou.x, _ou.y, _ou.z, force))
	_lueur.light_energy = float(_r["eclairs"]["energie"]) * force
	if is_instance_valid(nuages):
		nuages.eclairer(_ou, force)


# Un trait brisé, du plafond jusque dans la mer de nuages, et deux ou trois branches.
func _dessiner(pied: Vector3) -> void:
	var outil := SurfaceTool.new()
	outil.begin(Mesh.PRIMITIVE_TRIANGLES)
	var haut := pied + Vector3(_hasard.randf_range(-30, 30), 110.0, _hasard.randf_range(-30, 30))
	var tronc := _brisure(haut, pied + Vector3.DOWN * 40.0, 26, 7.0)
	_ruban(outil, tronc, 0.55)
	for i in 3:
		var depart: Vector3 = tronc[_hasard.randi_range(5, 17)]
		var vers := depart + Vector3(_hasard.randf_range(-38, 38), _hasard.randf_range(-48, -22), _hasard.randf_range(-38, 38))
		_ruban(outil, _brisure(depart, vers, 11, 4.0), 0.26)
	_trait.mesh = outil.commit()


func _brisure(a: Vector3, b: Vector3, morceaux: int, ecart: float) -> PackedVector3Array:
	var points := PackedVector3Array()
	for i in morceaux + 1:
		var part := float(i) / morceaux
		var libre := sin(part * PI) * 0.6 + 0.4 if i > 0 else 0.0
		points.append(a.lerp(b, part) + Vector3(_hasard.randf_range(-1, 1), _hasard.randf_range(-0.3, 0.3), _hasard.randf_range(-1, 1)) * ecart * libre)
	return points


# De face depuis le sanctuaire, et de plus en plus fin.
func _ruban(outil: SurfaceTool, points: PackedVector3Array, demi: float) -> void:
	var fin := points.size() - 1
	for i in fin:
		var cote := (points[i + 1] - points[i]).cross(points[i]).normalized()
		var d1 := cote * demi * (1.0 - 0.8 * i / fin)
		var d2 := cote * demi * (1.0 - 0.8 * (i + 1) / fin)
		for point: Vector3 in [points[i] - d1, points[i] + d1, points[i + 1] + d2, points[i] - d1, points[i + 1] + d2, points[i + 1] - d2]:
			outil.add_vertex(point)


# --- Le ciel, la lumière, les montagnes --------------------------------------------------

func _lumiere(fiche: Dictionary) -> DirectionalLight3D:
	var lumiere := DirectionalLight3D.new()
	lumiere.light_color = Color(str(fiche["couleur"]))
	lumiere.light_energy = float(fiche["energie"]) if fiche.has("azimut_deg") else 0.0
	add_child(lumiere)
	return lumiere


func _creer_l_environnement() -> Environment:
	var carte := get_world_3d().environment
	var ici: Environment = carte.duplicate() if carte != null else Environment.new()
	var brume: Dictionary = _r["brume"]
	ici.sky = null
	ici.background_mode = Environment.BG_COLOR
	ici.background_color = Color(str(_r["ciel"]["horizon"]))
	ici.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	ici.ambient_light_color = Color(str(_r["ambiante"]["couleur"]))
	ici.ambient_light_energy = float(_r["ambiante"]["energie"])
	ici.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	ici.fog_enabled = true
	ici.fog_mode = Environment.FOG_MODE_DEPTH
	ici.fog_light_color = Color(str(_r["ciel"]["horizon"]))
	ici.fog_light_energy = 1.0
	ici.fog_sun_scatter = 0.0
	ici.fog_density = float(brume["opacite"])
	ici.fog_depth_begin = float(brume["debut_m"])
	ici.fog_depth_end = float(brume["fin_m"])
	ici.fog_depth_curve = float(brume["courbe"])
	ici.fog_sky_affect = 0.0
	return ici


func _poser_la_coupole() -> void:
	_habit = ShaderMaterial.new()
	_habit.shader = COUPOLE
	_habit.set_shader_parameter("bruit", BRUIT)
	_habit.set_shader_parameter("etoiles", load("res://assets/ciel/etoiles.webp"))
	for nom: String in ["sombre", "moyen", "clair", "horizon"]:
		_habit.set_shader_parameter(nom, Color(str(_r["ciel"][nom])))
	_habit.set_shader_parameter("lueur", Color(str(_r["eclairs"]["couleur"])))
	_habit.set_shader_parameter("haut_m", float(_r["ciel"]["plafond_m"]))
	var forme := SphereMesh.new()
	forme.radius = float(_r["vue_m"]) * 0.93
	forme.height = forme.radius * 2.0
	forme.radial_segments = 32
	forme.rings = 16
	var coupole := MeshInstance3D.new()
	coupole.name = "Coupole"
	coupole.mesh = forme
	coupole.material_override = _habit
	coupole.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	coupole.extra_cull_margin = 16384.0  # elle suit la caméra dans son shader
	add_child(coupole)


func _poser_les_montagnes() -> void:
	for fiche: Array in _r["montagnes"]:
		var noeud := pic(str(fiche[0]))
		var angle := deg_to_rad(float(fiche[1]))
		noeud.position = Vector3(sin(angle), 0.0, cos(angle)) * float(fiche[2])
		noeud.rotation.y = deg_to_rad(float(fiche[4]))
		noeud.scale = Vector3.ONE * float(fiche[3])
		if float(fiche[3]) != 1.0:  # son pied reste dans les nuages
			noeud.position.y = -36.0 * (1.0 - float(fiche[3])) - 4.0
		noeud.material_override.set_shader_parameter("carreau", 14.0)
		add_child(noeud)
