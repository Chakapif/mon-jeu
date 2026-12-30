extends SceneTree
## La même vue du camp de la carte d'essai à chaque niveau de « Qualité de l'image »
## (reglages_image.json, « largeur »), pour comparer les deux rendus. Une fenêtre de 1920 :
##   godot --path . --resolution 1920x1080 --rendering-method <rendu> -s res://outils/rendu/qualite.gd -- <dossier>
## Écrit une image par niveau et une ligne « QUALITE » : niveau, échelle demandée et lue, mode.

const CARTE := "res://scenes/essai.tscn"
const NIVEAUX := "res://scripts/bdd/data/reglages_image.json"


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	var dossier := OS.get_cmdline_user_args()[0]
	root.size = Vector2i(1920, 1080)
	Catalogue.choisir_reglages("essai")
	change_scene_to_file(CARTE)
	while current_scene == null or current_scene.scene_file_path != CARTE:
		await process_frame
	for i in 120:
		await process_frame
	for calque: CanvasLayer in root.find_children("*", "CanvasLayer", true, false):
		calque.visible = false
	var niveaux: Array = JSON.parse_string(FileAccess.get_file_as_string(NIVEAUX))["finesses"]
	for n: Dictionary in niveaux:
		var largeur := float(n.get("largeur", 0))
		var echelle := clampf(largeur / float(root.size.x), 0.25, 1.0) if largeur > 0.0 else 1.0
		root.scaling_3d_scale = echelle
		for i in 20:
			await process_frame
		await RenderingServer.frame_post_draw
		var chemin := dossier.path_join("qualite_%s.jpg" % n["id"])
		var e := root.get_texture().get_image().save_jpg(chemin, 0.92)
		print("QUALITE %s (%s) : échelle %.3f demandée, %.3f lue, mode %d, rendu %s, %s" % [n["id"], n["nom"], echelle,
			root.scaling_3d_scale, root.scaling_3d_mode, RenderingServer.get_current_rendering_method(), "ok" if e == OK else "erreur %d" % e])
	quit()
