extends SceneTree
## =============================================================================
## photo_menus.gd — Les menus et les fenêtres, tels que le joueur les voit
## =============================================================================
##   godot --path . -s res://outils/photo_menus.gd -- dossier [accueil echap carte marchand_pnj_marchand melusine…]
## Dans <dossier> : accueil.jpg, puis sur la carte d'essai echap.jpg, carte.jpg, une
## marchand_<pnj>.jpg par marchand et melusine.jpg. Pour juger leur style ; ne change rien
## au jeu et n'écrit aucune sauvegarde. Il faut un écran, même virtuel.

const Cartes := preload("res://scripts/cartes.gd")
const TAILLE := Vector2i(1280, 720)
const MELUSINE := "pnj_enchanteresse"

var _dossier := ""
var _voulues := PackedStringArray()  # vide : toutes


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	var mots := OS.get_cmdline_user_args()
	_dossier = mots[0] if not mots.is_empty() else "photos_menus"
	_voulues = mots.slice(1)
	DirAccess.make_dir_recursive_absolute(_dossier)
	root.size = TAILLE
	root.get_node("Sauvegarde").actif = false
	if _voulue("accueil"):
		await _ouvrir(Cartes.ACCUEIL)
		await _attendre(1.0)
		await _photographier("accueil")
	Catalogue.choisir_reglages("essai")
	var carte: String = Cartes.CARTES["essai"]["scene"]
	await _ouvrir(carte)
	await _attendre(3.0)
	for ennemi in get_nodes_in_group("ennemis"):
		ennemi.queue_free()
	var scene := current_scene
	if _voulue("echap"):
		var menu: Node = scene.get_node("MenuPause")
		menu.ouvrir()
		await _photographier("echap")
		menu.fermer()
	if _voulue("carte"):
		var grande: Node = scene.get_node("Carte")
		grande.ouvrir()
		await _photographier("carte")
		grande.fermer()
	var boutique: Node = scene.get_node("Boutique")
	for pnj: Node in get_nodes_in_group("pnj_amicaux"):
		if pnj.est_marchand() and _voulue("marchand_" + str(pnj.id_pnj)):
			await _approcher(pnj)
			boutique.ouvrir(pnj)
			await _photographier("marchand_" + str(pnj.id_pnj))
			boutique.fermer()
	var lieu := scene.get_node_or_null("Essais/Enchanteresse")
	var elle := get_nodes_in_group("pnj_amicaux").filter(func(p: Node) -> bool: return p.id_pnj == MELUSINE)
	if _voulue("melusine") and lieu != null and not elle.is_empty():
		var fenetre: Node = lieu.get_node("Fenetre")
		await _approcher(elle[0])
		fenetre.ouvrir(elle[0])
		await _photographier("melusine")
		fenetre.fermer()
	elif _voulue("melusine"):
		print("pas de Mélusine sur cette carte")
	quit()


func _ouvrir(chemin: String) -> void:
	change_scene_to_file(chemin)
	while current_scene == null or current_scene.scene_file_path != chemin:
		await process_frame


func _voulue(nom: String) -> bool:
	return _voulues.is_empty() or nom in _voulues


# Une fenêtre de personnage se ferme si le héros s'éloigne : il se met à côté de lui.
func _approcher(pnj: Node3D) -> void:
	current_scene.get_node("Player").global_position = pnj.global_position + Vector3(0.0, 0.5, 2.2)
	await _attendre(0.5)


func _photographier(nom: String) -> void:
	for i in 6:
		await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	image.convert(Image.FORMAT_RGB8)
	var chemin := _dossier.path_join(nom + ".jpg")
	image.save_jpg(chemin, 0.88)
	print("photo : ", chemin)


func _attendre(secondes: float) -> void:
	for i in ceili(secondes * 60.0):
		await process_frame
