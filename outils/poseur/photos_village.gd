extends SceneTree
## =============================================================================
## photos_village.gd — Les modèles du village vide (quête 3), de près et de loin
## =============================================================================
##   godot --fixed-fps 60 --path . -s res://outils/poseur/photos_village.gd -- dossier
## Trois vues, la quête 3 en cours sur la carte d'essai :
##   1-table   une table mise, de près (assiettes, écuelles, pains, bougeoir, tabourets) ;
##   2-porte   une porte griffée couchée, de près ;
##   3-loin    le village à distance de jeu (12 m, hauteur d'épaule).
## N'écrit que ces images, et une ligne par image.

const Acte := preload("res://scripts/histoire/acte1a/acte1a.gd")
const CARTE := "res://scenes/essai.tscn"
const TAILLE := Vector2i(1920, 1017)
const DESSINEES := 4

var _dossier := "photos"
var _scene: Node
var _joueur: CharacterBody3D
var _acte: Node
var _camera: Camera3D


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	var mots := OS.get_cmdline_user_args()
	if not mots.is_empty():
		_dossier = mots[0]
	DirAccess.make_dir_recursive_absolute(_dossier)
	root.size = TAILLE
	RenderingServer.render_loop_enabled = false
	root.get_node("Sauvegarde").actif = false
	Catalogue.choisir_reglages("essai")
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	change_scene_to_file(CARTE)
	while current_scene == null or current_scene.scene_file_path != CARTE:
		await process_frame
	_scene = current_scene
	_joueur = _scene.get_node("Player")
	await _attendre(3.0)
	for e in get_nodes_in_group("ennemis"):
		e.queue_free()
	root.get_node("Joueur").personnage.immortel = true
	_joueur.get_node("CombatJoueur").intouchable = true
	_acte = Acte.ici(_scene)
	if _acte == null:
		print("pas d'acte 1 sur la carte")
		quit(1)
		return
	_cacher_l_interface()
	_camera = Camera3D.new()
	_camera.fov = 50.0
	_scene.add_child(_camera)
	_camera.current = true
	root.get_node("Histoire").deroulement.preparer(3)
	await _attendre(2.0)
	var village: Node3D = _acte.village
	var table: Node3D = village.tables[0]
	_joueur.global_position = table.global_position + table.global_basis.z * 6.0 + Vector3.UP * 0.3
	await _attendre(0.5)

	# 1. Une table mise, de près.
	_viser(table.global_position + table.global_basis.z * 1.9 + table.global_basis.x * 1.2 + Vector3.UP * 1.55, table.global_position + Vector3.UP * 0.6)
	await _prendre("1-table")

	# 2. Une porte griffée, couchée, de près.
	var porte: Node3D = village.portes[0]
	_viser(porte.global_position + Vector3.UP * 1.8 + porte.global_basis.x * 0.6 + porte.global_basis.z * 0.6, porte.global_position + Vector3(0, 0.1, 0) - porte.global_basis.z * 0.9)
	await _prendre("2-porte")

	# 3. Le village à distance de jeu.
	_viser(table.global_position + table.global_basis.z * 11.0 + table.global_basis.x * 4.0 + Vector3.UP * 2.2, table.global_position + Vector3.UP * 0.5)
	await _prendre("3-loin")
	quit()


func _viser(de: Vector3, vers: Vector3) -> void:
	_camera.look_at_from_position(de, vers)


func _cacher_l_interface() -> void:
	for calque: CanvasLayer in root.find_children("*", "CanvasLayer", true, false):
		calque.visible = false


func _attendre(s: float) -> void:
	for i in roundi(s * 60.0):
		await physics_frame


func _prendre(nom: String) -> void:
	RenderingServer.render_loop_enabled = true
	for i in DESSINEES:
		await process_frame
	await RenderingServer.frame_post_draw
	var chemin := _dossier.path_join(nom + ".jpg")
	var erreur := root.get_texture().get_image().save_jpg(chemin, 0.9)
	print("%s : %s" % [chemin, "ok" if erreur == OK else "erreur %d" % erreur])
	RenderingServer.render_loop_enabled = false
