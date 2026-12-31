extends SceneTree
## =============================================================================
## photo_lance_chargee.gd — La lance qui garde l'éclair, et le héros qui le porte
## =============================================================================
##   godot --fixed-fps 60 --path . -s res://outils/photo_lance_chargee.gd -- dossier [nuit]
## « nuit » : le soleil et le ciel baissés avant tout, rien d'autre ne change.
## Sur la carte d'essai, de jour : 0. ce que voit le joueur en arrivant, par sa propre caméra,
## quand l'éclair tombe sur une lance ; 1. la lance chargée par le premier éclair du combat, à
## trente mètres ; 2. le héros qui l'a reprise, de dos, quand son coup lance l'arc vers le gardien.
## Puis les trois côte à côte (dossier/planche.jpg).

const LieuVivant := preload("res://scripts/lieux/lieu_vivant.gd")
const Porteur := preload("res://scripts/lieux/porteur.gd")
const CARTE := "res://scenes/essai.tscn"
const TAILLE := Vector2i(1600, 900)
const DESSINEES := 4

var _dossier := "photos_lance_chargee"
var _scene: Node
var _joueur: CharacterBody3D
var _lieu: Node3D
var _gardien: CharacterBody3D
var _camera: Camera3D
var _photos: Array[String] = []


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
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	change_scene_to_file(CARTE)
	while current_scene == null or current_scene.scene_file_path != CARTE:
		await process_frame
	_scene = current_scene
	_joueur = _scene.get_node("Player")
	var p: Personnage = root.get_node("Joueur").personnage
	p.immortel = true
	p.invulnerable = true
	await _attendre(2.0)
	if mots.size() > 1 and mots[1] == "nuit":
		for lumiere: DirectionalLight3D in _scene.find_children("*", "DirectionalLight3D", true, false):
			lumiere.light_energy *= 0.04
		for monde: WorldEnvironment in _scene.find_children("*", "WorldEnvironment", true, false):
			monde.environment.ambient_light_energy *= 0.12
			monde.environment.background_energy_multiplier *= 0.08
	for lieu: Node3D in get_nodes_in_group(LieuVivant.GROUPE):
		if lieu.get("gardien") != null:
			_lieu = lieu
	if _lieu == null:
		print("ECHEC : pas de cercle des orages sur la carte d'essai")
		quit(1)
		return
	_gardien = _lieu.gardien
	# Il arrive par le chemin, face au cercle : sa caméra, son écran.
	var arrivee: Array = _lieu.fiche["arrivee_m"]
	var la := _lieu.to_global(Vector3(arrivee[0], 0.0, arrivee[2]))
	var sol: Variant = _lieu.sol(la)
	_joueur.global_position = Vector3(la.x, (sol if sol != null else la.y) + 0.3, la.z)
	var face := (_lieu.global_position - la) * Vector3(1, 0, 1)
	_joueur.cap = atan2(face.x, face.z)
	_joueur.reset_physics_interpolation()
	var sur_une_lance := [false]
	var guetter := func(zone: Dictionary, _t: Array) -> void:
		if zone["sur"] in _lieu.lances:
			sur_une_lance[0] = true
	_lieu.tombee.connect(guetter)
	_camera = Camera3D.new()
	_camera.fov = 55.0
	_scene.add_child(_camera)
	await _attendre(1.0)
	sur_une_lance[0] = false
	# Dès que l'éclair est annoncé sur une lance, la caméra se place à douze mètres d'elle, du
	# côté du héros, d'où l'on voit la lance, l'éclair et le gardien ensemble.
	var visee: Node3D = null
	for i in 900:
		if visee == null and not _lieu.zone.is_empty() and _lieu.zone["sur"] in _lieu.lances:
			visee = _lieu.zone["sur"]
			var pointe0 := visee.global_position + Vector3.UP * 1.5
			_viser(_vue_degagee(pointe0, 12.0, 4.0, (la - visee.global_position) * Vector3(1, 0, 1)), pointe0 + Vector3.UP * 3.0)
			_camera.make_current()
		if sur_une_lance[0]:
			break
		await physics_frame
	await _photographier("0-en-arrivant")
	_lieu.tombee.disconnect(guetter)
	_camera.make_current()

	# Le héros à côté de lui : le combat commence, le premier éclair va sur une lance.
	_joueur.global_position = _gardien.global_position + Vector3(0.0, 0.3, 6.0)
	_joueur.reset_physics_interpolation()
	for i in 600:
		if not _lieu.chargees.is_empty():
			break
		await physics_frame
	if _lieu.chargees.is_empty():
		print("ECHEC : aucune lance chargée")
		quit(1)
		return
	_tenir()
	var lance: Node3D = _lieu.chargees.keys()[0]
	# De côté, à trente mètres, le gardien au fond.
	var dehors := (lance.global_position - _gardien.global_position) * Vector3(1, 0, 1)
	var cote := dehors.normalized().cross(Vector3.UP)
	var pointe := lance.global_position + Vector3.UP * 2.0
	_viser(_vue_degagee(pointe, 30.0, 5.0, cote * 0.8 + dehors.normalized() * 0.6), pointe)
	await _attendre(0.6)
	await _photographier("1-lance-chargee-a-30-m")

	for i in 300:
		if lance.prenable:
			break
		await physics_frame
	_joueur.global_position = lance.global_position + Vector3(1.0, 0.4, 0.0)
	await _attendre(0.2)
	Porteur.de(_joueur).prendre(lance)
	await _attendre(0.2)
	_tenir()
	# Il marche vers lui ; de dos, un peu au-dessus de l'épaule.
	var vers := ((_gardien.global_position - lance.global_position) * Vector3(1, 0, 1)).normalized()
	# Près du milieu : la caméra ne tombe pas dans l'anneau des lances (10,5 m).
	_joueur.global_position = _gardien.global_position - vers * 4.0 + Vector3.UP * 0.3
	_joueur.cap = atan2(vers.x, vers.z)
	_joueur.reset_physics_interpolation()
	await _attendre(0.6)
	var dos := _joueur.global_position - vers * 3.2 + vers.cross(Vector3.UP) * 1.0 + Vector3.UP * 2.2
	_viser(dos, _joueur.global_position + vers * 4.0 + Vector3.UP * 1.4)
	_joueur.get_node("CombatJoueur").coup_porte.emit(_gardien, 1)
	await _photographier("2-heros-porte-l-eclair")
	_planche()
	quit()


