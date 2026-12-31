extends SceneTree
## =============================================================================
## photo_touches.gd — Échap > Options > Touches, en photo, un échange proposé
## =============================================================================
##   godot --path . --resolution 1280x720 -s res://outils/photo_touches.gd -- <dossier>
## Carte d'essai, l'arme déjà eue en main (son thème se montre), Journal changé pour K,
## puis K demandé pour la Carte : la page dit le conflit et propose d'échanger.
## Écrit <dossier>/touches.jpg. Le fichier de touches du joueur n'est pas touché.

const TAILLE := Vector2i(1280, 720)
const FICHIER := "user://photo_touches.cfg"


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	var mots := OS.get_cmdline_user_args()
	var dossier: String = mots[0] if not mots.is_empty() else "photos"
	DirAccess.make_dir_recursive_absolute(dossier)
	root.size = TAILLE
	root.get_node("Sauvegarde").actif = false
	var touches := root.get_node("Touches")
	var du_joueur: String = touches.chemin
	touches.chemin = FICHIER
	DirAccess.remove_absolute(FICHIER)
	touches.charger()
	touches.voir("arme")
	Catalogue.choisir_reglages("essai")
	change_scene_to_file("res://scenes/essai.tscn")
	for i in 1500:
		await process_frame
		if current_scene != null and current_scene.is_node_ready() and i > 60:
			break
	await _attendre(3.0)
	var menu := current_scene.find_child("MenuPause", true, false)
	menu.ouvrir()
	menu.montrer_les_options(true)
	await _attendre(0.3)
	(menu.find_child("Options", true, false).get_node("Touches") as Button).pressed.emit()
	await _attendre(0.3)
	var page := menu.find_child("PageTouches", true, false)
	page.choisir_le_theme("fenetres")
	await _attendre(0.2)
	var k := InputEventKey.new()
	k.physical_keycode = KEY_K
	page.attendre("journal")
	page.prendre("journal", k)
	await _attendre(0.2)
	page.attendre("carte")
	page.prendre("carte", k)
	await _attendre(0.5)
	var chemin := dossier.path_join("touches.jpg")
	var image := root.get_texture().get_image()
	print("%s : %s ; message : %s" % [chemin, "ok" if image.save_jpg(chemin, 0.9) == OK else "erreur",
		(page.get_node("Message") as Label).text])
	page.annuler()
	DirAccess.remove_absolute(FICHIER)
	touches.chemin = du_joueur
	quit()


func _attendre(s: float) -> void:
	var fin := Time.get_ticks_msec() + int(s * 1000.0)
	while Time.get_ticks_msec() < fin:
		await process_frame
