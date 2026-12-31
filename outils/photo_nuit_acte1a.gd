extends SceneTree
## =============================================================================
## photo_nuit_acte1a.gd — La nuit de la quête 2, avant et après les torches
## =============================================================================
##   godot --fixed-fps 60 --path . -s res://outils/photo_nuit_acte1a.gd -- dossier
## La même nuit deux fois, des mêmes places : « avant » (la nuit d'avant, sans torches),
## « apres » (torches.gd, la nuit de acte1a.json). Quatre vues :
##   a-cour   de la grande porte, toute la cour vers l'est ;
##   b-nord   la porte de gauche, au nord, de la cour ;
##   c-sud    la porte de droite, au sud, de la cour ;
##   d-dehors la grande porte, de dehors.
## N'écrit que ces images, et une ligne par image.

const Acte := preload("res://scripts/histoire/acte1a/acte1a.gd")
const PlaceDeCombat := preload("res://scripts/place_de_combat.gd")
const CARTE := "res://scenes/essai.tscn"
const TAILLE := Vector2i(1920, 1017)
const DESSINEES := 4
const NUIT_D_AVANT := {"light_energy": 0.12, "ambient_light_energy": 0.35, "adjustment_brightness": 0.7}
const VUES := {
	"a-cour": [Vector3(64, 3.2, -4), Vector3(100, 1.2, 2)],
	"b-nord": [Vector3(88, 2.6, 2), Vector3(93.7, 1.8, -30)],
	"c-sud": [Vector3(86, 2.6, -4), Vector3(93.7, 1.8, 30)],
	"d-dehors": [Vector3(44, 2.8, -15), Vector3(60, 2.0, -10)],
}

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
	root.get_node("Sauvegarde").actif = false
	Catalogue.choisir_reglages("essai")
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
	for calque: CanvasLayer in root.find_children("*", "CanvasLayer", true, false):
		calque.visible = false
	_camera = Camera3D.new()
	_camera.fov = 60.0
	_scene.add_child(_camera)
	_camera.current = true
	var d = root.get_node("Histoire").deroulement
	var nuit_voulue: Dictionary = _acte.nuit.reglages["part"].duplicate()

	# Avant : la nuit d'avant, pas de torches.
	_acte.nuit.reglages["part"] = NUIT_D_AVANT.duplicate()
	_acte.torches.set_process(false)
	await _la_nuit(d, "avant")
	d.preparer(3)
	await _attendre(14.0)  # le jour revient

	# Après : la nuit de acte1a.json, les torches.
	_acte.nuit.reglages["part"] = nuit_voulue
	_acte.torches.set_process(true)
	await _la_nuit(d, "apres")
	quit()


func _la_nuit(d: Variant, quand: String) -> void:
	d.preparer(2)
	for etape: String in ["souffle", "route", "bombes", "point"]:
		d.finir_etape(etape)
	_joueur.global_position = _au_sol(Vector3(68, 0, -2)) + Vector3.UP * 0.3
	await _attendre(12.0)  # la nuit tombe en 8 s, les torches s'allument en 3
	_joueur.global_position = _au_sol(Vector3(84, 0, 8)) + Vector3.UP * 0.3
	await _attendre(1.0)
	for nom: String in VUES:
		var de: Vector3 = VUES[nom][0]
		var vers: Vector3 = VUES[nom][1]
		_camera.look_at_from_position(_au_sol(de) + Vector3.UP * de.y, _au_sol(vers) + Vector3.UP * vers.y)
		await _prendre("%s-%s" % [quand, nom])


func _au_sol(ici: Vector3) -> Vector3:
	var y: Variant = PlaceDeCombat.terrain(_acte, Vector3(ici.x, 8.0, ici.z))
	return Vector3(ici.x, y if y != null else 0.0, ici.z)


func _attendre(s: float) -> void:
	for i in roundi(s * 60.0):
		await physics_frame


func _prendre(nom: String) -> void:
	for i in DESSINEES:
		await process_frame
	await RenderingServer.frame_post_draw
	var chemin := _dossier.path_join(nom + ".jpg")
	var erreur := root.get_texture().get_image().save_jpg(chemin, 0.9)
	print("%s : %s" % [chemin, "ok" if erreur == OK else "erreur %d" % erreur])
