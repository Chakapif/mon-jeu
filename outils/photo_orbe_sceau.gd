extends SceneTree
## =============================================================================
## photo_orbe_sceau.gd — L'orbe et le sceau de Sauron en images, sur la dalle du Néant
## =============================================================================
##   godot --fixed-fps 60 --path . -s res://outils/photo_orbe_sceau.gd -- planche.jpg
## Le combat final n'est pas lancé : une dalle, des punitions, le Sorcier figé, comme
## test_boss_final_sorcier.gd. Trois vues côte à côte : l'orbe qui arrive, de loin ; l'orbe
## de près ; le sceau qui descend sur le joueur. N'écrit que la planche.

const Cartes := preload("res://scripts/cartes.gd")
const DalleNeant := preload("res://scripts/boss_final/ossature/dalle_neant.gd")
const SORCIER := "res://scenes/boss_final/sorcier/sorcier.tscn"
const HAUT := Vector3(0.0, 900.0, 0.0)
const JAMAIS := 100000.0
const TAILLE := Vector2i(1280, 720)
const DESSINEES := 4

var _chemin := "planche.jpg"
var _joueur: CharacterBody3D
var _sorcier: Node3D
var _vues: Array[Image] = []


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	var mots := OS.get_cmdline_user_args()
	if not mots.is_empty():
		_chemin = mots[0]
	root.size = TAILLE
	RenderingServer.render_loop_enabled = false
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	await _attendre(1.0)
	root.get_node("Sauvegarde").actif = false
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	_joueur = current_scene.get_node("Player")
	var personnage: Personnage = root.get_node("Joueur").personnage
	personnage.immortel = true
	personnage.definir_pv_max(100000)
	personnage.restaurer_tout()
	for e in get_nodes_in_group("ennemis"):
		e.queue_free()
	var neant := DalleNeant.new()
	current_scene.add_child(neant)
	neant.global_position = HAUT
	var punitions := Punitions.new()
	neant.add_child(punitions)
	_sorcier = (load(SORCIER) as PackedScene).instantiate()
	neant.add_child(_sorcier)
	_sorcier.preparer([_joueur], 100000, punitions)
	_sorcier.elements = ReglagesBossFinal.ELEMENTS.slice(0, 1)
	punitions.acquis = ReglagesBossFinal.ELEMENTS.duplicate()
	_poser(Vector3(0.0, 0.0, 12.0))
	await _attendre(0.1)
	_sorcier.se_battre()
	_sorcier._attente = JAMAIS
	_sorcier._avant_grand = JAMAIS
	_sorcier._avant_bascule = JAMAIS
	_sorcier.reglages = _sorcier.reglages.duplicate(true)
	_sorcier.reglages["deplacement"]["vitesse"] = 0.0
	for calque: CanvasLayer in root.find_children("*", "CanvasLayer", true, false):
		calque.visible = false
	var camera := Camera3D.new()
	camera.fov = 45.0
	current_scene.add_child(camera)
	camera.current = true
	var lui: Vector3 = _sorcier.global_position
	var moi: Vector3 = _joueur.global_position
	var cote: Vector3 = ((lui - moi) * Vector3(1, 0, 1)).normalized().cross(Vector3.UP)

	_sorcier._annoncer("orbe")
	await _attendre(1.2)
	var milieu: Vector3 = (lui + moi) / 2.0 + Vector3.UP * 1.5
	camera.look_at_from_position(moi + cote * 6.0 + Vector3.UP * 3.0 - (lui - moi).normalized() * 4.0, milieu)
	await _prendre()
	await _attendre(0.9)
	var orbe: Node3D = _sorcier.magies["vide"]._coeur
	var ou: Vector3 = orbe.global_position if is_instance_valid(orbe) else moi + Vector3.UP
	camera.look_at_from_position(ou + cote * 3.0 + Vector3.UP * 0.8, ou)
	await _prendre()
	await _attendre(3.0)  # l'orbe est passée
	personnage.restaurer_tout()

	_sorcier._annoncer("sceau")
	await _attendre(1.6)
	moi = _joueur.global_position
	camera.look_at_from_position(moi + cote * 5.0 + Vector3.UP * 2.5, moi + Vector3.UP * 1.5)
	await _prendre()

	var planche := Image.create(TAILLE.x * _vues.size(), TAILLE.y, false, Image.FORMAT_RGB8)
	for i in _vues.size():
		_vues[i].convert(Image.FORMAT_RGB8)
		planche.blit_rect(_vues[i], Rect2i(Vector2i.ZERO, TAILLE), Vector2i(TAILLE.x * i, 0))
	var erreur := planche.save_jpg(_chemin, 0.88)
	print("%s : %s" % [_chemin, "ok" if erreur == OK else "erreur %d" % erreur])
	quit(0 if erreur == OK else 1)


func _poser(ecart: Vector3) -> void:
	_joueur.global_position = HAUT + ecart + Vector3.UP * 0.05
	_joueur.velocity = Vector3.ZERO
	var vers: Vector3 = (_sorcier.global_position if _sorcier != null else HAUT) - _joueur.global_position
	_joueur.cap = atan2(vers.x, vers.z)
	_joueur.knight.rotation.y = _joueur.cap
	_joueur.camera_rig.rotation.y = _joueur.cap + PI


func _attendre(s: float) -> void:
	for i in roundi(s * 60.0):
		await physics_frame


func _prendre() -> void:
	RenderingServer.render_loop_enabled = true
	for i in DESSINEES:
		await process_frame
	await RenderingServer.frame_post_draw
	_vues.append(root.get_texture().get_image())
	RenderingServer.render_loop_enabled = false
