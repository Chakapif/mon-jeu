extends SceneTree
## =============================================================================
## photo_tisseombre.gd — Le Tisseombre en images, dans le jeu
## =============================================================================
##   godot --fixed-fps 60 --path . -s res://outils/photo_tisseombre.gd -- dossier
## Rien n'est dessiné pendant la mise en place : seulement DESSINEES images avant chaque photo.
##   ... -- dossier cape  : la cape rongée, au repos, en courant et dans la forme du Vide.
##   ... -- dossier tenue : le héros avec son arc et son armure, puis la tenue prêtée.
##   ... -- dossier dispersion : avant, à l'entrée, pendant, en courant, à la sortie, puis pendant, de nuit.
## Quatre vues : la forme ; L'Abandon, barre basse ; ses fils à côté d'une vraie attaque du
## Vide, pour voir qu'on ne les confond pas ; le corps, de près. N'écrit que ces images.

const Tisseombre := preload("res://scripts/tisseombre.gd")
const EffetZone := preload("res://scripts/effets_zone/effet_zone.gd")
const CARTE := "res://scenes/essai.tscn"
const TAILLE := Vector2i(1920, 1017)
const ZONE_M := 4.0
const DESSINEES := 4
const VERS_LE_CHATEAU := 290.0  # degrés, depuis le regard du départ : un chemin sans arbre

var _dossier := "photos"
var _scene: Node
var _joueur: CharacterBody3D
var _t: Node
var _ennemis: Array[Node3D] = []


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
	await _attendre(3.0)
	for e in get_nodes_in_group("ennemis"):
		e.queue_free()
	var p: Personnage = root.get_node("Joueur").personnage
	p.gagner_niveaux(29)
	p.immortel = true
	for retour in get_nodes_in_group("retour_sur"):  # sans le répit de l'arrivée, qui fige la barre
		retour._repit = 0.0
	p.repit = false
	_t = _scene.get_node("FaconsDeJouer/Tisseombre")
	_t.explique = true
	if "tenue" in mots:
		await _la_tenue(p)
		quit()
		return
	_scene.get_node("FaconsDeJouer").prendre("tisseombre")
	for cote: float in [-2.0, 1.5]:
		_poser(_joueur.devant() * 7.0 + _joueur.devant().cross(Vector3.UP) * cote)
	_joueur.get_node("Ciblage").choisir(_ennemis[0])
	await _attendre(1.0)
	p.restaurer_tout()
	var combat := _joueur.get_node("CombatJoueur")
	if "cape" in mots:
		await _la_cape()
		quit()
		return
	if "dispersion" in mots:
		await _la_dispersion(combat)
		quit()
		return

	combat.lancer(Tisseombre.FORME)
	await _attendre(0.5)
	_t._temps = 14.0
	combat.lancer(Tisseombre.MALEDICTION)
	await _attendre(0.45)
	await _prendre("1-forme")

	_t._abandonner()
	_t._lachee = true
	_t._relachee = 5.0
	_t._temps = 35.0
	p.definir_pv(roundi(p.obtenir_pv_max() * 0.6))
	combat._recharges.clear()
	combat.lancer(Tisseombre.DERNIER_MOT)
	await _attendre(0.35)
	_t.reste = 0.2
	await _attendre(0.05)
	await _prendre("2-abandon")

	# Une vraie zone du Vide, celle du Sorcier, à côté des fils du héros.
	_t.reste = 0.8
	var zone: Node3D = load("res://scenes/effets_zone/vide.tscn").instantiate()
	zone.relief = zone.relief_du_monde(_scene)
	_scene.add_child(zone)
	var ou: Vector3 = _joueur.global_position + _joueur.devant() * 7.0 + _joueur.devant().cross(Vector3.UP) * 6.5
	var forme: Array = EffetZone.rond(ZONE_M)
	zone.annoncer(Transform3D(Basis.IDENTITY, ou), forme[0], forme[1], ou)
	for i in 50:
		zone.suivre(i / 70.0)
		if i == 40:
			_t._maudits.clear()
			_t._maudire(_ennemis[1])
			_t.frappe_du_dernier_mot.emit(_ennemis[0])
		await process_frame
	await _prendre("3-avec-une-attaque")

	_cacher_l_interface()
	var camera := Camera3D.new()
	camera.fov = 45.0
	_scene.add_child(camera)
	camera.look_at_from_position(_joueur.global_position + _joueur.devant() * 3.6 + Vector3(0.9, 1.4, 0.0),
		_joueur.global_position + Vector3.UP * 1.0)
	camera.current = true
	_t._temps = 35.0
	await _attendre(0.4)
	await _prendre("4-de-pres")
	quit()


# La cape rongée, au repos sous trois angles, en courant, puis dans la forme du Vide.
func _la_cape() -> void:
	_cacher_l_interface()
	for e in _ennemis:
		e.free()
	var camera := Camera3D.new()
	camera.fov = 40.0
	_scene.add_child(camera)
	var lampe := OmniLight3D.new()  # le sous-bois cache les déchirures
	lampe.omni_range = 9.0
	lampe.light_energy = 1.6
	lampe.position = Vector3(1.2, 1.4, 0.0)
	camera.add_child(lampe)
	camera.current = true
	var ici := _joueur.global_position
	var angles := {"dos": 180.0, "cote": 110.0, "face": 20.0}
	for angle: String in angles:
		await _attendre(0.8)
		var vers: Vector3 = _joueur.devant().rotated(Vector3.UP, deg_to_rad(angles[angle]))
		camera.look_at_from_position(_joueur.global_position + vers * 3.4 + Vector3.UP * 1.5,
			_joueur.global_position + Vector3.UP * 0.95)
		await _prendre("cape-" + angle)
	await _en_courant(camera, 180.0, "cape-course")
	for temps: float in [5.0, 40.0]:  # les trous s'agrandissent
		_joueur.global_position = ici
		_t._entrer()
		_t._temps = temps
		_t.reste = 1.0
		await _en_courant(camera, 180.0, "cape-forme-%d-s" % roundi(temps))
		_t.couper_sans_mal("photo")
		_t._epuise = 0.0
		await _attendre(0.5)


