extends SceneTree
## =============================================================================
## photo_histoire_ecran.gd — Ce que le joueur voit de l'histoire, en images
## =============================================================================
##   godot --fixed-fps 60 --path . --resolution 1280x720 -s res://outils/photo_histoire_ecran.gd -- dossier
## Une partie neuve sur la vraie carte d'essai : 1) le titre de la quête 1 en grand ;
## 2) l'objectif à sa place sous la minimap, le repère du but sur la minimap ;
## 3) la page « à venir » de la quête 3. N'écrit que ces images et planche.jpg.

const EcranHistoire := preload("res://scripts/histoire/ecran_histoire.gd")
const TAILLE := Vector2i(1280, 720)

var _dossier := "photos"
var _vues: Array[Image] = []


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	var mots := OS.get_cmdline_user_args()
	if not mots.is_empty():
		_dossier = mots[0]
	DirAccess.make_dir_recursive_absolute(_dossier)
	root.size = TAILLE
	Catalogue.choisir_reglages("essai")
	for systeme in ["vagues", "meteores_boss"]:
		Catalogue.forcer_systeme(systeme, false)
	root.get_node("Joueur").reinitialiser()
	root.get_node("Joueur").personnage.immortel = true
	var carte: Node = load("res://scenes/essai.tscn").instantiate()
	root.add_child(carte)
	current_scene = carte
	await _attendre(1.2)
	var ecran: Node = EcranHistoire.ici(carte)
	print("écran de l'histoire : %s ; titre : %s" % [ecran != null, ecran.annonce_montree() if ecran != null else ""])
	await _prendre("1-titre")
	await _attendre(5.5)
	print("objectif : %s ; but : %s" % [ecran.objectif_ecrit() if ecran != null else "", ecran.ou_aller() if ecran != null else null])
	await _prendre("2-objectif-et-repere")
	if ecran != null:
		ecran.montrer_page_a_venir(3)
	await _attendre(0.3)
	await _prendre("3-page-a-venir")
	_planche()
	quit()


func _attendre(s: float) -> void:
	for i in roundi(s * 60.0):
		await process_frame


func _prendre(nom: String) -> void:
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	_vues.append(image)
	var chemin := _dossier.path_join(nom + ".jpg")
	var erreur := image.save_jpg(chemin, 0.9)
	print("%s : %s" % [chemin, "ok" if erreur == OK else "erreur %d" % erreur])


func _planche() -> void:
	var planche := Image.create(TAILLE.x, (_vues.size() + 1) / 2 * TAILLE.y / 2, false, Image.FORMAT_RGB8)
	for i in _vues.size():
		var vue := _vues[i].duplicate()
		vue.convert(Image.FORMAT_RGB8)
		vue.resize(TAILLE.x / 2, TAILLE.y / 2)
		planche.blit_rect(vue, Rect2i(Vector2i.ZERO, vue.get_size()), Vector2i((i % 2) * TAILLE.x / 2, (i / 2) * TAILLE.y / 2))
	print("planche : %s" % planche.save_jpg(_dossier.path_join("planche.jpg"), 0.9))
