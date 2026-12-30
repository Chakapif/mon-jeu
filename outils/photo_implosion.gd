extends SceneTree
## =============================================================================
## photo_implosion.gd — L'implosion de Sauron efface-t-elle le sol ? (en images)
## =============================================================================
##   godot --fixed-fps 60 --path . -s res://outils/photo_implosion.gd -- dossier
## Sur la carte d'essai, le vrai combat (/phase 1) puis l'entraînement (/boucle implosion) :
## une vue de haut pendant l'annonce, et une juste après le coup. Écrit ces images et une
## planche qui les réunit (planche.jpg), et dit au journal ce qui reste de la dalle.

const Commandes := preload("res://scripts/commandes_terminal.gd")
const Cartes := preload("res://scripts/cartes.gd")
const TAILLE := Vector2i(1280, 720)
const DESSINEES := 4

var _dossier := "photos"
var _vues: Array[Image] = []
var _final: Node


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	var mots := OS.get_cmdline_user_args()
	if not mots.is_empty():
		_dossier = mots[0]
	DirAccess.make_dir_recursive_absolute(_dossier)
	root.size = TAILLE
	RenderingServer.render_loop_enabled = false
	Catalogue.choisir_reglages("essai")
	Catalogue.forcer_systeme("boss_final", true)
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	root.get_node("Joueur").reinitialiser()
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	for i in 900:
		await process_frame
		if i > 10 and current_scene != null and current_scene.is_node_ready():
			break
	root.get_node("Sauvegarde").actif = false
	root.get_node("Joueur").personnage.immortel = true
	_final = get_first_node_in_group("boss_final")
	print(Commandes.executer("/phase 1"))
	await _implosion("1-vrai-combat")
	print(Commandes.executer("/boucle implosion"))
	await _attendre(1.0)
	await _implosion("2-en-boucle")
	Commandes.executer("/phase 0")
	_planche()
	quit()


func _implosion(nom: String) -> void:
	await _attendre(1.5)
	var lui: Node = _final.sorcier
	lui._interrompre_l_attaque()
	lui._annoncer("implosion")
	var centre: Vector3 = lui.terrain.global_position
	var duree: float = lui.duree_de("implosion")
	var oeil := Camera3D.new()
	oeil.fov = 60.0
	current_scene.add_child(oeil)
	oeil.global_position = centre + Vector3(0.0, 55.0, 18.0)
	oeil.look_at(centre)
	oeil.make_current()
	await _attendre(duree - 0.6)
	await _prendre(nom + "-annonce")
	await _attendre(0.9)
	var reste: Array = lui.terrain.parts() if is_instance_valid(lui) else [-1.0, -1.0]
	print("%s : après l'implosion, il reste %.1f %% de la dalle du bas (-100 : essai déjà reparti)" % [nom, reste[0] * 100.0])
	await _prendre(nom + "-apres")
	oeil.queue_free()


func _attendre(s: float) -> void:
	for i in roundi(s * 60.0):
		await physics_frame


func _prendre(nom: String) -> void:
	RenderingServer.render_loop_enabled = true
	for i in DESSINEES:
		await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	_vues.append(image)
	var erreur := image.save_jpg(_dossier.path_join(nom + ".jpg"), 0.9)
	print("%s : %s" % [nom, "ok" if erreur == OK else "erreur %d" % erreur])
	RenderingServer.render_loop_enabled = false


func _planche() -> void:
	var planche := Image.create(TAILLE.x, (_vues.size() + 1) / 2 * TAILLE.y / 2, false, Image.FORMAT_RGB8)
	for i in _vues.size():
		var vue := _vues[i].duplicate()
		vue.convert(Image.FORMAT_RGB8)
		vue.resize(TAILLE.x / 2, TAILLE.y / 2)
		planche.blit_rect(vue, Rect2i(Vector2i.ZERO, vue.get_size()), Vector2i((i % 2) * TAILLE.x / 2, (i / 2) * TAILLE.y / 2))
	print("planche : %s" % planche.save_jpg(_dossier.path_join("planche.jpg"), 0.9))
