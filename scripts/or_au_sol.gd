extends Node3D
## L'or qu'un voleur perd en courant : on le ramasse en passant dessus, sans rien
## presser. Il trace aussi son chemin. Oublié « DUREE » secondes, il disparaît ; il
## n'est pas dans la sauvegarde.

signal ramasse(montant: int)

const MODELE := preload("res://assets/kaykit/dungeon/Assets/gltf/coin_stack_small.gltf.glb")
const DUREE := 25.0
const PORTEE := 1.6   # m
const TAILLE := 0.55

var montant := 0

var _reste := DUREE


func _ready() -> void:
	var tas := MODELE.instantiate() as Node3D
	tas.scale = Vector3.ONE * TAILLE
	tas.rotation.y = randf() * TAU
	add_child(tas)


func _physics_process(delta: float) -> void:
	_reste -= delta
	if _reste <= 0.0:
		queue_free()
		return
	for heros: Node3D in get_tree().get_nodes_in_group("joueur"):
		if heros.global_position.distance_to(global_position) <= PORTEE:
			set_physics_process(false)
			get_node("/root/Joueur").inventaire.gagner_pieces(montant)
			get_node("/root/Sons").jouer("butin")
			get_node("/root/Debug").noter("butin", "or du voleur ramassé : %d cuivre" % montant)
			ramasse.emit(montant)
			queue_free()
			return
