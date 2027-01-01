extends SceneTree
## passage_gel.gd : l'accueil puis la carte d'essai, puis le grand siège, en 1280 x 720, avec photo_passage.gd.
const Cartes := preload("res://scripts/cartes.gd")


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	root.get_node("Sauvegarde").actif = false
	var photo: Node = load("res://outils/fluidite/photo_passage.gd").new()
	root.add_child(photo)
	change_scene_to_file(Cartes.ACCUEIL)
	while current_scene == null or not current_scene.is_node_ready():
		await process_frame
	for i in 30:
		await process_frame
	current_scene._ouvrir("essai")
	await _prete("essai")
	Cartes.aller(self, Cartes.CARTES["grand_siege"]["scene"])
	await _prete("grand_siege")
	print("GEL fin : pause %s, %d arrêts" % [paused, photo._n])
	quit()


func _prete(nom: String) -> void:
	while current_scene == null or current_scene.scene_file_path != Cartes.CARTES[nom]["scene"] or not current_scene.is_node_ready() \
			or root.has_node("PassageDeCarte") or get_nodes_in_group("prechauffage").any(func(n: Node) -> bool: return n is CanvasLayer):
		await process_frame
	await process_frame
