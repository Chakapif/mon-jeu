extends SceneTree
## =============================================================================
## photos_siege.gd — Les défenseurs et les cavaliers de l'aube, tels que le jeu les montre
## =============================================================================
##   godot --path . -s res://outils/plus_de_cartoon/photos_siege.gd
## La vraie carte du grand siège, de nuit puis à l'aube : de près, de loin, et depuis la cour.
## Photos dans photos-corps/siege-*.jpg, avec les triangles et les dessins de chaque image.
## Ne sauve aucune partie. Il faut un écran.

const Cartes := preload("res://scripts/cartes.gd")
const Navigation := preload("res://scripts/navigation_ennemis.gd")
const DOSSIER := "res://photos-corps/"
const TAILLE := Vector2i(1280, 720)

var _carte: Node3D
var _nuit: Node3D
var _cam: Camera3D


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	root.size = TAILLE
	root.get_node("Sauvegarde").actif = false
	var fiche: Dictionary = Cartes.CARTES["grand_siege"]
	Catalogue.choisir_reglages(fiche["reglages"])
	change_scene_to_file(fiche["scene"])
	for i in 1200:
		await process_frame
		if i > 10 and current_scene != null and current_scene.is_node_ready():
			break
	_carte = current_scene
	_nuit = _carte.nuit
	for i in 60 * 120:
		await physics_frame
		if Navigation.pour(_nuit).est_prete():
			break
	print("carte prête en %.0f s" % (Time.get_ticks_msec() / 1000.0))
	_cam = Camera3D.new()
	_cam.far = 900.0
	_carte.add_child(_cam)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DOSSIER))
	await _defenseurs()
	await _cavaliers()
	print("PHOTOS DU SIÈGE : fini")
	quit()


func _immobile() -> void:
	var lui: CharacterBody3D = _nuit.heros()
	if lui != null and lui.has_node("StatsVitales"):
		lui.get_node("StatsVitales").invincible = true
	root.get_node("Joueur").personnage.restaurer_tout()


func _images(n: int) -> void:
	for i in n:
		await physics_frame
		_immobile()


func _photo(nom: String, d_ou: Vector3, vers: Vector3, angle := 40.0) -> void:
	for calque: CanvasLayer in _carte.find_children("*", "CanvasLayer", true, false):
		calque.visible = false
	_cam.fov = angle
	_cam.look_at_from_position(d_ou, vers)
	_cam.make_current()
	for i in 6:
		await process_frame
	await RenderingServer.frame_post_draw
	var chemin := DOSSIER + "siege-%s.jpg" % nom
	root.get_texture().get_image().save_jpg(chemin, 0.88)
	print("%s : %d triangles, %d dessins, de %.1f m" % [chemin, Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), d_ou.distance_to(vers)])


func _defenseurs() -> void:
	_nuit.aller_au_moment(PackedStringArray(["attente"]))
	await _images(240)
	var tous: Array = _nuit.defenseurs
	print("%d défenseurs" % tous.size())
	if tous.is_empty():
		print("ECHEC aucun défenseur")
		return
	var lui: Node3D = tous[0]
	var tete: Vector3 = lui.global_position + Vector3.UP * 1.55
	var face: Vector3 = lui.global_basis.z.normalized()
	var cote := face.cross(Vector3.UP).normalized()
	await _photo("defenseur-face", tete + face * 2.3 + cote * 0.4 + Vector3.UP * 0.1, tete - Vector3.UP * 0.5, 40.0)
	await _photo("defenseur-dos", tete - face * 2.3 + cote * 0.6 + Vector3.UP * 0.1, tete - Vector3.UP * 0.5, 40.0)
	await _photo("defenseur-tete", tete + face * 1.1 + cote * 0.2, tete, 35.0)
	await _photo("defenseurs-15m", tete + face * 13.0 + cote * 5.0 + Vector3.UP * 5.0, tete - Vector3.UP * 0.8, 45.0)
	var heros: Node3D = _nuit.heros()
	await _photo("defenseurs-du-heros", heros.global_position + Vector3.UP * 1.7 - (lui.global_position - heros.global_position).normalized() * 3.0,
		lui.global_position + Vector3.UP * 1.0, 65.0)


func _cavaliers() -> void:
	_nuit.aller_au_moment(PackedStringArray(["charge"]))
	var charge: Node3D = _nuit.charge
	for i in 60 * 120:
		await _images(1)
		if charge.commencee and charge._temps >= 14.0:
			break
	print("charge : %s, %.1f s, %d cavaliers dont %d de près" % [charge.commencee, charge._temps, charge._nombre, charge._pres])
	if charge._tas.is_empty():
		print("ECHEC aucun cavalier")
		return
	var heros: Node3D = _nuit.heros()
	var oeil: Vector3 = heros.global_position + Vector3.UP * 1.7
	var un := _cavalier(charge, 3)
	await _photo("cavaliers-du-heros", oeil, un + Vector3.UP * 1.5, 60.0)
	await _photo("cavaliers-du-heros-zoom", oeil, un + Vector3.UP * 1.5, 18.0)
	var flanc := (un - oeil).cross(Vector3.UP).normalized()
	await _photo("cavalier-pres", un + flanc * 5.5 + (oeil - un).normalized() * 2.0 + Vector3.UP * 1.9, un + Vector3.UP * 1.6, 40.0)
	await _photo("cavalier-face", un + (oeil - un).normalized() * 4.5 + Vector3.UP * 2.2, un + Vector3.UP * 1.7, 40.0)
	var premier := _cavalier(charge, 0)
	await _photo("cavalier-chef", premier + flanc * 6.0 + Vector3.UP * 2.0, premier + Vector3.UP * 1.6, 40.0)
	for i in 60 * 30:
		await _images(1)
		if charge._temps >= 23.0:
			break
	un = _cavalier(charge, 3)
	await _photo("cavaliers-galop", un + flanc * 9.0 + Vector3.UP * 2.5, un + Vector3.UP * 1.4, 45.0)
	await _photo("cavaliers-galop-du-heros", oeil, un + Vector3.UP * 1.5, 60.0)
	var loin := _cavalier(charge, charge._nombre - 1)
	await _photo("cavalier-du-fond", loin + flanc * 5.0 + Vector3.UP * 2.0, loin + Vector3.UP * 1.5, 40.0)


func _cavalier(charge: Node3D, i: int) -> Vector3:
	var tas: MultiMesh = charge._tas[0] if i < charge._pres else charge._tas[1]
	var rang: int = i if i < charge._pres else i - charge._pres
	return charge.global_transform * tas.get_instance_transform(rang).origin
