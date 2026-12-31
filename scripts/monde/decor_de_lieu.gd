extends Node3D
## =============================================================================
## decor_de_lieu.gd — Un lieu fait de plusieurs modèles : un village, une abbaye
## =============================================================================
## La racine des scènes que fabrique outils/mondes/cuire_lieu.py (scenes/mondes/village.tscn…),
## posées par poser_lieux.gd. Ce qui est dedans, et qui coûte le moins possible à dessiner :
##   Loin   : tous les bâtiments en un seul dessin léger, au-delà de « pres_m » ; il n'a pas
##            d'ombre. C'est aussi lui qui bloque, de près comme de loin ;
##   Pres   : les vrais bâtiments, un dessin chacun, en deçà ;
##   Petits : tous les petits objets en un seul dessin, jusqu'à « petits_vus_m ».
## feux   : x, y, z, taille_m (0 : lueur sans flamme), force, portee_m
## fumees : x, y, z, haut_m, large_m, force

const Poussiere := preload("res://scripts/poussiere_de_pierre.gd")
const FLAMME := preload("res://assets/effets/unity_labs/flamme_16x4.webp")
const FEU := Color(1.0, 0.55, 0.24)
const VENT := Vector3(0.16, 0.0, -0.05)
const JEU_M := 2.0  # autour d'une limite, pour ne pas clignoter
## Au-delà, feux et fumées ne se dessinent plus (m).
const FEUX_VUS := 90.0
const FUMEES_VUES := 180.0
const GRAINS_DE_FUMEE := 10

@export var pres_m := 70.0
@export var petits_vus_m := 60.0
@export var vu_m := 450.0
@export var feux: Array[Dictionary] = []
@export var fumees: Array[Dictionary] = []

var _nom := ""
var _rayon := 20.0
var _dedans := false
var _lueurs: Array[OmniLight3D] = []


func _ready() -> void:
	add_to_group("decors_de_lieu")
	var lieu: Dictionary = get_parent().get_meta("lieu", {})
	_nom = lieu.get("nom", name)
	_rayon = lieu.get("rayon_m", _rayon)
	_regler_les_distances()
	for feu in feux:
		_allumer(feu)
	for fumee in fumees:
		_enfumer(fumee)
	get_node("/root/Debug").noter("lieu", "%s : %d bâtiments, %d feux, %d fumées" % [
		_nom, $Pres.get_child_count(), feux.size(), fumees.size()])
	var montre := Timer.new()
	montre.wait_time = 0.5
	montre.autostart = true
	montre.timeout.connect(_suivre_le_joueur)
	add_child(montre)


func _process(_delta: float) -> void:
	var t := Time.get_ticks_msec() / 1000.0
	for i in _lueurs.size():
		var l := _lueurs[i]
		l.light_energy = l.get_meta("force") * (0.86 + 0.14 * sin(t * 9.0 + i * 2.0) * sin(t * 5.3 + i))


## Les dessins d'une partie de la scène.
static func dessins(partie: Node) -> Array:
	return partie.find_children("*", "MeshInstance3D", true, false)


# Godot mesure la distance et cache. Quand le léger se montre, il cache les vrais bâtiments :
# jamais les deux, jamais aucun.
func _regler_les_distances() -> void:
	var leger: MeshInstance3D = dessins($Loin)[0]
	leger.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	leger.visibility_range_begin = pres_m
	leger.visibility_range_begin_margin = JEU_M
	leger.visibility_range_end = vu_m
	leger.visibility_range_end_margin = JEU_M
	for dessin: MeshInstance3D in dessins($Pres):
		dessin.visibility_parent = dessin.get_path_to(leger)
	if has_node("Petits"):
		for dessin: MeshInstance3D in dessins($Petits):
			dessin.visibility_range_end = petits_vus_m
			dessin.visibility_range_end_margin = JEU_M


