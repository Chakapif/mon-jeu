extends Node
## =============================================================================
## cadre_de_dialogue.gd — Voir le visage de celle à qui l'on parle
## =============================================================================
## Posé par vagues_chateau.gd pour Luthien seulement. En lui parlant de face, le héros
## la cache : la caméra glisse un peu de côté, puis revient. Dès que le joueur tourne
## la vue lui-même, elle ne la touche plus.

const DE_COTE := deg_to_rad(32.0)
const DUREE := 0.4  # secondes

var _dialogue: Node
var _pnj: Node3D
var _vue: Node3D
var _voulu := 0.0
var _fait := 0.0         # ce que cette caméra a déjà tourné
var _attendue := 0.0     # l'angle laissé à la dernière image


func _init(dialogue: Node, pnj: Node3D, vue: Node3D) -> void:
	name = "CadreDeDialogue"
	_dialogue = dialogue
	_pnj = pnj
	_vue = vue


func _ready() -> void:
	_dialogue.panneau.visibility_changed.connect(_sur_dialogue)


func _sur_dialogue() -> void:
	if not _dialogue.est_ouvert():
		_voulu = 0.0
	elif _dialogue._interlocuteur == _pnj and _fait == 0.0:
		_voulu = DE_COTE
		_attendue = _vue.rotation.y


func _process(delta: float) -> void:
	if _fait == _voulu:
		return
	if absf(angle_difference(_attendue, _vue.rotation.y)) > 0.01:
		_fait = 0.0  # le joueur a repris la vue : elle est à lui
		_voulu = 0.0
		return
	var suite := move_toward(_fait, _voulu, DE_COTE / DUREE * delta)
	_vue.tourner(suite - _fait, 0.0, false)
	_fait = suite
	_attendue = _vue.rotation.y
