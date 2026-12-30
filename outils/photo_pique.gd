extends SceneTree
## =============================================================================
## photo_pique.gd — Le piqué du planeur en images (carte d'essai)
## =============================================================================
##   godot --fixed-fps 60 --path . -s res://outils/photo_pique.gd -- dossier
## Haut au-dessus du départ : l'entrée du piqué, le plein piqué et le redressement,
## de derrière puis de côté. N'écrit que ces images.

const CARTE := "res://scenes/essai.tscn"
const TAILLE := Vector2i(1920, 1017)
const DESSINEES := 4

var _dossier := "photos"
var _joueur: CharacterBody3D
var _vol: Node


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	var mots := OS.get_cmdline_user_args()
	if not mots.is_empty():
		_dossier = mots[0]
	DirAccess.make_dir_recursive_absolute(_dossier)
	root.size = TAILLE
	Catalogue.choisir_reglages("essai")
	change_scene_to_file(CARTE)
	while current_scene == null or current_scene.scene_file_path != CARTE:
		await process_frame
	var scene := current_scene
	await _attendre(3.0)
	for e in get_nodes_in_group("ennemis"):
		e.queue_free()
	root.get_node("Joueur").personnage.immortel = true
	_joueur = scene.get_node("Player")
	_vol = _joueur.get_node("VolPlane")
	var haut: Vector3 = scene.get_node("SpawnPoint").global_position + Vector3.UP * 110.0
	for cote in [0.0, PI / 2.0]:
		var nom := "derriere" if cote == 0.0 else "cote"
		await _planer(haut)
		_regarder(-32.0)
		await _attendre(0.25)
		await _prendre("1-entree-" + nom, cote)
		_regarder(-58.0)
		await _attendre(0.9)
		await _prendre("2-plein-pique-" + nom, cote)
		_regarder(18.0)
		await _attendre(0.35)
		await _prendre("3-redressement-" + nom, cote)
	quit()


func _planer(ou: Vector3) -> void:
	_vol.arreter()
	_regarder(-20.0)
	_vol.decoller()
	_joueur.global_position = ou
	_joueur.velocity = Vector3.ZERO
	_joueur.reset_physics_interpolation()
	_vol._derniere_position = ou
	_vol._planer()
	await _attendre(1.0)


func _regarder(degres: float) -> void:
	_joueur.camera_rig.pitch_pivot.rotation.x = deg_to_rad(degres)


func _attendre(s: float) -> void:
	for i in roundi(s * 60.0):
		await physics_frame


# [param cote] : de combien la vue tourne autour du héros (radians), le temps de l'image.
func _prendre(nom: String, cote: float) -> void:
	var rig: Node3D = _joueur.camera_rig
	var avant := rig.rotation.y
	for i in DESSINEES:
		rig.rotation.y = _joueur.cap + PI + cote
		await process_frame
	await RenderingServer.frame_post_draw
	var chemin := _dossier.path_join(nom + ".jpg")
	var erreur := root.get_texture().get_image().save_jpg(chemin, 0.9)
	rig.rotation.y = avant
	print("%s : %s (vitesse %.0f m/s, %.0f vers le bas, jauge %.0f %%)" % [chemin, "ok" if erreur == OK else "erreur %d" % erreur,
		_joueur.velocity.length(), -_joueur.velocity.y, _vol.jauge() * 100.0])
