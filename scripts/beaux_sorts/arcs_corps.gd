extends ArcfluxBolt3D
## =============================================================================
## arcs_corps.gd — Petits arcs électriques qui courent sur un corps
## =============================================================================
## L'extension ArcFlux dessine l'arc ; ici on choisit seulement d'où à où. Les
## arcs se recouvrent et faiblissent en douceur : aucun clignotement net.

const RYTHME := 0.16

var _corps: Node3D
var _fin := INF
var _rayon := 0.0   # 0 : un personnage ; sinon une sphère de ce rayon
var _angle := 0.0


func preparer(corps: Node3D, couleurs: ArcfluxPalette, duree: float, rayon_sphere := 0.0) -> void:
	_corps = corps
	_fin = duree
	_rayon = rayon_sphere
	palette = couleurs
	one_shot = false
	interval = RYTHME
	restrikes = 0
	flicker_time = 0.05
	leader_time = 0.0
	afterglow = 0.3
	light_enabled = false
	impact_flare = false
	source_flare = false
	flare_occlusion_mask = 0
	impact_sparks = 0
	branch_depth = 1
	branches = 2.0
	chaos = 0.34
	halo_width = 4.0
	intensity = 1.0
	width = 0.14
	segment_length = 0.1


func _process(delta: float) -> void:
	if not is_instance_valid(_corps):
		queue_free()
		return
	_fin -= delta
	if _fin <= 0.0 and _looping:
		_looping = false
		free_on_finish = true
	super(delta)


func _fire_default() -> void:
	if not is_instance_valid(_corps):
		return
	_angle += randf_range(1.6, 2.8)
	if _rayon > 0.0:
		var echelle := maxf(_corps.global_basis.get_scale().x, 0.05)
		# Même finesse de trait quand la sphère grandit dans la main.
		width = 0.05 / maxf(world_scale(), 0.05)
		segment_length = 0.05 / maxf(world_scale(), 0.05)
		var dehors := Vector3(randfn(0, 1), randfn(0, 1), randfn(0, 1)).normalized()
		strike(_corps.global_position, _corps.global_position + dehors * _rayon * echelle * 1.6)
		return
	# D'un côté du corps à l'autre, en montant ou en descendant.
	var large := 0.45
	if _corps.has_method("distance_bord"):
		var loin := _corps.global_position + Vector3.RIGHT * 20.0
		large = clampf(20.0 - _corps.distance_bord(loin), 0.35, 2.5) + 0.08
	var haut := large * 4.0
	var depuis := Vector3.RIGHT.rotated(Vector3.UP, _angle) * large
	var vers := Vector3.RIGHT.rotated(Vector3.UP, _angle + randf_range(1.0, 1.9)) * large
	strike(_corps.global_position + depuis + Vector3.UP * randf_range(0.15, 0.6) * haut,
		_corps.global_position + vers + Vector3.UP * randf_range(0.3, 1.0) * haut)
