extends Node3D
## =========================================================================
## vol_plane.gd — Saut du tremplin puis vol plané
## =========================================================================
## Nœud "VolPlane" du joueur. tremplin.gd appelle decoller() ; tant que
## actif() est vrai, player.gd lui laisse tout le déplacement (avancer()).
##
## Montée droite vers le haut, puis vol plané : vitesse constante, perte
## d'altitude régulière. La direction suit les touches de course, ou la caméra
## si aucune n'est tenue. Le vol finit en touchant le sol, un toit, l'eau ou un
## obstacle de face, avec la touche de saut, à la mort, ou si le joueur est
## déplacé (partie chargée, retour au départ). Ensuite la chute est normale.
##
## Toutes les valeurs sont dans bdd/data/vol.json.

## Vrai au décollage, faux à la fin du vol.
signal vol_change(en_vol: bool)

enum Etat { SOL, MONTEE, PLANE }

const CHEMIN_REGLAGES := "res://scripts/bdd/data/vol.json"
const CLIP := "Jump_Idle"
## Au-delà, en une image, le joueur a été déplacé par autre chose que le vol.
const SAUT_DE_POSITION := 3.0
## Moins que DEPLACEMENT_MINIMAL pendant DUREE_BLOCAGE : le joueur est coincé.
const DUREE_BLOCAGE := 0.6
const DEPLACEMENT_MINIMAL := 0.5

var reglages: Dictionary
var etat := Etat.SOL
## Où le vol a commencé : c'est ce point que la sauvegarde garde en vol.
var point_de_depart: Vector3

var _cap := 0.0        # direction du vol (rotation.y du chevalier)
var _vitesse := 0.0    # vitesse horizontale en vol plané
var _derniere_position: Vector3
var _repere: Vector3
var _temps_repere := 0.0
var _chute_surveillee := false
var _recul := 0.0
var _voile: MeshInstance3D
var _vent: CPUParticles3D

@onready var _joueur: CharacterBody3D = get_parent()


func _ready() -> void:
	reglages = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN_REGLAGES))
	_joueur.get_node("StatsVitales").pv_change.connect(func(pv: int, _maximum: int) -> void:
		if pv <= 0:
			arreter()
			_chute_surveillee = false)
	_creer_voile()
	_creer_vent()
	_charger_clip.call_deferred()


func actif() -> bool:
	return etat != Etat.SOL


## Projette le joueur en l'air, à [member reglages] « hauteur_saut ».
func decoller() -> void:
	if actif() or not _joueur.get_node("CombatJoueur").est_vivant():
		return
	_joueur.get_node("CombatJoueur").interrompre()
	etat = Etat.MONTEE
	_chute_surveillee = false
	_joueur.velocity = Vector3(0.0,
		sqrt(2.0 * _joueur.gravite * reglages["hauteur_saut"]), 0.0)
	var devant := -_camera().global_basis.z
	_cap = atan2(devant.x, devant.z)
	_derniere_position = _joueur.global_position
	point_de_depart = _joueur.global_position
	_jouer_clip()
	vol_change.emit(true)


## Finit le vol ; le joueur retombe ou reprend pied.
func arreter() -> void:
	if not actif():
		return
	etat = Etat.SOL
	_chute_surveillee = true
	_repere = _joueur.global_position
	_temps_repere = 0.0
	_voile.visible = false
	_vent.emitting = false
	var chevalier: Node3D = _joueur.get_node("Knight")
	chevalier.rotation.x = 0.0
	chevalier.rotation.z = 0.0
	_joueur.reprendre_animation()
	vol_change.emit(false)


