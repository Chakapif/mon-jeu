extends SceneTree
## =============================================================================
## photo_kraken_au_bord.gd — Le Kraken surgit au bord de la dalle du Néant (en images)
## =============================================================================
##   godot --fixed-fps 60 --path . -s res://outils/photo_kraken_au_bord.gd -- dossier
## La dalle du Néant, le héros, et le fantôme de l'eau (eau/fantome_eau.gd) qui attaque.
## Trois vues : il monte du vide ; la tentacule levée, la bande fixée ; le coup. N'écrit que
## ces images, et une planche qui les réunit (planche.jpg).

const Dalle := preload("res://scripts/boss_final/ossature/dalle_neant.gd")
const Fantomes := preload("res://scripts/boss_final/ossature/fantomes.gd")
const JOUEUR := "res://scenes/player.tscn"
const TAILLE := Vector2i(1280, 720)
const DESSINEES := 4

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
	RenderingServer.render_loop_enabled = false
	Catalogue.choisir_reglages("essai")
	var monde := Node3D.new()
	root.add_child(monde)
	var ciel := WorldEnvironment.new()
	ciel.environment = Environment.new()
	ciel.environment.background_mode = Environment.BG_COLOR
	ciel.environment.background_color = Color(0.03, 0.02, 0.06)
	ciel.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	ciel.environment.ambient_light_color = Color(0.45, 0.42, 0.55)
	monde.add_child(ciel)
	var soleil := DirectionalLight3D.new()
	soleil.rotation_degrees = Vector3(-50.0, 30.0, 0.0)
	monde.add_child(soleil)
	var dalle := Dalle.new()
	monde.add_child(dalle)
	var fantomes := Fantomes.new()
	dalle.add_child(fantomes)
	fantomes.set_physics_process(false)  # c'est nous qui le faisons attaquer
	var joueur: CharacterBody3D = load(JOUEUR).instantiate()
	monde.add_child(joueur)
	joueur.global_position = Vector3(0.0, 0.2, 14.0)
	root.get_node("Joueur").personnage.immortel = true
	var oeil := Camera3D.new()
	oeil.fov = 70.0
	monde.add_child(oeil)
	await _attendre(1.0)
	fantomes.ajouter("eau", dalle.lieu("eau"))
	var kraken: Fantome = fantomes.de("eau")
	await _attendre(0.2)
	kraken.attaquer(joueur)
	# Derrière le héros, vers le bord où il surgit.
	await _attendre(0.05)
	var bord: Vector3 = kraken._kraken.global_position * Vector3(1, 0, 1)
	oeil.global_position = Vector3(0.0, 9.0, 0.0) - bord.normalized() * 6.0
	oeil.look_at(bord + Vector3.UP * 4.0)
	oeil.make_current()
	await _attendre(0.5)
	await _prendre("1-il-surgit")
	await _attendre(1.3)
	await _prendre("2-tentacule-levee")
	await _attendre(0.68)
	await _prendre("3-le-coup")
	_planche()
	quit()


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
	var chemin := _dossier.path_join(nom + ".jpg")
	var erreur := image.save_jpg(chemin, 0.9)
	print("%s : %s" % [chemin, "ok" if erreur == OK else "erreur %d" % erreur])
	RenderingServer.render_loop_enabled = false


func _planche() -> void:
	var planche := Image.create(TAILLE.x, (_vues.size() + 1) / 2 * TAILLE.y / 2, false, Image.FORMAT_RGB8)
	for i in _vues.size():
		var vue := _vues[i].duplicate()
		vue.convert(Image.FORMAT_RGB8)
		vue.resize(TAILLE.x / 2, TAILLE.y / 2)
		planche.blit_rect(vue, Rect2i(Vector2i.ZERO, vue.get_size()), Vector2i((i % 2) * TAILLE.x / 2, (i / 2) * TAILLE.y / 2))
	print("planche : %s" % planche.save_jpg(_dossier.path_join("planche.jpg"), 0.9))
