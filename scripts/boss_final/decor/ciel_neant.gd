extends Node3D
## =============================================================================
## ciel_neant.gd — Le ciel du Néant : celui de la carte d'essai, tout autour
## =============================================================================
## Le même ciel que dehors (scripts/ambiance.gd, bdd/data/ambiance.json), des étoiles
## jusque sous les pieds. Ni sol ni horizon : la carte, 900 m plus bas, est plus loin que
## ce que la caméra affiche ici.
##
## Il est fixe : quand la gravité bascule, les dalles et le joueur se retournent, jamais le
## ciel. Réglages : « ciel » de decor.json.

const Ambiance := preload("res://scripts/ambiance.gd")
const VUE_D_AVANT := "vue_avant_le_neant"

var environnement := Environment.new()

var _reglages: Dictionary = ReglagesBossFinal.lire("decor")["ciel"]


func _init() -> void:
	var ambiance: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Ambiance.CHEMIN_REGLAGES))
	var soleil: Dictionary = ambiance["lumiere"]["soleil"]
	environnement.background_mode = Environment.BG_SKY
	environnement.sky = Ambiance.creer_le_ciel(ambiance["ciel"],
		Ambiance.direction(soleil["azimut_deg"], soleil["hauteur_deg"]), Ambiance.couleur(soleil["couleur"]))
	# Rien ici ne reflète le ciel : sa copie pour les reflets, refaite à chaque arrivée, au plus petit.
	environnement.sky.radiance_size = Sky.RADIANCE_SIZE_32
	environnement.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	environnement.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environnement.ambient_light_color = Color(str(_reglages["lumiere"]))
	environnement.ambient_light_energy = _reglages["force"]
	var halo: Dictionary = ambiance["lumiere"]["halo"]
	environnement.glow_enabled = halo["intensite"] > 0.0
	environnement.glow_intensity = halo["intensite"]
	environnement.glow_hdr_threshold = halo["seuil"]
	environnement.glow_bloom = halo["diffusion"]


func _ready() -> void:
	_semer_la_poussiere()


## Cette caméra voit le Néant : son ciel, et rien au-delà de « distance_vue_m ».
func montrer(camera: Camera3D) -> void:
	camera.environment = environnement
	if not camera.has_meta(VUE_D_AVANT):
		camera.set_meta(VUE_D_AVANT, camera.far)
	camera.far = _reglages["distance_vue_m"]


## Elle revoit le ciel de la carte, aussi loin qu'avant. Sans effet si elle le voyait déjà.
static func rendre(camera: Camera3D) -> void:
	camera.environment = null
	if camera.has_meta(VUE_D_AVANT):
		camera.far = camera.get_meta(VUE_D_AVANT)
		camera.remove_meta(VUE_D_AVANT)


# Des grains de poussière éclairés par le soleil, tout autour : on sent qu'on flotte.
func _semer_la_poussiere() -> void:
	var fiche: Dictionary = _reglages["poussiere"]
	var fondu := Gradient.new()
	fondu.set_color(0, Color.WHITE)
	fondu.set_color(1, Color(1, 1, 1, 0))
	var rond := GradientTexture2D.new()
	rond.gradient = fondu
	rond.fill = GradientTexture2D.FILL_RADIAL
	rond.fill_from = Vector2(0.5, 0.5)
	rond.fill_to = Vector2(1.0, 0.5)
	rond.width = 32
	rond.height = 32
	var matiere := StandardMaterial3D.new()
	matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	matiere.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	matiere.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	matiere.albedo_texture = rond
	matiere.albedo_color = Color(str(fiche["couleur"]))
	var grain := QuadMesh.new()
	grain.size = Vector2.ONE * float(fiche["taille_m"])
	grain.material = matiere
	var grains := CPUParticles3D.new()
	grains.name = "Poussiere"
	grains.mesh = grain
	grains.amount = fiche["nombre"]
	grains.lifetime = 14.0
	grains.preprocess = 14.0
	grains.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	grains.emission_sphere_radius = fiche["rayon_m"]
	grains.gravity = Vector3.ZERO
	grains.direction = Vector3.UP
	grains.spread = 180.0
	grains.initial_velocity_max = 0.6
	grains.scale_amount_min = 0.35
	grains.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(grains)
