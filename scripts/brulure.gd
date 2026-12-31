extends Node3D
## =============================================================================
## brulure.gd — Un ennemi brûle : le feu lui prend encore de la vie, peu à peu
## =============================================================================
## Un enfant de l'ennemi, posé par un sort qui enflamme (Baiser de dragon allumé). Une seule
## brûlure par ennemi : la plus forte des deux reste. Le feu ne l'arrête pas, il ne fait que
## blesser : le sort a déjà sa propre durée d'étourdissement. Il s'éteint avec lui.

const CoupDonne := preload("res://scripts/coup_donne.gd")
const FLAMMES := preload("res://assets/effets/particules/flame_05.png")
const POITRINE := Vector3.UP * 0.85
const S_ETEINT_S := 0.6

var _cible: Node3D
var _total := 0     # ce que ce feu prendra en tout
var _pris := 0      # ce qu'il a déjà pris
var _pas := 1       # en combien de fois
var _faits := 0
var _pas_s := 0.5
var _dans := 0.5
var _sort := ""
var _lancer := {}   # le compte de l'appui (quatre_coups.gd)
var _flamme: CPUParticles3D


## Enflamme [param cible] : [param total] dégâts en [param duree_s] secondes, un peu toutes les
## [param pas_s]. [param sort] et [param lancer] : ce que lira Debug.annoncer_coup().
static func poser(cible: Node3D, total: int, duree_s: float, pas_s: float, couleur: Color, sort: String, lancer: Dictionary) -> void:
	if total <= 0 or not cible.est_vivant():
		return
	for enfant in cible.get_children():
		if enfant.get_script() == preload("res://scripts/brulure.gd") and not enfant.is_queued_for_deletion():
			if enfant._total - enfant._pris >= total:
				return
			enfant.queue_free()
	var feu: Node3D = new()
	feu.name = "Brulure"
	feu._cible = cible
	feu._total = total
	feu._pas = maxi(roundi(duree_s / pas_s), 1)
	feu._pas_s = pas_s
	feu._dans = pas_s
	feu._sort = sort
	feu._lancer = lancer
	feu._flamme = _une_flamme(couleur)
	feu.add_child(feu._flamme)
	feu.position = POITRINE
	cible.add_child(feu, true)


func _physics_process(delta: float) -> void:
	if not _cible.est_vivant() or _faits >= _pas:
		_s_eteindre()
		return
	_dans -= delta
	if _dans > 0.0:
		return
	_dans += _pas_s
	_faits += 1
	var coup := roundi(float(_total) * _faits / _pas) - _pris
	_pris += coup
	# Debout : une brûlure de trois secondes ne doit pas l'étourdir trois secondes.
	var debout: Variant = _cible.get("encaisse_debout")
	if debout != null:
		_cible.encaisse_debout = true
	get_node("/root/Debug").annoncer_coup(_sort, _lancer)
	CoupDonne.porter(_cible, coup, false)
	if debout != null:
		_cible.encaisse_debout = debout


func _s_eteindre() -> void:
	set_physics_process(false)
	name = "FeuQuiMeurt"
	_flamme.emitting = false
	get_tree().create_timer(S_ETEINT_S, false).timeout.connect(queue_free)


static func _une_flamme(couleur: Color) -> CPUParticles3D:
	var matiere := StandardMaterial3D.new()
	matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	matiere.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	matiere.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	matiere.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	matiere.vertex_color_use_as_albedo = true
	matiere.albedo_texture = FLAMMES
	var carre := QuadMesh.new()
	carre.size = Vector2.ONE * 0.9
	carre.material = matiere
	var fondu := Gradient.new()
	fondu.set_color(0, Color(couleur.lerp(Color(1.0, 1.0, 0.7), 0.3), 0.9))
	fondu.set_color(1, Color(couleur.darkened(0.5), 0.0))
	var flamme := CPUParticles3D.new()
	flamme.mesh = carre
	flamme.amount = 8  # soixante ennemis peuvent brûler ensemble
	flamme.lifetime = S_ETEINT_S
	flamme.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	flamme.emission_sphere_radius = 0.4
	flamme.direction = Vector3.UP
	flamme.spread = 12.0
	flamme.gravity = Vector3.ZERO
	flamme.initial_velocity_min = 0.8
	flamme.initial_velocity_max = 1.6
	flamme.angle_min = -25.0
	flamme.angle_max = 25.0
	flamme.scale_amount_min = 0.6
	flamme.color_ramp = fondu
	flamme.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return flamme