# Il reste au milieu sans frapper ; le nuage ne frappe plus.
func _tenir() -> void:
	_gardien._reste = 1000.0
	_gardien.regles["marche_m_s"] = 0.0
	_gardien.global_position = _gardien.centre
	_lieu._retirer_l_annonce()
	_lieu._prochaine = 1000.0


# Un point à « loin » mètres de « vers », à « haut » mètres plus haut, d'où rien ne cache
# « vers » : d'abord dans la direction « sens », puis en tournant autour.
func _vue_degagee(vers: Vector3, loin: float, haut: float, sens: Vector3) -> Vector3:
	var espace := _scene.get_world_3d().direct_space_state
	var depart := sens.normalized() if sens.length() > 0.01 else Vector3.BACK
	for i in 16:
		var de := vers + depart.rotated(Vector3.UP, floorf((i + 1) / 2.0) * (1.0 if i % 2 == 0 else -1.0) * TAU / 16.0) * loin + Vector3.UP * haut
		var rayon := PhysicsRayQueryParameters3D.create(de, vers)
		var touche := espace.intersect_ray(rayon)
		if touche.is_empty() or (touche["position"] as Vector3).distance_to(vers) < 1.5:
			return de
	return vers + depart * loin + Vector3.UP * haut


func _viser(de: Vector3, vers: Vector3) -> void:
	_camera.global_position = de
	_camera.look_at(vers)
	_camera.reset_physics_interpolation()


func _attendre(s: float) -> void:
	for i in roundi(s * 60.0):
		await physics_frame


func _photographier(nom: String) -> void:
	RenderingServer.render_loop_enabled = true
	for i in DESSINEES:
		await process_frame
	await RenderingServer.frame_post_draw
	var chemin := _dossier.path_join(nom + ".jpg")
	var erreur := root.get_texture().get_image().save_jpg(chemin, 0.9)
	print("%s : %s, lances chargées %d, héros chargé %s" % [chemin, "ok" if erreur == OK else "erreur %d" % erreur,
		_lieu.chargees.size(), _lieu.eclair_du_heros != null])
	if erreur == OK:
		_photos.append(chemin)
	RenderingServer.render_loop_enabled = false


func _planche() -> void:
	var planche := Image.create(TAILLE.x * _photos.size(), TAILLE.y, false, Image.FORMAT_RGB8)
	for i in _photos.size():
		var photo := Image.load_from_file(_photos[i])
		photo.convert(Image.FORMAT_RGB8)
		planche.blit_rect(photo, Rect2i(Vector2i.ZERO, TAILLE), Vector2i(i * TAILLE.x, 0))
	var chemin := _dossier.path_join("planche.jpg")
	print("%s : %s" % [chemin, "ok" if planche.save_jpg(chemin, 0.88) == OK else "erreur"])