## Une image de vol. Appelée par player.gd tant que actif() est vrai.
func avancer(delta: float) -> void:
	if _joueur.global_position.distance_to(_derniere_position) > SAUT_DE_POSITION:
		_joueur.velocity = Vector3.ZERO
		arreter()
		return
	var voulue := _direction_voulue()
	var ancien_cap := _cap
	_cap = rotate_toward(_cap, atan2(voulue.x, voulue.z),
		deg_to_rad(reglages["virage_degres_par_seconde"]) * delta)
	var devant := Vector3(sin(_cap), 0.0, cos(_cap))

	if etat == Etat.MONTEE:
		var touches := _direction_des_touches() * float(reglages["vitesse_montee"])
		_joueur.velocity = Vector3(touches.x,
			_joueur.velocity.y - _joueur.gravite * delta, touches.z)
		if _joueur.velocity.y <= 0.0:
			_planer()
	else:
		if Input.is_action_just_pressed("sauter"):
			arreter()
			return
		_vitesse = move_toward(_vitesse, reglages["vitesse_plane"],
			reglages["acceleration_plane"] * delta)
		_joueur.velocity = Vector3(devant.x * _vitesse,
			move_toward(_joueur.velocity.y, -float(reglages["chute_par_seconde"]),
				_joueur.gravite * delta),
			devant.z * _vitesse)

	_joueur.move_and_slide()
	_derniere_position = _joueur.global_position
	# À l'atterrissage, le héros garde la direction du vol.
	_joueur.cap = _cap
	_pencher(ancien_cap, delta)
	if etat == Etat.PLANE and (_joueur.is_on_floor() or _dans_l_eau()
			or _heurte_de_face(devant) or _coince(delta)):
		arreter()


func _planer() -> void:
	etat = Etat.PLANE
	_vitesse = Vector2(_joueur.velocity.x, _joueur.velocity.z).length()
	_repere = _joueur.global_position
	_temps_repere = 0.0
	_voile.visible = true
	_vent.emitting = true


# Après le vol : un joueur resté en l'air sans bouger est décroché.
func _physics_process(delta: float) -> void:
	if not _chute_surveillee:
		return
	if _joueur.is_on_floor():
		_chute_surveillee = false
	elif _coince(delta):
		var ecart := Vector3.UP
		if _joueur.get_slide_collision_count() > 0:
			ecart += _joueur.get_slide_collision(0).get_normal()
		_joueur.global_position += ecart * 0.5
		_joueur.velocity = Vector3.ZERO


# La caméra recule en vol, sans toucher au zoom choisi à la molette.
func _process(delta: float) -> void:
	var voulu: float = reglages["recul_camera"] if actif() else 0.0
	if _recul == voulu:
		return
	var recul := move_toward(_recul, voulu, reglages["vitesse_recul_camera"] * delta)
	var bras: SpringArm3D = _joueur.get_node("CameraPivot/PitchPivot/SpringArm3D")
	bras.spring_length = maxf(bras.spring_length + recul - _recul, 2.0)
	_recul = recul


func _camera() -> Camera3D:
	return _joueur.get_node("CameraPivot/PitchPivot/SpringArm3D/Camera3D")


# Les touches de course, rapportées à la caméra ; nulle si aucune n'est tenue.
func _direction_des_touches() -> Vector3:
	var base := _camera().global_basis
	var devant := Vector3(-base.z.x, 0.0, -base.z.z).normalized()
	var droite := Vector3(base.x.x, 0.0, base.x.z).normalized()
	return (devant * Input.get_axis("reculer", "avancer")
		+ droite * Input.get_axis("pas_gauche", "pas_droite")).normalized()


func _direction_voulue() -> Vector3:
	var touches := _direction_des_touches()
	if touches != Vector3.ZERO:
		return touches
	var devant := -_camera().global_basis.z
	return Vector3(devant.x, 0.0, devant.z).normalized()


func _dans_l_eau() -> bool:
	var eau := _joueur.get_node_or_null("../Terrain/Eau") as MeshInstance3D
	return eau != null \
		and _joueur.global_position.y <= eau.global_position.y + eau.mesh.get_aabb().position.y


