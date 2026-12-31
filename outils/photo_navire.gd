extends SceneTree
## =============================================================================
## photo_navire.gd — Le navire fantôme sur la carte d'essai, de nuit puis de jour
## =============================================================================
##   godot --fixed-fps 60 --path . -s res://outils/photo_navire.gd -- planche_navire.jpg
## Deux vues, deux fois : depuis la grève, le héros devant ; sur le pont, vers la trappe.
## D'abord dans sa brume et sa nuit, puis la brume et la nuit ôtées. Une planche de quatre,
## et chaque vue seule en 1280 de large (planche_navire_nuit_1.jpg, _nuit_2, _jour_1, _jour_2).
## Le navire est arrêté au milieu de la côte pour la photo.

const Cartes := preload("res://scripts/cartes.gd")
const Horloge := preload("res://scripts/horloge_du_monde.gd")
const PONT := Vector3(-2.4, 3.1, 0.6)       # au milieu du navire
const TRAPPE := Vector3(-1.9, 5.7, -8.4)    # la trappe clouée
const LARGE := 800
const HAUT := 450
const SEULE_LARGE := 1280

var _sortie := "planche_navire.jpg"
var _planche: Image
var _appareil: Camera3D
var _joueur: CharacterBody3D
var _navire: Node


func _initialize() -> void:
	for mot in OS.get_cmdline_user_args():
		if mot.ends_with(".jpg") or mot.ends_with(".png"):
			_sortie = mot
	if _sortie.get_base_dir() != "":
		DirAccess.make_dir_recursive_absolute(_sortie.get_base_dir())
	_lancer.call_deferred()


func _images(n: int) -> void:
	for i in n:
		await process_frame


func _lancer() -> void:
	root.get_node("Sauvegarde").actif = false
	Catalogue.choisir_reglages(Cartes.CARTES["essai"]["reglages"])
	Catalogue.forcer_systeme("navire_fantome", true)
	for nom in ["vagues", "meteorites"]:
		Catalogue.forcer_systeme(nom, false)
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	await _images(60)
	_navire = get_first_node_in_group("navire_fantome")
	var horloge: Node = get_first_node_in_group("horloge_du_monde")
	if _navire == null or horloge == null:
		print("[ECHEC] pas de navire ou pas d'horloge sur la carte d'essai")
		quit(1)
		return
	for ennemi in get_nodes_in_group("ennemis"):
		ennemi.process_mode = Node.PROCESS_MODE_DISABLED
	_joueur = current_scene.get_node("Player")
	root.get_node("Joueur").personnage.immortel = true
	Horloge.imposee = 1
	var refus: String = horloge.appeler("navire")
	if refus != "":
		print("[ECHEC] il ne vient pas : ", refus)
		quit(1)
		return
	await _images(5)
	for i in 400:
		if horloge.etat("navire") != Horloge.SIGNES:
			break
		horloge.avancer(0.5)
	await _images(5)
	if _navire.pont == null:
		print("[ECHEC] pas de pont")
		quit(1)
		return
	# Au milieu de la côte, et il ne bouge plus.
	var couloir: Dictionary = _navire.reglages["couloir"]
	var milieu := (float(couloir["de_z"]) + float(couloir["a_z"])) / 2.0
	_navire.set_physics_process(false)
	_navire.pont.avancer(Vector3(0.0, 0.0, milieu - _navire.pont.global_position.z), _navire.equipage.tous())
	_navire.pont.reset_physics_interpolation()
	for couche in current_scene.find_children("*", "CanvasLayer", true, false):
		couche.visible = false
	_appareil = Camera3D.new()
	_appareil.fov = 62.0
	current_scene.add_child(_appareil)
	_planche = Image.create(LARGE * 2, HAUT * 2, false, Image.FORMAT_RGB8)
	_navire.brume._vers(1.0, 0.0)  # la brume et la nuit tout de suite : une image coûte cher
	_navire.brume.nuit(true, 0.0)
	await _images(5)
	await _deux_vues(0, "nuit")
	_navire.brume._vers(0.0, 0.0)
	_navire.brume.nuit(false, 0.0)
	await _images(5)
	await _deux_vues(1, "jour")
	_planche.save_jpg(_sortie, 0.88)
	print("planche : ", _sortie)
	quit(0)


func _deux_vues(rang: int, quand: String) -> void:
	var pont: Node3D = _navire.pont
	var greve: Vector3 = _navire.greve()
	var centre := pont.global_position + Vector3(0.0, 6.0, 0.0)
	# 1 : depuis la grève, le héros devant, le navire au large.
	var pied := Vector3(greve.x, greve.y, pont.global_position.z + 6.0)
	await _poser_le_heros(pied, centre)
	var oeil := pied + Vector3(4.0, 2.4, 6.0)
	await _photo(oeil, centre, rang, 0, quand)
	# 2 : sur le pont, vers la trappe.
	await _poser_le_heros(pont.to_global(PONT), pont.to_global(TRAPPE))
	var a_bord := pont.to_global(PONT + Vector3(0.6, 1.6, 4.5))
	await _photo(a_bord, pont.to_global(TRAPPE + Vector3(0.0, -0.5, 0.0)), rang, 1, quand)


func _poser_le_heros(ou: Vector3, vers: Vector3) -> void:
	_joueur.velocity = Vector3.ZERO
	_joueur.global_position = ou + Vector3(0.0, 0.2, 0.0)
	_joueur.reset_physics_interpolation()
	var d := vers - ou
	_joueur.cap = atan2(d.x, d.z)
	await _images(3)


func _photo(oeil: Vector3, vise: Vector3, rang: int, colonne: int, quand: String) -> void:
	_appareil.global_position = oeil
	_appareil.look_at(vise, Vector3.UP)
	_appareil.make_current()
	await _images(12)
	var image := root.get_texture().get_image()
	image.convert(Image.FORMAT_RGB8)
	var seule := image.duplicate() as Image
	seule.resize(SEULE_LARGE, roundi(SEULE_LARGE * float(image.get_height()) / image.get_width()), Image.INTERPOLATE_LANCZOS)
	seule.save_jpg(_sortie.get_basename() + "_%s_%d.jpg" % [quand, colonne + 1], 0.9)
	image.resize(LARGE, HAUT, Image.INTERPOLATE_LANCZOS)
	_planche.blit_rect(image, Rect2i(0, 0, LARGE, HAUT), Vector2i(colonne * LARGE, rang * HAUT))
	print("vue %s %d : œil %s, héros %s" % [quand, colonne + 1, oeil, _joueur.global_position])
