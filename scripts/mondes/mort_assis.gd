extends StaticBody3D
## =============================================================================
## mort_assis.gd — Un mort qui parle : une phrase par clic droit
## =============================================================================
## Phrases, portée et durée dans la donnée du monde (« mort_assis »). Il ne vend
## rien, ne donne rien : il dit comment se bat ce qui l'a tué.

signal a_parle(numero: int)

const ToucheFouiller := preload("res://scripts/touche_fouiller.gd")
const Calques := preload("res://scripts/calques.gd")

var reglages: Dictionary
var _prochaine := 0
var _invite: Label3D


func _ready() -> void:
	add_to_group(ToucheFouiller.GROUPE)
	collision_layer = Calques.CLIC_PNJ | Calques.DECOR
	var porte := CollisionShape3D.new()
	var boite := BoxShape3D.new()
	boite.size = Vector3(0.9, 1.3, 0.9)
	porte.shape = boite
	porte.position.y = 0.65
	add_child(porte)
	_invite = Label3D.new()
	_invite.text = ToucheFouiller.invite("écouter le mort")
	_invite.font_size = 32
	_invite.outline_size = 8
	_invite.pixel_size = 0.001
	_invite.fixed_size = true
	_invite.no_depth_test = true
	_invite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_invite.position.y = 1.7
	_invite.visible = false
	add_child(_invite)


func _process(_delta: float) -> void:
	_invite.visible = a_portee()


func a_portee() -> bool:
	var heros := get_tree().get_first_node_in_group("joueur") as Node3D
	return heros != null and heros.global_position.distance_to(global_position) <= float(reglages["portee_m"])


func clic_droit() -> bool:
	if not a_portee():
		return false
	var phrases: Array = reglages["phrases"]
	get_tree().get_first_node_in_group("joueur").get_node("Ciblage").message(
		"« %s »" % phrases[_prochaine], float(reglages["duree_s"]))
	get_node("/root/Debug").noter("gnipa", "le mort du navire parle : phrase %d sur %d" % [_prochaine + 1, phrases.size()])
	a_parle.emit(_prochaine)
	_prochaine += 1
	if _prochaine >= phrases.size():
		_prochaine = int(reglages["reprend_a"])
	return true


func _unhandled_key_input(evenement: InputEvent) -> void:
	if evenement.is_action_pressed("fouiller") and a_portee() and clic_droit():
		ToucheFouiller.absorber(self)