# De près, de trois quarts : la brume de Dispersion, puis la même la nuit (soleil éteint).
func _la_dispersion(combat: Node) -> void:
	_cacher_l_interface()
	var camera := Camera3D.new()
	camera.fov = 45.0
	_scene.add_child(camera)
	var vers: Vector3 = _joueur.devant().rotated(Vector3.UP, deg_to_rad(35.0))
	camera.look_at_from_position(_joueur.global_position + vers * 4.2 + Vector3.UP * 1.6,
		_joueur.global_position + Vector3.UP * 1.0)
	camera.current = true
	var duree := float(Tisseombre.reglages()["dispersion"]["duree_s"])
	var milieu := minf(0.8, duree * 0.45)  # quand on la voit pleine, quelle que soit sa durée
	await _attendre(0.5)
	await _prendre("dispersion-1-avant")
	combat.lancer(Tisseombre.DISPERSION)
	await _attendre(0.1)
	await _prendre("dispersion-2-entree")
	await _attendre(milieu - 0.1)
	await _prendre("dispersion-3-pendant")
	await _attendre(duree - milieu + 0.15)
	await _prendre("dispersion-4-sortie")
	await _attendre(1.0)
	# En pleine course : il court déjà quand il se disperse, la fumée s'étire derrière lui.
	combat._recharges.clear()
	_joueur.cap += deg_to_rad(VERS_LE_CHATEAU)
	Input.action_press("avancer")
	await _attendre(0.7)
	combat.lancer(Tisseombre.DISPERSION)
	await _attendre(milieu)
	var cote: Vector3 = _joueur.devant().rotated(Vector3.UP, deg_to_rad(120.0))
	camera.look_at_from_position(_joueur.global_position + cote * 4.5 + Vector3.UP * 1.8,
		_joueur.global_position + Vector3.UP * 0.9)
	await _prendre("dispersion-6-course")
	Input.action_release("avancer")
	_joueur.cap -= deg_to_rad(VERS_LE_CHATEAU)
	await _attendre(duree + 0.5)
	camera.look_at_from_position(_joueur.global_position + vers * 4.2 + Vector3.UP * 1.6,
		_joueur.global_position + Vector3.UP * 1.0)
	for lampe: DirectionalLight3D in _scene.find_children("*", "DirectionalLight3D", true, false):
		lampe.light_energy *= 0.05
	for monde: WorldEnvironment in _scene.find_children("*", "WorldEnvironment", true, false):
		monde.environment = monde.environment.duplicate()
		monde.environment.ambient_light_energy *= 0.1
		monde.environment.background_energy_multiplier *= 0.1
	combat._recharges.clear()
	combat.lancer(Tisseombre.DISPERSION)
	await _attendre(milieu)
	await _prendre("dispersion-5-nuit")


# Le même endroit, de face et de dos : son arc et son armure, puis ce que prête le Tisseombre.
func _la_tenue(p: Personnage) -> void:
	p.equipement.equiper_objet("arme", "arc:rare:30")
	p.equipement.equiper_objet("torse", "cuirasse:rare:30")
	_cacher_l_interface()
	var camera := Camera3D.new()
	camera.fov = 40.0
	_scene.add_child(camera)
	camera.current = true
	for moment: String in ["avant", "apres"]:
		if moment == "apres":
			_scene.get_node("FaconsDeJouer").prendre("tisseombre")
		await _attendre(1.0)
		for angle: Array in [["face", 25.0], ["dos", 200.0]]:
			var vers: Vector3 = _joueur.devant().rotated(Vector3.UP, deg_to_rad(angle[1]))
			camera.look_at_from_position(_joueur.global_position + vers * 3.6 + Vector3.UP * 1.5,
				_joueur.global_position + Vector3.UP * 1.0)
			await _prendre("tenue-%s-%s" % [moment, angle[0]])


# En pleine course, la cape dans le vent.
func _en_courant(camera: Camera3D, degres: float, nom: String) -> void:
	_joueur.cap += deg_to_rad(VERS_LE_CHATEAU)
	Input.action_press("avancer")
	await _attendre(1.0)
	var suivi: Vector3 = _joueur.devant().rotated(Vector3.UP, deg_to_rad(degres))
	camera.look_at_from_position(_joueur.global_position + suivi * 3.8 + Vector3.UP * 1.6,
		_joueur.global_position + Vector3.UP * 0.95)
	await _prendre(nom)
	Input.action_release("avancer")
	_joueur.cap -= deg_to_rad(VERS_LE_CHATEAU)


func _cacher_l_interface() -> void:
	for calque: CanvasLayer in root.find_children("*", "CanvasLayer", true, false):
		calque.visible = false


# Un mannequin de paille : il ne meurt pas et ne bouge pas.
func _poser(ecart: Vector3) -> void:
	var e: Node3D = load("res://scenes/mannequin.tscn").instantiate()
	e.position = _joueur.global_position + ecart
	_scene.add_child(e)
	_ennemis.append(e)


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
