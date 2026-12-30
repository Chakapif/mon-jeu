extends Node
## =============================================================================
## premiers_pas_gestes.gd — Voir le joueur faire ses premiers gestes
## =============================================================================
## Posé par premiers_pas.gd tant qu'il reste une ligne à cocher. Il ne change rien au jeu : il
## écrit au journal, une fois chacun, ce que personne n'y écrivait :
##   [premiers_pas] marche et regarde    il a marché avec ses touches et tourné la vue
##   [premiers_pas] frappe sa cible      le coup est tombé sur l'ennemi qu'il avait choisi
##   [premiers_pas] braise évitée        il était dans le cercle, il n'y est plus au choc
## Une parade est déjà notée par coup_annonce.gd.

const CoupAnnonce := preload("res://scripts/coup_annonce.gd")
const MARCHE_M := 10.0
const TOURNE_DEGRES := 90.0
const SAUT_M := 2.0  # d'une image à l'autre : « Y aller », pas un pas
const PAS := [&"avancer", &"reculer", &"pas_gauche", &"pas_droite"]

var _notes := {}
var _marche := 0.0
var _tourne := 0.0
var _ici := Vector3.INF
var _vue := 0.0
# get_instance_id() du coup annoncé -> le héros a-t-il été dans son cercle ? Par son numéro : un
# ennemi effacé pendant son annonce n'envoie pas « fini », et son numéro s'oublie ici.
var _suivis := {}

@onready var _debug := get_node("/root/Debug")


func _ready() -> void:
	process_mode = PROCESS_MODE_PAUSABLE
	get_node("/root/Joueur").coup_donne.connect(_sur_coup)


func _physics_process(_delta: float) -> void:
	var heros := get_tree().get_first_node_in_group("joueur") as Node3D
	var camera := get_viewport().get_camera_3d()
	if heros == null or camera == null:
		return
	_suivre_les_pas(heros, camera.global_rotation.y)
	_suivre_les_coups(heros)


func _suivre_les_pas(heros: Node3D, vue: float) -> void:
	var fait := heros.global_position.distance_to(_ici) if _ici != Vector3.INF else 0.0
	if fait > SAUT_M:
		_vue = vue
	elif PAS.any(func(action: StringName) -> bool: return Input.is_action_pressed(action)):
		_marche += fait
	_tourne += absf(rad_to_deg(angle_difference(_vue, vue))) if _ici != Vector3.INF else 0.0
	_ici = heros.global_position
	_vue = vue
	if _marche >= MARCHE_M and _tourne >= TOURNE_DEGRES:
		_noter("marche et regarde")


func _suivre_les_coups(heros: Node3D) -> void:
	for numero: int in _suivis.keys():
		if not is_instance_id_valid(numero):
			_suivis.erase(numero)
	for coup: Node in get_tree().get_nodes_in_group(CoupAnnonce.GROUPE):
		if coup.fiche["parable"]:
			continue
		var numero := coup.get_instance_id()
		if not _suivis.has(numero):
			_suivis[numero] = false
			coup.fini.connect(_sur_choc.bind(coup, heros), CONNECT_ONE_SHOT)
		_suivis[numero] = _suivis[numero] or coup.touche(heros.global_position)


func _sur_choc(abattu: bool, coup: Node, heros: Node3D) -> void:
	var dedans: bool = _suivis.get(coup.get_instance_id(), false)
	_suivis.erase(coup.get_instance_id())
	if abattu and dedans and is_instance_valid(heros) and not coup.touche(heros.global_position):
		_noter("braise évitée")


func _sur_coup(cible: Node3D, _sort: String, voulu: int, _pris: int, evite: String, _critique: bool) -> void:
	var heros := get_tree().get_first_node_in_group("joueur")
	if voulu > 0 and evite == "" and heros != null and cible != null and heros.get_node("Ciblage").cible_actuelle() == cible:
		_noter("frappe sa cible")


func _noter(quoi: String) -> void:
	if not _notes.has(quoi):
		_notes[quoi] = true
		_debug.noter("premiers_pas", quoi)
