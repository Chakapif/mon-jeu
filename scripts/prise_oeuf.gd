extends Node3D
## =============================================================================
## prise_oeuf.gd — Ce qu'on fait d'un clic droit avec l'œuf : le prendre, le poser
## =============================================================================
## « lieux » : l'œuf par terre, ou les feux où le poser. Le texte s'affiche au-dessus du
## plus proche, à portée. F marche aussi. Créée par oeuf_de_la_carte.gd.

signal prise(lieu: Node3D)

const Calques := preload("res://scripts/calques.gd")
const ToucheFouiller := preload("res://scripts/touche_fouiller.gd")

var lieux: Array[Node3D] = []

var _portee := 4.0
var _invite := Label3D.new()
var _zone := Area3D.new()
var _f_a_servi := false


func _init(texte := "", portee := 4.0) -> void:
	_portee = portee
	_invite.text = texte
	top_level = true


func _ready() -> void:
	name = "PriseOeuf"
	add_to_group(ToucheFouiller.GROUPE)
	_invite.pixel_size = 0.001
	_invite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_invite.no_depth_test = true
	_invite.fixed_size = true
	_invite.font_size = 32
	_invite.outline_size = 8
	_invite.position.y = 1.5
	_invite.visible = false
	add_child(_invite)
	_zone.name = "Clic"
	_zone.collision_layer = Calques.CLIC_PNJ
	_zone.collision_mask = 0
	_zone.monitoring = false
	var forme := CollisionShape3D.new()
	forme.shape = SphereShape3D.new()
	forme.shape.radius = 0.9
	forme.position.y = 0.5
	_zone.add_child(forme)
	add_child(_zone)


func _process(_delta: float) -> void:
	var pres := _le_plus_proche()
	if pres != null:
		global_position = pres.global_position
	_invite.visible = pres != null and a_portee()


func _le_plus_proche() -> Node3D:
	var heros := get_tree().get_first_node_in_group("joueur") as Node3D
	var choisi: Node3D
	if heros == null:
		return null
	for lieu in lieux:
		if is_instance_valid(lieu) and (choisi == null or lieu.global_position.distance_to(heros.global_position)
				< choisi.global_position.distance_to(heros.global_position)):
			choisi = lieu
	return choisi


func a_portee() -> bool:
	var heros := get_tree().get_first_node_in_group("joueur") as Node3D
	var pres := _le_plus_proche()
	return pres != null and pres.global_position.distance_to(heros.global_position) <= _portee \
		and get_node("/root/Joueur").personnage.est_vivant()


func clic_droit() -> bool:
	if not a_portee():
		return false
	var pres := _le_plus_proche()
	get_node("/root/Debug").noter("oeuf", "l'œuf de dragon, à portée en (%.1f, %.1f, %.1f) : clic droit ou touche" % [
		pres.global_position.x, pres.global_position.y, pres.global_position.z])
	prise.emit(pres)
	return true


func _shortcut_input(evenement: InputEvent) -> void:
	if evenement.is_action_pressed("fouiller"):
		_f_a_servi = clic_droit()


func _unhandled_key_input(evenement: InputEvent) -> void:
	if _f_a_servi and evenement.is_action_pressed("fouiller"):
		_f_a_servi = false
		ToucheFouiller.absorber(self)
