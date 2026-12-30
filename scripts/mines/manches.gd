extends Node3D
## =============================================================================
## manches.gd — Ce qui entoure les manches des mines
## =============================================================================
## Les manches elles-mêmes sont dans vagues_chateau.gd (nœud ../Vagues), le nain qui les
## lance aussi. Ici : les trois premiers gobelins, derrière la porte, tant que la première
## quête n'est pas finie.

const Apparition := preload("res://scripts/apparition.gd")
const Lieu := preload("res://scripts/mines/lieu.gd")
const PREMIERE := "quete_premiers_os"
const PREMIERS := {"gobelin_1": "gobelin_des_mines", "gobelin_2": "gobelin_des_mines", "gobelin_3": "gobelin_des_mines"}

var _premiers: Array[Node3D] = []

@onready var _quetes: GestionnaireQuetes = get_node("/root/Joueur").quetes


func _ready() -> void:
	_quetes.change.connect(_poser_les_premiers, CONNECT_DEFERRED)
	_poser_les_premiers()


func _poser_les_premiers() -> void:
	if not _premiers.is_empty() or _quetes.situation(PREMIERE) not in ["a_donner", "en_cours"]:
		return
	for id: String in PREMIERS:
		var gobelin := Apparition.creer(PREMIERS[id])
		gobelin.position = Lieu.place(id)
		gobelin.set_meta("poste_bulle", true)  # pas de réapparition (ennemi.gd)
		gobelin.mort.connect(_enterrer.bind(gobelin))
		_premiers.append(gobelin)
		add_child(gobelin)


func _enterrer(gobelin: Node3D) -> void:
	_premiers.erase(gobelin)
	get_tree().create_timer(gobelin.duree_cadavre).timeout.connect(gobelin.queue_free)
