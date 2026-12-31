extends Node3D
## =============================================================================
## charge_d_orage.gd — L'éclair gardé : sur une lance foudroyée, puis sur le héros
## =============================================================================
## Ce qui se voit et s'entend, de loin : une lumière bleu-blanc qui tremble, des étincelles,
## de petits arcs, un bourdonnement. Sur une lance, à sa pointe ; sur le héros, plus doux, à
## hauteur de poitrine, pour qu'il voie encore devant lui.
## Le cercle (cercle_des_orages.gd) la crée, décide de ce que font les coups et la décharge.
## Rien ne se sauvegarde : une partie rechargée n'en garde rien.

const FoudreDuCiel := preload("res://scripts/lieux/foudre_du_ciel.gd")
const BLANC_BLEU := Color(0.78, 0.88, 1.0)

## Ce qu'elle suit : la lance, ou le héros.
var suivi: Node3D
var haut_m := 2.8
var sur_le_heros := false
## Sur le héros : encore tant de secondes.
var reste := 0.0

var _lampe: OmniLight3D
var _etincelles: CPUParticles3D
var _arc_dans := 0.0


static func creer(sur: Node3D, haut: float, heros: bool) -> Node3D:
	var charge: Node3D = (load("res://scripts/lieux/orages/charge_d_orage.gd") as GDScript).new()
	charge.suivi = sur
	charge.haut_m = haut
	charge.sur_le_heros = heros
	charge.name = "EclairDuHeros" if heros else "EclairDeLance"
	return charge


func _ready() -> void:
	top_level = true
	_lampe = OmniLight3D.new()
	_lampe.light_color = BLANC_BLEU
	_lampe.omni_range = 4.0 if sur_le_heros else 7.0
	_lampe.shadow_enabled = false
	add_child(_lampe)
	_etincelles = _faire_les_etincelles()
	add_child(_etincelles)
	get_node("/root/Sons").attacher("orage_bourdon", self)
	_suivre()


func _faire_les_etincelles() -> CPUParticles3D:
	var grains := CPUParticles3D.new()
	var point := QuadMesh.new()
	point.size = Vector2.ONE * (0.07 if sur_le_heros else 0.12)
	var vive := StandardMaterial3D.new()
	vive.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	vive.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	vive.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	vive.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	vive.albedo_color = BLANC_BLEU
	vive.vertex_color_use_as_albedo = true
	point.material = vive
	grains.mesh = point
	grains.local_coords = false
	grains.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	grains.amount = 14 if sur_le_heros else 30
	grains.lifetime = 0.5
	grains.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	grains.emission_sphere_radius = 0.45 if sur_le_heros else 0.3
	grains.direction = Vector3.UP
	grains.spread = 180.0
	grains.gravity = Vector3(0.0, -3.0, 0.0)
	grains.initial_velocity_min = 0.8
	grains.initial_velocity_max = 2.4
	var fond := Gradient.new()
	fond.colors = PackedColorArray([Color(1, 1, 1, 1), Color(0.6, 0.75, 1.0, 0.0)])
	grains.color_ramp = fond
	return grains


func _process(delta: float) -> void:
	if not is_instance_valid(suivi):
		return
	_suivre()
	reste -= delta
	_lampe.light_energy = (1.1 if sur_le_heros else 2.6) * randf_range(0.6, 1.3)
	_arc_dans -= delta
	if _arc_dans > 0.0:
		return
	_arc_dans = randf_range(0.08, 0.25) * (2.0 if sur_le_heros else 1.0)
	var de := global_position
	var vers := Vector3(randf_range(-1, 1), randf_range(-1, 0.6), randf_range(-1, 1)).normalized()
	FoudreDuCiel.arc(get_parent(), de, de + vers * randf_range(0.4, 1.0 if sur_le_heros else 1.6), BLANC_BLEU, 0.05 if sur_le_heros else 0.08)


func _suivre() -> void:
	global_position = suivi.global_position + Vector3.UP * haut_m
