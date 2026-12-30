extends Node3D
## =============================================================================
## monde_foudre.gd — Le ciel d'orage, le jour pâle, les pics et les éclairs lointains
## =============================================================================
## Ce qu'on voit seulement : aucune collision, aucune règle. plateforme.gd appelle
## planter(), montrer(), degager() quand le tonnerre chasse l'orage, et rendre().
## La foudre du décor n'est jamais une attaque : les grands éclairs sont à plus de 100 m
## (eclairs.gd), les petits arcs hors du sol où l'on marche (arcs.gd), et le courant de la
## pierre se tait sous une attaque (courant.gd). Confort : la lumière monte et descend sans
## à-coup, au plus un grand éclair toutes les « toutes_les_s ». Réglages : bdd/data/boss_final/monde_foudre.json.

const Ciel := preload("res://scripts/boss_final/commun/ciel_de_plateforme.gd")
const Ambiance := preload("res://scripts/ambiance.gd")
const Formes := preload("res://scripts/boss_final/foudre/formes.gd")
const Courant := preload("res://scripts/boss_final/foudre/monde/courant.gd")
const Eclairs := preload("res://scripts/boss_final/foudre/monde/eclairs.gd")
const Arcs := preload("res://scripts/boss_final/foudre/monde/arcs.gd")
const COUPOLE := preload("res://scripts/boss_final/foudre/monde/ciel_orage.gdshader")
const BRUIT := preload("res://assets/boss_final/monde/bruit.webp")
const IMAGES := "res://assets/boss_final/foudre/"
const ROCHERS := preload("res://assets/boss_final/foudre/rochers.glb")

var nuages: Node3D  # nuages.gd, posés par l'arène
## Rend les zones d'attaque du moment, des Vector4 (place, rayon) : le courant s'y éteint.
var dangers := Callable()

var _r: Dictionary = ReglagesBossFinal.lire("monde_foudre")
var _ciel: Node
var _environnement: Environment
var _jour: DirectionalLight3D
var _lueur: DirectionalLight3D
var _habit: ShaderMaterial
var _eclairs := Eclairs.new()
var _sommets: Array[Vector3] = []  # le haut des montagnes, où la foudre tombe
var _foyers: Array[Vector4] = [Vector4(0, 1, 0, 0), Vector4(0, 1, 0, 0), Vector4(0, 1, 0, 0), Vector4(0, 1, 0, 0)]
var _ages: Array[float] = [0.0, 0.05, 0.4, 0.75]
var _durees: Array[float] = [1.0, 2.5, 3.0, 3.5]
var _forces: Array[float] = [0.0, 0.5, 0.5, 0.5]
var _tues: Array[Vector4] = []
var _degage := false
var _hasard := RandomNumberGenerator.new()
var _attente := 1.5
var _passe := INF     # secondes depuis le début de l'éclair


func _ready() -> void:
	_hasard.seed = 9
	_ciel = Ciel.new()
	add_child(_ciel)
	_jour = _lumiere(_r["jour"])
	_jour.shadow_enabled = true
	_jour.light_specular = float(_r["jour"]["reflets"])
	_jour.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	_jour.directional_shadow_max_distance = 70.0
	_jour.directional_shadow_split_1 = 0.3
	_jour.basis = Basis.looking_at(-Ambiance.direction(float(_r["jour"]["azimut_deg"]), float(_r["jour"]["hauteur_deg"])))
	_lueur = _lumiere(_r["eclairs"])
	_lueur.visible = false
	_lueur.shadow_enabled = bool(_r["eclairs"]["ombres"])
	_lueur.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	_lueur.directional_shadow_max_distance = 45.0
	_poser_la_coupole()
	_poser_les_montagnes()
	add_child(_eclairs)
	if Catalogue.systeme_actif(Courant.SYSTEME):
		_eclairs.preparer(_sommets)
	else:
		_eclairs.hide()
		_attente = INF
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
	var ton := Formes.couleur("pierre").srgb_to_linear() * 0.27
	pierre.set_shader_parameter("pierre", Color(ton, 1.0).linear_to_srgb())
	Courant.mettre(pierre, "pics")
	rocher.material_override = pierre
	rocher.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return rocher


## La couleur des nuages, pour ce qui en sort.
func brume() -> Color:
	return Color(str(_r["lambeaux"]["teinte"]))


## Les pointes de fer et leurs arcs. Voir arcs.gd, planter().
func planter(demi: float, reperes: Array[Transform3D], rayon: float) -> void:
	if not Catalogue.systeme_actif(Courant.SYSTEME):
		return
	var arcs := Arcs.new()
	arcs.name = "Arcs"
	add_child(arcs)
	arcs.planter(demi, reperes, rayon)


func montrer(joueurs: Array) -> void:
	visible = true
	_habit.set_shader_parameter("centre", global_position)
	if _environnement == null:
		_environnement = _creer_l_environnement()
	_ciel.poser(joueurs, _environnement, _jour, float(_r["vue_m"]))
	# La liste des zones tues sert à tous les combats : sans cela, celui d'avant laisserait la pierre éteinte.
	_tues = []
	Courant.taire(_tues)
	for i in range(1, _foyers.size()):
		_deplacer_la_lueur(i)


func rendre() -> void:
	visible = false
	_ciel.rendre()


