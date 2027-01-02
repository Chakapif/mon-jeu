extends SceneTree
## regarder.gd — Ouvre la vraie carte des châteaux avec le vrai paquet, prend des photos et mesure.
##   godot --path . --resolution 1280x720 -s res://outils/carte_chateaux/regarder.gd -- --paquet=<dossier> --vers=<dossier>
## <dossier> contient carte-chateaux.pck et notes-courantes.json. Pour chaque modèle : devant, pendant qu'on lui
## parle, et de loin. Aucune réponse n'est écrite dans les vraies parties. Sort en code 1 s'il manque quelque chose.

const Classement := preload("res://scripts/carte_chateaux/classement.gd")
const Reponses := preload("res://scripts/carte_chateaux/reponses.gd")

var _vers := ""


func _initialize() -> void:
	_tout.call_deferred()


func _tout() -> void:
	root.get_node("Sauvegarde").actif = false
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--paquet="):
			Classement.dossiers = [argument.trim_prefix("--paquet=")]
		elif argument.begins_with("--vers="):
			_vers = argument.trim_prefix("--vers=")
	DirAccess.make_dir_recursive_absolute(_vers)
	Reponses.chemin = _vers.path_join("reponses.jsonl")
	var avant := Time.get_ticks_msec()
	change_scene_to_file("res://scenes/mondes/chateaux.tscn")
	await _images(20)
	var carte := current_scene
	print("carte ouverte en %d ms" % (Time.get_ticks_msec() - avant))
	if carte.allee == null:
		print("ERREUR : rien à montrer")
		await _photo("manque")
		quit(1)
		return
	for place: Node3D in carte.allee.places:
		var nom := str(place.fiche["id"])
		carte.visite.aller(0) if place == carte.allee.regarde else carte.visite.aller(1)
		for i in 1200:
			if place.prete() or place.erreur != "":
				break
			await process_frame
		await _images(30)
		print("%s : %s ; images sur la carte graphique %.0f Mo, maillages %.0f Mo, %d dessins, %d triangles à l'écran" % [nom,
			"en place" if place.prete() else "ERREUR " + place.erreur,
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED) / 1e6,
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_BUFFER_MEM_USED) / 1e6,
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])
		await _photo(nom + "-devant")
		carte.get_node("Dialogue")._ouvrir(carte.allee.quelqu_un(place))
		await _images(5)
		carte.fenetre.noter(7)
		await _images(5)
		await _photo(nom + "-parle")
		carte.fenetre.fermer()
		carte.visite.basculer_de_loin()
		await _images(10)
		await _photo(nom + "-loin")
		carte.visite.basculer_de_loin()
	print("réponses écrites : ", FileAccess.get_file_as_string(Reponses.chemin).count("\n"))
	quit(0)


func _images(combien: int) -> void:
	for i in combien:
		await process_frame


func _photo(nom: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_vers.path_join(nom + ".png"))
