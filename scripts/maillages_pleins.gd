extends Node
## =============================================================================
## maillages_pleins.gd — Chaque maillage du décor arrête des deux côtés
## =============================================================================
## Posé sur le héros par player.gd (système « decoincer »). Par défaut, Godot n'arrête un corps
## que d'un côté de chaque triangle d'un ConcavePolygonShape3D. Le héros qui se trouve au dos d'un
## triangle, sur une bosse ou contre un rebord, ne peut alors plus bouger du tout : le moteur refuse
## chaque pas, sans dire contre quoi. Vu au bord du village du Nord, à l'église et au nord-ouest.
## Les maillages des fichiers .glb n'ont pas ce réglage : il se met ici, pour tous, dès qu'ils
## entrent dans la carte. Une forme qui doit garder un seul côté le dit : set_meta(UNE_FACE, true).

const UNE_FACE := &"une_face"


func _init() -> void:
	name = "MaillagesPleins"


func _enter_tree() -> void:
	get_tree().node_added.connect(_remplir)


func _exit_tree() -> void:
	get_tree().node_added.disconnect(_remplir)


func _ready() -> void:
	_tout_remplir()
	for i in 3:  # le sol reçoit sa forme après être entré dans la carte
		await get_tree().physics_frame
	_tout_remplir()


func _tout_remplir() -> void:
	for forme in get_tree().root.find_children("*", "CollisionShape3D", true, false):
		_remplir(forme)


func _remplir(noeud: Node) -> void:
	if noeud is CollisionShape3D and noeud.shape is ConcavePolygonShape3D and not noeud.shape.backface_collision \
			and not noeud.has_meta(UNE_FACE):
		noeud.shape.backface_collision = true