## L'orage s'ouvre en [param duree] secondes : les étoiles, et le silence.
func degager(duree: float) -> void:
	_attente = INF
	_degage = true
	_forces.fill(0.0)
	_eclairs.hide()
	# L'électricité s'en va avec lui : le courant de la pierre et les arcs se taisent.
	dangers = func() -> Array[Vector4]: return [Vector4(global_position.x, global_position.y, global_position.z, 900.0)]
	if has_node("Arcs"):
		get_node("Arcs").eteindre()
	create_tween().tween_method(func(part: float) -> void:
		_habit.set_shader_parameter("degage", part), 0.0, 1.0, duree * 1.5)


func _process(delta: float) -> void:
	if not visible:
		return
	_attente -= delta
	if _attente <= 0.0:
		_tonner()
	if _passe < 1.6:
		_passe += delta
		# Un coup, puis sa réplique plus faible : la lumière monte et descend sans à-coup.
		_eclairer(maxf(_bosse(_passe, 0.09, 0.6), 0.5 * _bosse(_passe - 0.42, 0.14, 0.9)))
	_couver(delta)
	_faire_taire()


static func _bosse(t: float, monte: float, descend: float) -> float:
	return smoothstep(0.0, monte, t) * pow(1.0 - smoothstep(monte, monte + descend, t), 1.6)


func _tonner() -> void:
	var fiche: Dictionary = _r["eclairs"]
	_attente = _hasard.randf_range(float(fiche["toutes_les_s"][0]), float(fiche["toutes_les_s"][1]))
	_passe = 0.0
	var ou: Vector3 = _eclairs.frapper()
	_foyers[0] = Vector4(ou.x, ou.y, ou.z, 0.0)
	_lueur.basis = Basis.looking_at(-Vector3(ou.x, maxf(ou.y, 0.55), ou.z).normalized())


# La lumière d'un grand éclair : le nuage, la mer, la pluie, la pierre.
func _eclairer(force: float) -> void:
	_foyers[0].w = force * float(_r["eclairs"]["dans_les_nuages"])
	# Godot (Compatibility) dessine à part une lumière qui a des ombres : à énergie égale, elle ne rend pas pareil.
	_lueur.light_energy = float(_r["eclairs"]["energie" if _lueur.shadow_enabled else "energie_sans_ombres"]) * force
	_lueur.visible = force > 0.02  # éteinte, elle ne coûte rien
	if is_instance_valid(nuages):
		nuages.eclairer(Vector3(_foyers[0].x, _foyers[0].y, _foyers[0].z), force)


# Entre deux éclairs, l'orage couve : trois lueurs lentes vont et viennent dans les nuages.
func _couver(delta: float) -> void:
	for i in range(1, _foyers.size()):
		_ages[i] += delta / _durees[i]
		if _ages[i] >= 1.0:
			_ages[i] = 0.0
			_deplacer_la_lueur(i)
		# Elle palpite en montant, comme un vrai nuage d'orage, mais en douceur.
		var t: float = _ages[i]
		_foyers[i].w = _forces[i] * sin(t * PI) * (0.72 + 0.28 * sin(t * _durees[i] * 7.0))
	_habit.set_shader_parameter("foyers", _foyers)


# Deux sur trois sont du côté où l'on regarde : le ciel n'y est jamais éteint.
func _deplacer_la_lueur(i: int) -> void:
	var fiche: Dictionary = _r["couve"]
	_durees[i] = _hasard.randf_range(float(fiche["dure_s"][0]), float(fiche["dure_s"][1]))
	_forces[i] = _hasard.randf_range(float(fiche["force"][0]), float(fiche["force"][1])) if not _degage else 0.0
	var angle := _hasard.randf() * TAU
	var camera := get_viewport().get_camera_3d()
	if i < 3 and camera != null:
		var devant := -camera.global_basis.z
		angle = atan2(devant.x, devant.z) + _hasard.randf_range(-0.7, 0.7)
	var haut := _hasard.randf_range(0.16, 0.7)
	_foyers[i] = Vector4(sin(angle) * cos(haut), sin(haut), cos(angle) * cos(haut), 0.0)


# Le courant du décor s'éteint partout où une attaque s'annonce.
func _faire_taire() -> void:
	var zones: Array[Vector4] = []
	if dangers.is_valid():
		zones.assign(dangers.call())
	if zones != _tues:
		_tues = zones
		Courant.taire(zones)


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
	_habit.render_priority = -100  # derrière tout : les éclairs, les lambeaux et la pluie passent devant
	_habit.set_shader_parameter("bruit", BRUIT)
	_habit.set_shader_parameter("etoiles", load("res://assets/ciel/etoiles.webp"))
	for nom: String in ["sombre", "moyen", "clair", "horizon"]:
		_habit.set_shader_parameter(nom, Color(str(_r["ciel"][nom])))
	_habit.set_shader_parameter("lueur", Color(str(_r["eclairs"]["couleur"])))
	_habit.set_shader_parameter("violet", Color(str(_r["ciel"]["violet"])))
	_habit.set_shader_parameter("foyers", _foyers)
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
		Courant.mettre(noeud.material_override, "montagnes")
		var boite := noeud.mesh.get_aabb()
		_sommets.append(noeud.transform * Vector3(boite.get_center().x, boite.end.y - 1.0, boite.get_center().z))
		add_child(noeud)
