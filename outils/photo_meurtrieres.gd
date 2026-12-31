extends SceneTree
## =============================================================================
## photo_meurtrieres.gd — Les meurtrières de la Forteresse du Nord, en images (carte d'essai)
## =============================================================================
##   godot --fixed-fps 60 --path . -s res://outils/photo_meurtrieres.gd -- dossier
## Du dedans vers le dehors (au-dessus de la porte ouest, debout puis penché comme quand on
## vise ; dans la niche d'une tour d'angle), puis les tours vues du champ. Puis la planche.

const Cartes := preload("res://scripts/cartes.gd")
const TAILLE := Vector2i(1280, 720)
const DESSINEES := 6
## nom : place de l'œil, point regardé (m, sur la carte).
const VUES := {
	"1-porte-dedans": [Vector3(59.7, 7.8, -10.0), Vector3(20.0, 0.0, -10.0)],
	"2-porte-penche": [Vector3(58.7, 7.8, -10.0), Vector3(20.0, 0.0, -14.0)],
	"3-angle-niche": [Vector3(58.6, 7.8, -29.35), Vector3(20.0, 0.0, -29.35)],
	"4-porte-du-champ": [Vector3(32.0, 4.0, -2.0), Vector3(58.0, 7.0, -10.0)],
	"5-angle-du-champ": [Vector3(36.0, 4.0, -48.0), Vector3(60.0, 7.0, -30.0)],
	"6-tour-du-champ": [Vector3(40.0, 4.0, 16.0), Vector3(58.5, 7.0, 10.0)],
}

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
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == Cartes.CARTES["essai"]["scene"] and i > 10:
			break
	await _attendre(1.0)
	var heros: CharacterBody3D = current_scene.get_node("Player")
	heros.set_physics_process(false)
	heros.global_position = Vector3(60.3, 6.25, 0.0)  # sur le chemin de ronde, hors des vues
	heros.rotation.y = 0.0
	root.get_node("Joueur").personnage.invulnerable = true
	for interface in current_scene.find_children("*", "CanvasLayer", true, false):
		interface.visible = false
	var oeil := Camera3D.new()
	oeil.fov = 70.0
	current_scene.add_child(oeil)
	for nom: String in VUES:
		oeil.global_position = VUES[nom][0]
		oeil.look_at(VUES[nom][1])
		oeil.make_current()
		await _attendre(0.3)
		await _prendre(nom)
	_planche()
	quit()


func _attendre(s: float) -> void:
	for i in roundi(s * 60.0):
		await physics_frame


func _prendre(nom: String) -> void:
	for i in DESSINEES:
		await process_frame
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