# Un obstacle pris de face arrête le vol ; effleuré, on glisse le long.
func _heurte_de_face(devant: Vector3) -> bool:
	for i in _joueur.get_slide_collision_count():
		var normale := _joueur.get_slide_collision(i).get_normal()
		var plate := Vector3(normale.x, 0.0, normale.z)
		if absf(normale.y) < 0.7 and devant.dot(-plate.normalized()) > 0.6:
			return true
	return false


func _coince(delta: float) -> bool:
	_temps_repere += delta
	if _temps_repere < DUREE_BLOCAGE:
		return false
	var bloque := _joueur.global_position.distance_to(_repere) < DEPLACEMENT_MINIMAL
	_repere = _joueur.global_position
	_temps_repere = 0.0
	return bloque


func _pencher(ancien_cap: float, delta: float) -> void:
	var virage := angle_difference(ancien_cap, _cap) / delta \
		/ deg_to_rad(reglages["virage_degres_par_seconde"])
	var poids := clampf(8.0 * delta, 0.0, 1.0)
	var chevalier: Node3D = _joueur.get_node("Knight")
	chevalier.rotation.y = lerp_angle(chevalier.rotation.y, _cap, poids)
	var inclinaison := 0.0
	var roulis := 0.0
	if etat == Etat.PLANE:
		inclinaison = deg_to_rad(reglages["inclinaison_degres"])
		roulis = -virage * deg_to_rad(reglages["roulis_degres"])
	chevalier.rotation.x = lerpf(chevalier.rotation.x, inclinaison, poids)
	chevalier.rotation.z = lerpf(chevalier.rotation.z, roulis, poids)
	rotation = Vector3(0.0, chevalier.rotation.y, chevalier.rotation.z)


func _charger_clip() -> void:
	AnimationsKayKit.charger(_joueur.get_node("AnimationPlayer"),
		_joueur.get_node("Knight"), "vol", [CLIP], [CLIP])


func _jouer_clip() -> void:
	var lecteur: AnimationPlayer = _joueur.get_node("AnimationPlayer")
	if lecteur.has_animation("vol/" + CLIP):
		lecteur.play("vol/" + CLIP, 0.15)


# Une aile en toile au-dessus du dos, pointe en avant.
func _creer_voile() -> void:
	var toile := PrismMesh.new()
	toile.size = Vector3(3.0, 1.5, 0.05)
	var matiere := StandardMaterial3D.new()
	matiere.albedo_color = Color(0.75, 0.15, 0.12)
	matiere.cull_mode = BaseMaterial3D.CULL_DISABLED
	toile.material = matiere
	_voile = MeshInstance3D.new()
	_voile.mesh = toile
	_voile.position = Vector3(0.0, 2.2, 0.3)
	_voile.rotation.x = deg_to_rad(90.0)
	_voile.visible = false
	add_child(_voile)


# Quelques traits d'air qui filent vers l'arrière.
func _creer_vent() -> void:
	var trait_air := BoxMesh.new()
	trait_air.size = Vector3(0.02, 0.02, 0.9)
	var matiere := StandardMaterial3D.new()
	matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	matiere.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	matiere.albedo_color = Color(1.0, 1.0, 1.0, 0.45)
	trait_air.material = matiere
	_vent = CPUParticles3D.new()
	_vent.mesh = trait_air
	_vent.amount = 24
	_vent.lifetime = 0.4
	_vent.local_coords = true
	_vent.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_vent.emission_box_extents = Vector3(3.0, 1.5, 1.0)
	_vent.direction = Vector3(0.0, 0.0, -1.0)
	_vent.spread = 0.0
	_vent.gravity = Vector3.ZERO
	_vent.initial_velocity_min = 14.0
	_vent.initial_velocity_max = 18.0
	_vent.position = Vector3(0.0, 1.0, 3.0)
	_vent.emitting = false
	add_child(_vent)
