extends "res://scripts/projectile.gd"
## =============================================================================
## fleche_explosive.gd — Une flèche qui se plante, puis explose (#239)
## =============================================================================
## Tirée par combat_joueur.gd comme une autre flèche, si la capacité a une « meche_s »
## (capacites.json). Elle se plante dans ce qu'elle touche, le suit s'il marche, et saute
## au bout de sa mèche, ou plus tôt si on rappuie (frappes_talents.gd). L'explosion seule
## blesse : la flèche ne fait rien de plus à celui qui la porte.
##
## Sans rien toucher, elle retombe en bout de course et se plante dans le sol.
##
## « touches_max » (projectile.gd) : son explosion blesse les plus proches d'abord, parmi
## "atteignables". 0 : tous ceux du groupe.
##
## Allumée (quatre_coups.gd), elle part en éventail. Les flèches d'un même appui partagent
## leur compte : un ennemi n'est soufflé que par une seule.

## Elle vient de se planter.
signal plantee
## Elle explose, juste avant de blesser.
signal sautee(point: Vector3)

const FUMEE := preload("res://assets/effets/particules/smoke_07.png")
const DOUCE := preload("res://scripts/particule_douce.gdshader")
const BRAISE := Color(1.0, 0.55, 0.2)
## Chemin de plus, en mètres, quand elle retombe ; au-delà, c'était un vide.
const CHUTE := 60.0
## La mèche brûle de plus en plus vite, jusqu'à ce facteur.
const ACCELERE := 4.0

var meche := 0.0         # secondes avant qu'elle saute
var recul := 0.0         # mètres, pour tous ceux que l'explosion touche
var met_a_terre := false # ils s'envolent et tombent (mise_a_terre.gd)

var _reste := 0.0
var _plantee := false
var _tombe := false
var _porteur: Node3D:    # l'ennemi où elle est plantée ; mort et retiré, plus personne
	get:
		return _porteur if is_instance_valid(_porteur) else null
var _ecart := Vector3.ZERO
var _etincelles: CPUParticles3D
var _lampe: OmniLight3D


func est_plantee() -> bool:
	return _plantee


## Vrai si [param autre] est partie du même appui.
func du_meme_tir(autre: Node3D) -> bool:
	return fiche.has("lancer") and is_same(fiche["lancer"], autre.fiche.get("lancer"))


func _physics_process(delta: float) -> void:
	if not _plantee:
		super(delta)
		return
	if _porteur != null:
		global_position = _porteur.global_position + _ecart
	_reste -= delta
	var part := 1.0 - clampf(_reste / meche, 0.0, 1.0)
	_etincelles.speed_scale = lerpf(1.0, ACCELERE, part)
	_lampe.light_energy = lerpf(0.4, 2.0, part) * (0.75 + 0.25 * sin(_reste * lerpf(12.0, 45.0, part)))
	if _reste <= 0.0:
		sauter()


## L'explosion, tout de suite. Un mur en protège, comme de la boule de feu.
func sauter() -> void:
	if is_queued_for_deletion():
		return
	queue_free()
	var lancer: Dictionary = fiche.get("lancer", {})
	var souffles: Dictionary = lancer.get("souffles", {})
	get_node("/root/Debug").annoncer_coup(sort, lancer)
	# Avant les blessures : leurs bruits prendraient toute la place (« sons_par_image »).
	sautee.emit(global_position)
	var touches: Array = []
	var blesses := Explosion.blesser_autour(get_parent(), global_position, rayon_explosion,
		degats_explosion, groupe_explosion, null, contre) if touches_max == 0 \
		else Explosion.blesser_les_plus_proches(get_parent(), global_position, rayon_explosion,
		degats_explosion, atteignables.call().filter(func(e: Node3D) -> bool: return not souffles.has(e.get_instance_id())), touches_max, contre)
	for blesse: Array in blesses:
		var ennemi: Node3D = blesse[0]
		souffles[ennemi.get_instance_id()] = true
		touches.append([ennemi, blesse[2], blesse[1]])
		coup_porte.emit(ennemi, blesse[2])
		var controles := Controles.de(ennemi)
		if controles != null and not met_a_terre:
			controles.repousser(ennemi.global_position - global_position, recul)
	if met_a_terre:
		Controles.souffler(touches, global_position, recul, rayon_explosion)
	journaliser(get_tree(), sort, _porteur, touches)


func _frapper(touche: Node, point: Vector3) -> void:
	arrive.emit(point)
	if acharnement > 0.0 and touche.has_method("provoquer"):
		touche.provoquer(acharnement)
	_plantee = true
	_reste = meche
	global_position = point
	if touche.is_in_group(groupe_explosion):
		_porteur = touche
		_ecart = point - _porteur.global_position
	plantee.emit()


# Elle retombe devant elle au lieu de disparaître en l'air.
func _au_bout() -> void:
	if _tombe:
		super()
		return
	_tombe = true
	cible = null
	portee = parcouru + CHUTE
	direction = (direction + Vector3.DOWN * 1.5).normalized()
	_orienter()


# À la place de la boule de feu : une mèche allumée derrière la pointe.
func _ajouter_boule() -> void:
	var grain := QuadMesh.new()
	grain.size = Vector2.ONE * 0.05
	var chaud := StandardMaterial3D.new()
	chaud.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	chaud.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	chaud.albedo_color = BRAISE
	grain.material = chaud
	_etincelles = _brindilles(grain, 9, 0.5)
	_etincelles.gravity = Vector3(0.0, -4.0, 0.0)
	_etincelles.initial_velocity_max = 2.2
	var voile := QuadMesh.new()
	voile.size = Vector2.ONE * 0.35
	var douce := ShaderMaterial.new()
	douce.shader = DOUCE
	douce.set_shader_parameter("image", FUMEE)
	voile.material = douce
	var fumee := _brindilles(voile, 10, 0.9)
	fumee.gravity = Vector3(0.0, 0.8, 0.0)
	fumee.color = Color(0.45, 0.42, 0.40, 0.5)
	_lampe = OmniLight3D.new()
	_lampe.light_color = BRAISE
	_lampe.light_energy = 0.4
	_lampe.omni_range = 3.5
	add_child(_lampe)


func _brindilles(forme: Mesh, nombre: int, duree: float) -> CPUParticles3D:
	var particules := CPUParticles3D.new()
	particules.mesh = forme
	particules.amount = nombre
	particules.lifetime = duree
	particules.local_coords = false
	particules.spread = 60.0
	particules.direction = Vector3.UP
	particules.initial_velocity_min = 0.4
	particules.initial_velocity_max = 0.9
	particules.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(particules)
	return particules