func _allumer(feu: Dictionary) -> void:
	var ou := Vector3(feu["x"], feu["y"], feu["z"])
	var lueur := OmniLight3D.new()
	lueur.position = ou + Vector3.UP * 0.5
	lueur.light_color = FEU
	lueur.omni_range = feu["portee_m"]
	lueur.light_specular = 0.2
	lueur.distance_fade_enabled = true
	lueur.distance_fade_begin = FEUX_VUS - 20.0
	lueur.distance_fade_length = 20.0
	lueur.set_meta("force", float(feu["force"]))
	add_child(lueur)
	_lueurs.append(lueur)
	var taille := float(feu.get("taille_m", 0.0))
	if taille <= 0.0:
		return
	var flammes := CPUParticles3D.new()
	flammes.name = "Flammes"
	flammes.position = ou + Vector3.UP * taille * 0.42
	flammes.amount = 5
	flammes.lifetime = 1.6
	flammes.preprocess = 1.6
	flammes.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	flammes.emission_sphere_radius = taille * 0.16
	flammes.gravity = Vector3.ZERO
	flammes.scale_amount_min = taille * 0.75
	flammes.scale_amount_max = taille * 1.15
	flammes.anim_offset_max = 1.0
	flammes.anim_speed_min = 1.0
	flammes.anim_speed_max = 1.0
	var fondu := Gradient.new()
	fondu.offsets = PackedFloat32Array([0.0, 0.2, 0.75, 1.0])
	fondu.colors = PackedColorArray([Color(1, 1, 1, 0), Color.WHITE, Color.WHITE, Color(1, 1, 1, 0)])
	flammes.color_ramp = fondu
	var matiere := StandardMaterial3D.new()
	matiere.albedo_texture = FLAMME
	matiere.albedo_color = Color(1.0, 0.8, 0.6)
	matiere.vertex_color_use_as_albedo = true
	matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	matiere.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	matiere.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	matiere.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	matiere.billboard_keep_scale = true  # sinon Godot oublie la taille de chaque flamme
	matiere.particles_anim_h_frames = 16
	matiere.particles_anim_v_frames = 4
	matiere.particles_anim_loop = true
	matiere.disable_receive_shadows = true
	var image := QuadMesh.new()
	image.material = matiere
	flammes.mesh = image
	flammes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	flammes.visibility_range_end = FEUX_VUS
	add_child(flammes)


# La fumée d'un toit : celle des murs qui cassent (poussiere_de_pierre.gd), lente et sans fin.
func _enfumer(fumee: Dictionary) -> void:
	var haut := float(fumee["haut_m"])
	var large := float(fumee["large_m"])
	var nuage := Poussiere.preparer(Vector3.ONE * large * 0.1, GRAINS_DE_FUMEE, large, Vector3.ZERO, 9.0, Color(1.25, 1.27, 1.32))
	nuage.name = "Fumee"
	nuage.position = Vector3(fumee["x"], fumee["y"], fumee["z"])
	nuage.one_shot = false
	nuage.explosiveness = 0.0
	nuage.lifetime_randomness = 0.1
	nuage.preprocess = 9.0
	nuage.spread = 6.0
	nuage.direction = Vector3.UP
	nuage.initial_velocity_min = haut / 9.0 * 0.85
	nuage.initial_velocity_max = haut / 9.0 * 1.15
	nuage.damping_min = 0.0
	nuage.damping_max = 0.0
	nuage.gravity = VENT
	var fondu := Gradient.new()
	var force := float(fumee["force"])
	fondu.offsets = PackedFloat32Array([0.0, 0.1, 0.5, 1.0])
	fondu.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, force), Color(1, 1, 1, force * 0.45), Color(1, 1, 1, 0)])
	nuage.color_ramp = fondu
	nuage.visibility_range_end = FUMEES_VUES
	add_child(nuage)
	nuage.emitting = true  # une fois posé : son départ en avance se calcule à sa place


# Deux fois par seconde : l'arrivée au lieu va au journal de partie, et de loin les feux dorment.
func _suivre_le_joueur() -> void:
	var joueur := get_tree().get_first_node_in_group("joueur") as Node3D
	if joueur == null:
		return
	var loin := joueur.global_position.distance_to(global_position)
	set_process(not _lueurs.is_empty() and loin < FEUX_VUS + _rayon)
	if (loin < _rayon) != _dedans:
		_dedans = loin < _rayon
		get_node("/root/Debug").noter("lieu", ("arrivé : " if _dedans else "parti : ") + _nom)
