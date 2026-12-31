extends SceneTree
## =============================================================================
## photo_cotes.gd — Les cartes ne sont pas en miroir : quatre endroits autour de la forteresse
## =============================================================================
##   godot --fixed-fps 60 --path . --resolution 1280x720 -s res://outils/photo_cotes.gd -- dossier
## Partie neuve sur la carte d'essai, quête 2 (le but : la grande porte de la forteresse).
## Le héros se tient à l'ouest, au nord, à l'est puis au sud de la forteresse, tourné vers elle.
## À chaque endroit, une image : à gauche la vue, la minimap et la phrase de direction ;
## à droite la grande carte ouverte. Les quatre doivent dire la même chose.
## N'écrit que ces images, planche.jpg, et une ligne par endroit.

const EcranHistoire := preload("res://scripts/histoire/ecran_histoire.gd")
const TAILLE := Vector2i(1280, 720)
const DESSINEES := 4  # images dessinées avant la prise : la minimap et l'écran se posent
const CENTRE := Vector3(90.0, 0.0, 0.0)  # le donjon de la forteresse (chateau_nord.tscn)
const ENDROITS := [
	["1-ouest", Vector3(25.0, 0.0, -10.0)],
	["2-nord", Vector3(90.0, 0.0, -62.0)],
	["3-est", Vector3(160.0, 0.0, 0.0)],
	["4-sud", Vector3(90.0, 0.0, 62.0)],
]

var _dossier := "photos"
var _carte: Node
var _joueur: CharacterBody3D
var _camera: Camera3D
var _planches: Array[Image] = []


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	var mots := OS.get_cmdline_user_args()
	if not mots.is_empty():
		_dossier = mots[0]
	DirAccess.make_dir_recursive_absolute(_dossier)
	root.size = TAILLE
	# Sans carte graphique, une image coûte des secondes : on ne dessine que pour prendre une vue.
	RenderingServer.render_loop_enabled = false
	root.get_node("Sauvegarde").actif = false
	Catalogue.choisir_reglages("essai")
	for systeme in ["vagues", "meteores_boss"]:
		Catalogue.forcer_systeme(systeme, false)
	root.get_node("Joueur").reinitialiser()
	root.get_node("Joueur").personnage.immortel = true
	_carte = load("res://scenes/essai.tscn").instantiate()
	root.add_child(_carte)
	current_scene = _carte
	await _attendre(1.5)
	for e in get_nodes_in_group("ennemis"):
		e.queue_free()
	_joueur = _carte.get_node("Player")
	_joueur.get_node("CombatJoueur").intouchable = true
	root.get_node("Histoire").deroulement.preparer(2)
	root.get_node("Histoire").deroulement.finir_etape("souffle")
	await _attendre(7.0)  # le titre de la quête passe, l'objectif se pose
	var ecran: Node = EcranHistoire.ici(_carte)
	_camera = Camera3D.new()
	_camera.fov = 60.0
	_carte.add_child(_camera)
	var grande: Node = _carte.get_node("Carte")
	for endroit: Array in ENDROITS:
		var ici: Vector3 = endroit[1]
		_joueur.global_position = ici + Vector3.UP * 30.0
		_joueur.velocity = Vector3.ZERO
		await _attendre(2.5)  # il tombe et se pose
		var vers := Vector3(CENTRE.x, _joueur.global_position.y, CENTRE.z)
		var modele: Node3D = _joueur.get_node_or_null("Knight")
		if modele == null:
			modele = _joueur
		# Les modèles KayKit regardent vers +z : on tourne son dos vers -vers.
		modele.look_at(modele.global_position - (vers - _joueur.global_position), Vector3.UP)
		var dos := (_joueur.global_position - vers).normalized()
		_camera.look_at_from_position(_joueur.global_position + dos * 9.0 + Vector3.UP * 5.0, vers + Vector3.UP * 3.0)
		_camera.current = true
		await _attendre(1.0)  # la phrase se récrit deux fois par seconde
		var phrase: String = ecran.endroit() if ecran != null else ""
		var vue := await _image()
		grande.ouvrir()
		await _attendre(0.4)
		var plan := await _image()
		grande.fermer()
		var planche := Image.create(TAILLE.x * 2, TAILLE.y, false, Image.FORMAT_RGB8)
		planche.blit_rect(vue, Rect2i(Vector2i.ZERO, TAILLE), Vector2i.ZERO)
		planche.blit_rect(plan, Rect2i(Vector2i.ZERO, TAILLE), Vector2i(TAILLE.x, 0))
		var chemin := _dossier.path_join(str(endroit[0]) + ".jpg")
		var erreur := planche.save_jpg(chemin, 0.88)
		var a_terre := Vector2(_joueur.global_position.x, _joueur.global_position.z)
		print("%s : héros (%.0f, %.0f), phrase « %s » : %s" % [chemin, a_terre.x, a_terre.y, phrase,
			"ok" if erreur == OK else "erreur %d" % erreur])
		var petite := planche.duplicate()
		petite.resize(TAILLE.x, TAILLE.y / 2)
		_planches.append(petite)
	var tout := Image.create(TAILLE.x, TAILLE.y / 2 * _planches.size(), false, Image.FORMAT_RGB8)
	for i in _planches.size():
		tout.blit_rect(_planches[i], Rect2i(Vector2i.ZERO, _planches[i].get_size()), Vector2i(0, i * TAILLE.y / 2))
	print("planche : %s" % tout.save_jpg(_dossier.path_join("planche.jpg"), 0.88))
	quit()


func _attendre(s: float) -> void:
	for i in roundi(s * 60.0):
		await physics_frame


func _image() -> Image:
	RenderingServer.render_loop_enabled = true
	for i in DESSINEES:
		await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	image.convert(Image.FORMAT_RGB8)
	RenderingServer.render_loop_enabled = false
	return image
