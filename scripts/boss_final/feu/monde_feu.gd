extends Node3D
## =============================================================================
## monde_feu.gd — Le cratère du Phénix, autour du lac de lave
## =============================================================================
## Rien que pour l'œil : aucune collision, aucune règle. De vraies parois relevées
## (parois.glb), un gouffre où la lave continue, la fumée qui monte, les braises et les
## cendres. Sa lumière vient d'en bas ; un ciel de cendre s'ouvre sur celui de la carte.
## Nombres : data/boss_final/monde_feu.json.

const PAROIS := preload("res://assets/boss_final/monde/parois.glb")
const PAROI := preload("res://scripts/boss_final/monde/paroi.gdshader")
const ROCHE := preload("res://scripts/boss_final/monde/roche.gdshader")
const LAVE := preload("res://scripts/boss_final/feu/lave.gdshader")
const Bruit := preload("res://scripts/boss_final/monde/bruit_de_monde.gd")
const Brume := preload("res://scripts/boss_final/monde/brume.gd")
const Poussiere := preload("res://scripts/boss_final/monde/poussiere.gd")
const Voile := preload("res://scripts/boss_final/monde/voile.gd")
const Ciel := preload("res://scripts/boss_final/commun/ciel_de_plateforme.gd")
const Ambiance := preload("res://scripts/ambiance.gd")
const IMAGES := "res://assets/boss_final/monde/"

## Ciel, brume et lumière d'ici, posés sur la caméra des héros.
var environnement: Environment

var _r: Dictionary = ReglagesBossFinal.lire("monde_feu")
var _ciel: Ciel
var _soleil: DirectionalLight3D


func _ready() -> void:
	name = "Monde"
	_soleil = _allumer(_r["soleil"], Ambiance.direction(_r["soleil"]["azimut_deg"], _r["soleil"]["hauteur_deg"]))
	_soleil.shadow_enabled = true
	_soleil.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	_soleil.directional_shadow_max_distance = 60.0
	_allumer(_r["lueur_du_lac"], Vector3.DOWN)
	_ciel = Ciel.new()
	add_child(_ciel)
	_dresser_les_parois()
	_ouvrir_le_gouffre()
	for n in _r["rideaux"].size():
		add_child(Brume.rideau(_r["rideaux"][n], n))
	add_child(Brume.voute(_r["voute"]))
	for nuee in ["braises", "cendres"]:
		add_child(Poussiere.new(_r[nuee]))


## Le monde s'ouvre devant [param joueurs].
func arriver(joueurs: Array) -> void:
	get_node("/root/Debug").noter("decor", "monde du feu : le décor s'ouvre")
	var carte := get_world_3d().environment
	var e: Environment = carte.duplicate() if carte != null else Environment.new()
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Ambiance.couleur(_r["ambiante"]["couleur"])
	e.ambient_light_energy = _r["ambiante"]["energie"]
	e.fog_enabled = true
	e.fog_mode = Environment.FOG_MODE_DEPTH
	e.fog_light_color = Ambiance.couleur(_r["brouillard"]["couleur"])
	e.fog_depth_begin = _r["brouillard"]["debut_m"]
	e.fog_depth_end = _r["brouillard"]["fin_m"]
	e.fog_density = _r["brouillard"]["opacite"]
	e.fog_sky_affect = 0.0
	e.glow_enabled = true
	e.glow_intensity = _r["halo"]["intensite"]
	e.glow_hdr_threshold = _r["halo"]["seuil"]
	environnement = e
	_ciel.poser(joueurs, e, _soleil, float(_r["vue_m"]))
	_eclairer(true)
	Voile.passer(self, _r["voile"])


func partir() -> void:
	if is_inside_tree():
		get_node("/root/Debug").noter("decor", "monde du feu : le décor se referme")
		_ciel.rendre()
		_eclairer(false)
		Voile.passer(self, _r["voile"])


# Un soleil éclaire toute la scène : ceux d'ici ne brillent que pendant le combat.
func _eclairer(oui: bool) -> void:
	for lumiere: DirectionalLight3D in find_children("*", "DirectionalLight3D", false, false):
		lumiere.visible = oui


func _allumer(r: Dictionary, vers: Vector3) -> DirectionalLight3D:
	var lumiere := DirectionalLight3D.new()
	lumiere.light_color = Ambiance.couleur(r["couleur"])
	lumiere.light_energy = r["energie"]
	lumiere.light_specular = 0.2
	lumiere.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	lumiere.visible = false
	add_child(lumiere)
	lumiere.basis = Basis.looking_at(-vers, Vector3.UP if absf(vers.y) < 0.99 else Vector3.RIGHT)
	return lumiere


