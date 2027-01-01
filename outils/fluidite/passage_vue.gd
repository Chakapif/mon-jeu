extends SceneTree
## passage_vue.gd -- <dossier> : avec un vrai écran, ce que voit le joueur en entrant au grand siège, puis s'il est parti ailleurs.
const Cartes := preload("res://scripts/cartes.gd")
const Passage := preload("res://scripts/passage_de_carte.gd")
var _d := ""


func _initialize() -> void:
	_lancer.call_deferred()


func _photo(nom: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg(_d.path_join(nom + ".jpg"), 0.8)
	print("VUE %s : pause %s, écran %s" % [nom, paused, root.has_node("PassageDeCarte")])


func _lancer() -> void:
	_d = OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute(_d)
	root.get_node("Sauvegarde").actif = false
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	await _prete("essai")
	print("VUE la fenêtre a la main : %s ; on attendrait : %s" % [root.has_focus(), not Passage.joueur_la.call(root)])
	await _photo("1-avant")
	var la := [false]
	Passage.joueur_la = func(_f: Window) -> bool: return la[0]
	Cartes.aller(self, Cartes.CARTES["grand_siege"]["scene"])
	await process_frame
	await process_frame
	await _photo("2-ecran-avant-l-image-figee")
	while not (root.has_node("PassageDeCarte") and root.get_node("PassageDeCarte")._texte.text == Passage.Mots.dire("attend")):
		await process_frame
	await process_frame
	await _photo("3-joueur-parti")
	la[0] = true
	var debut := Time.get_ticks_msec()
	await _prete("grand_siege")
	print("VUE rendu au joueur %.1f s après son retour" % ((Time.get_ticks_msec() - debut) / 1000.0))
	await _photo("4-jeu-rendu")
	quit()


func _prete(nom: String) -> void:
	while current_scene == null or current_scene.scene_file_path != Cartes.CARTES[nom]["scene"] or not current_scene.is_node_ready() \
			or root.has_node("PassageDeCarte") or get_nodes_in_group("prechauffage").any(func(n: Node) -> bool: return n is CanvasLayer):
		await process_frame
	await process_frame
