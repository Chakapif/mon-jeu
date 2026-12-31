extends SceneTree
## =============================================================================
## photo_facon_haut.gd — Un modèle en images, sous plusieurs angles
## Hors liste.
## =============================================================================
##   godot --fixed-fps 60 --path . -s res://outils/photo_facon_haut.gd -- dossier
## Trois vues : en vol à plat, couché dans un virage serré, en rase-mottes. N'écrit que ces images.

const CARTE := "res://scenes/essai.tscn"
const TAILLE := Vector2i(1920, 1017)
const DESSINEES := 4

var _dossier := "photos"
var _avion: Node
var _soldat: Node


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	var mots := OS.get_cmdline_user_args()
	if not mots.is_empty():
		_dossier = mots[0]
	DirAccess.make_dir_recursive_absolute(_dossier)
	root.size = TAILLE
	Catalogue.choisir_reglages("essai")
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	change_scene_to_file(CARTE)
	while current_scene == null or current_scene.scene_file_path != CARTE:
		await process_frame
	var scene := current_scene
	await _attendre(3.0)
	for e in get_nodes_in_group("ennemis"):
		e.queue_free()
	root.get_node("Joueur").personnage.immortel = true
	scene.get_node("FaconsDeJouer").prendre("soldat")
	await _attendre(0.5)
	_soldat = scene.get_node("FaconsDeJouer/SoldatDuFutur")
	_avion = _soldat.avion
	_avion.fiche["duree_s"] = 600.0
	_avion.fiche["riposte"]["chance"] = 0.0
	if not _avion.appeler():
		print("l'avion ne vient pas : %s" % _avion.refus())
		quit(1)
		return
	var pilote: RefCounted = _avion._pilote
	pilote.place = pilote.centre + Vector3(0, 90, 60)
	_orienter(-0.15, pilote.cap)
	await _attendre(1.5)
	await _prendre("1-derriere")
	Input.action_press("pivoter_gauche")
	await _attendre(0.45)
	Input.action_release("pivoter_gauche")
	await _attendre(0.05)
	await _prendre("2-virage")
	await _attendre(1.0)
	pilote.place = pilote.centre + Vector3(0, 0, 80)
	pilote.place.y = pilote.place.y - pilote.hauteur_sur_le_sol(_avion._espace()) + 14.0
	_orienter(0.0, pilote.cap)
	await _attendre(0.6)
	await _prendre("3-rase-mottes")
	quit()


func _orienter(tangage: float, cap: float) -> void:
	_avion._pilote.tangage = tangage
	_avion._pilote.cap = cap
	_avion._pilote.roulis = 0.0
	_soldat._rig.pitch_pivot.rotation.x = tangage
	_soldat._rig.rotation.y = cap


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