# Chaque rang est le même relevé posé tout autour, tourné, retourné et agrandi au hasard :
# deux voisins ne montrent jamais la même face.
func _dresser_les_parois() -> void:
	var formes := PAROIS.instantiate()
	for r: Dictionary in _r["parois"]:
		var matiere := ShaderMaterial.new()
		matiere.shader = PAROI
		matiere.set_shader_parameter("roche", load(IMAGES + "ecailles.webp"))
		matiere.set_shader_parameter("roche_relief", load(IMAGES + "ecailles_relief.webp"))
		matiere.set_shader_parameter("teinte", _vecteur(r["teinte"]))
		matiere.set_shader_parameter("lueur", Ambiance.couleur(r["lueur"]))
		matiere.set_shader_parameter("centre_y", global_position.y)
		for nom in ["lueur_y", "lueur_m"]:
			matiere.set_shader_parameter(nom, r[nom])
		_semer(formes, r, matiere)
	var blocs: Dictionary = _r["blocs"]
	var pierre := ShaderMaterial.new()
	pierre.shader = ROCHE
	pierre.set_shader_parameter("roche", load(IMAGES + "basalte.webp"))
	pierre.set_shader_parameter("roche_relief", load(IMAGES + "basalte_relief.webp"))
	pierre.set_shader_parameter("bruit", Bruit.creer())
	pierre.set_shader_parameter("taille_m", blocs["taille_m"])
	pierre.set_shader_parameter("teinte", _vecteur(blocs["teinte"]))
	for n in 4:
		var part := blocs.duplicate()
		part["forme"] = "Bloc%d" % (n + 1)
		part["graine"] = n
		_semer(formes, part, pierre)
	_semer(formes, _r["cailloux"], pierre)
	formes.free()


# Pose « nombre » exemplaires d'une forme en rond, face vers le lac.
func _semer(formes: Node, r: Dictionary, matiere: Material) -> void:
	var hasard := RandomNumberGenerator.new()
	hasard.seed = int(r["graine"])
	var rang := MultiMesh.new()
	rang.transform_format = MultiMesh.TRANSFORM_3D
	rang.mesh = (formes.get_node(str(r["forme"])) as MeshInstance3D).mesh
	rang.instance_count = int(r["nombre"])
	for n in rang.instance_count:
		var angle: float = TAU * (n + hasard.randf_range(-1.0, 1.0) * float(r["ecart"])) / rang.instance_count
		var taille: float = hasard.randf_range(r["taille"][0], r["taille"][1])
		var loin: float = hasard.randf_range(r["rayon_m"][0], r["rayon_m"][1])
		var tour := Basis.from_euler(Vector3(hasard.randf_range(-1.0, 1.0), hasard.randf_range(-1.0, 1.0) * 2.0,
			hasard.randf_range(-1.0, 1.0)) * float(r["penche"]))
		var pied := float(r["pied_m"])
		if r.get("retourne", false) and n % 2 == 1:
			# La tête en bas : le relevé a son pied à zéro.
			tour = tour * Basis(Vector3.BACK, PI)
			pied += rang.mesh.get_aabb().size.y * taille
		# La face du relevé (+Z) regarde le centre.
		rang.set_instance_transform(n, Transform3D(
			Basis(Vector3.UP, -angle - PI / 2.0) * tour * Basis.from_scale(Vector3.ONE * taille),
			Vector3(cos(angle) * loin, pied, sin(angle) * loin)))
	var visuel := MultiMeshInstance3D.new()
	visuel.multimesh = rang
	visuel.material_override = matiere
	visuel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(visuel)


func _vecteur(t: Array) -> Vector3:
	return Vector3(t[0], t[1], t[2])


# La lave d'en bas, entre la rive et les parois.
func _ouvrir_le_gouffre() -> void:
	var r: Dictionary = _r["gouffre"]
	var matiere := ShaderMaterial.new()
	matiere.shader = LAVE
	matiere.set_shader_parameter("croute", load(IMAGES + "croute.webp"))
	matiere.set_shader_parameter("croute_relief", load(IMAGES + "croute_relief.webp"))
	matiere.set_shader_parameter("bruit", Bruit.creer())
	for nom in ["taille_m", "ouverture", "eclat"]:
		matiere.set_shader_parameter(nom, r[nom])
	var nappe := PlaneMesh.new()
	nappe.size = Vector2.ONE * float(r["cote_m"])
	var lave := MeshInstance3D.new()
	lave.mesh = nappe
	lave.material_override = matiere
	lave.position.y = float(r["hauteur_m"])
	lave.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(lave)
