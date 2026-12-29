extends Node
## =============================================================================
## elan_charge.gd — Ce qu'on voit pendant la charge du chevalier (#239)
## =============================================================================
## Enfant de pouvoirs.gd ou de sorts_talents.gd. Le héros court penché en avant,
## soulève la poussière, et l'image s'ouvre un peu : on sent la vitesse. Affichage
## seulement ; chiffres dans capacites.json ("champ_camera", "penche_degres").
##
## Rien n'est à annuler : à chaque image, on va vers « en charge » ou vers « comme
## avant ». Mort, étourdissement ou tenue changée, tout se remet donc seul.

const Effets := preload("res://scripts/effets_sorts.gd")
const DEPART_S := 0.12
const RETOUR_S := 0.25

## Faux : l'appelant montre sa propre poussière.
var avec_poussiere := true

var _part := 0.0       # 0 : comme avant, 1 : en pleine charge
var _fiche := {}       # la capacité, gardée pour le retour
var _champ_normal := 0.0

var _pouvoirs: Node
var _joueur: CharacterBody3D
var _chevalier: Node3D
var _camera: Camera3D
var _poussiere: CPUParticles3D


func _ready() -> void:
	name = "ElanCharge"
	_pouvoirs = get_parent()
	_joueur = _pouvoirs.get_parent().get_parent()
	_chevalier = _joueur.get_node("Knight")
	_camera = _joueur.get_node("CameraPivot").find_children("*", "Camera3D", true, false)[0]
	if avec_poussiere:
		_creer_la_poussiere.call_deferred()


func _process(delta: float) -> void:
	var en_charge: bool = _pouvoirs.en_charge()
	if _poussiere != null:
		_poussiere.emitting = en_charge and _joueur.is_on_floor()
	if en_charge and _part == 0.0:
		_fiche = _pouvoirs.capacite_de_charge()
		_champ_normal = _camera.fov
	elif not en_charge and _part == 0.0:
		return
	_part = move_toward(_part, 1.0 if en_charge else 0.0, delta / (DEPART_S if en_charge else RETOUR_S))
	_camera.fov = _champ_normal + float(_fiche["champ_camera"]) * _part
	if not _joueur.get_node("VolPlane").actif():  # en vol, c'est lui qui penche le héros
		_chevalier.rotation.x = deg_to_rad(float(_fiche["penche_degres"])) * _part


func _creer_la_poussiere() -> void:
	var grain := BoxMesh.new()
	grain.size = Vector3.ONE * 0.28
	grain.material = Effets._matiere(Color(0.62, 0.55, 0.42, 0.55))
	_poussiere = CPUParticles3D.new()
	_poussiere.name = "PoussiereDeCharge"
	_poussiere.mesh = grain
	_poussiere.amount = 48
	_poussiere.lifetime = 0.7
	_poussiere.emitting = false
	_poussiere.local_coords = false  # elle reste où elle est née, derrière lui
	_poussiere.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_poussiere.position.y = 0.15
	_poussiere.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_poussiere.emission_sphere_radius = 0.5
	_poussiere.direction = Vector3.UP
	_poussiere.spread = 70.0
	_poussiere.gravity = Vector3(0.0, -1.5, 0.0)
	_poussiere.initial_velocity_min = 0.6
	_poussiere.initial_velocity_max = 2.0
	_poussiere.scale_amount_min = 0.4
	_joueur.add_child(_poussiere)
