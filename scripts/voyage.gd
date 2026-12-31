extends CanvasLayer
## =============================================================================
## voyage.gd — Le tunnel entre deux cartes : il cache le changement, sans écran noir
## =============================================================================
## Posé à la racine : il survit au changement de carte. Il a son propre monde 3D
## (SubViewport), avec le même train et la même galerie que gare.gd : le train y est
## immobile, ce sont les murs qui défilent, aussi longtemps qu'il le faut. Derrière :
##   1. la carte quittée s'écrit dans son fichier ;
##   2. l'autre est lue en tâche de fond ; si elle ne se lit pas, le train revient au quai
##      du départ : la première carte n'a pas bougé ;
##   3. la première sort de l'arbre et se ferme (Cartes.quitter : même ordre que
##      l'accueil), puis l'autre s'ouvre avec sa propre partie ;
##   4. son héros est mis dans le wagon de sa gare, au fond de la même galerie.
## Jamais deux cartes à la fois dans l'arbre. ResourceLoader fait la lecture en tâche de
## fond et SubViewport le monde à part : rien d'autre à écrire soi-même.
## La lecture passe par ouverture_d_avance.gd, comme à l'accueil : la scène, puis ce que la carte
## lit en s'ouvrant (sans script, le jeu tournant), et la carte quittée reste en mémoire : le
## retour ne relit rien.

const Cartes := preload("res://scripts/cartes.gd")
const Accueil := preload("res://scripts/accueil.gd")
const Tunnel := preload("res://scripts/tunnel.gd")
const Train := preload("res://scripts/train.gd")
const Voie := preload("res://scripts/voie.gd")
const OuvertureDAvance := preload("res://scripts/ouverture_d_avance.gd")
const Mots := preload("res://scripts/mots_du_chargement.gd")
const GROUPE := &"voyage"
const MORCEAUX := 7
const LONG := 12.0
const FONDU := 0.7
const HAUT_DES_RAILS := 0.2
const MARGE := 0.4         # m, entre la caméra et la pierre
const CALME := 0.05        # s : une image plus longue, la carte n'est pas encore prête
const IMAGES_CALMES := 8
const ATTENTE_CALME := 6.0

## Échoué, et pourquoi ("" : tout va bien). Pour les tests et le journal.
var echec := ""

var _gare: Node3D
var _destination := {}
var _reglages := {}
var _sens := 1.0
var _train: Train
var _murs: Array[Node3D] = []
var _defile := 0.0
var _image: SubViewportContainer
var _pivot := Node3D.new()
var _penche := Node3D.new()
var _camera := Camera3D.new()
var _recul := 0.0
var _double: Node3D
var _sensibilite := 0.003
var _depuis := 0.0


## La lecture commence dès que le train part : le tunnel en sera plus court.
static func precharger(destination: Dictionary) -> void:
	if _par_l_ouverture(destination):
		var journal: Node = (Engine.get_main_loop() as SceneTree).root.get_node_or_null("Debug")
		OuvertureDAvance.demander(destination["carte"], _scene_de(destination), journal, true)
		OuvertureDAvance.avancer(journal)
		return
	ResourceLoader.load_threaded_request(_scene_de(destination))


# Une de nos cartes : la même voie que l'accueil (ouverture_d_avance.gd). Pas la carte qu'un
# test donne exprès (« scene »).
static func _par_l_ouverture(destination: Dictionary) -> bool:
	return not destination.has("scene") and Cartes.CARTES.has(destination.get("carte", "")) \
		and OuvertureDAvance.active() and OuvertureDAvance.pour(destination["carte"])


# "scene" : seuls les tests s'en servent, pour une carte qui ne se lit pas.
static func _scene_de(destination: Dictionary) -> String:
	return destination.get("scene", Cartes.CARTES[destination["carte"]]["scene"])


static func commencer(gare: Node3D, voyageur: CharacterBody3D, destination: Dictionary) -> void:
	var voyage := new()
	voyage.name = "Voyage"
	voyage._gare = gare
	voyage._destination = destination
	voyage._reglages = gare.reglages.duplicate()
	voyage._sens = gare.train.sens
	gare.get_tree().root.add_child(voyage)
	voyage._montrer(voyageur)
	voyage._voyager()


func _init() -> void:
	layer = 105  # au-dessus de « Chargement… » (prechauffage.gd), qui tourne derrière
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group(GROUPE)


# --- Ce qu'on voit ------------------------------------------------------------

func _montrer(voyageur: CharacterBody3D) -> void:
	_image = SubViewportContainer.new()
	_image.set_anchors_preset(Control.PRESET_FULL_RECT)
	_image.stretch = true
	_image.mouse_filter = Control.MOUSE_FILTER_STOP
	_image.modulate.a = 0.0
	add_child(_image)
	var vue := SubViewport.new()
	vue.own_world_3d = true
	vue.handle_input_locally = false
	_image.add_child(vue)
	var monde := Node3D.new()
	vue.add_child(monde)
	# Des rails sous le train, si la gare du départ a les siens par leur écartement.
	var rails := Voie.droite(LONG, HAUT_DES_RAILS)
	var ecartement := float(_reglages["train"].get("ecartement_m", 0.0))
	for i in MORCEAUX:
		var bout := Tunnel.troncon(LONG)
		if ecartement > 0.0:
			Voie.poser_les_rails(bout, rails, 0.0, LONG, ecartement)
		monde.add_child(bout)
		_murs.append(bout)
	_defiler(0.0)
	_train = Train.new(_reglages["train"])
	_train.sens = _sens
	monde.add_child(_train)
	_train.placer(null, 0.0)
	_train.position.y = HAUT_DES_RAILS if ecartement > 0.0 else 0.1

	# Le voyageur : le modèle du héros tel qu'il est, armes comprises, sans ses scripts.
	_double = voyageur.knight.duplicate(0)
	monde.add_child(_double)
	_double.global_position = _train.place_du_voyageur() + voyageur.knight.position
	_double.global_rotation = voyageur.knight.global_rotation

	# La même vue que celle du héros.
	var rig: Node3D = voyageur.camera_rig
	_sensibilite = rig.sensibilite
	monde.add_child(_pivot)
	_pivot.add_child(_penche)
	_penche.add_child(_camera)
	_pivot.position = _train.place_du_voyageur() + rig.position
	_pivot.rotation.y = rig.global_rotation.y
	_penche.position = rig.pitch_pivot.position
	_penche.rotation.x = rig.pitch_pivot.rotation.x
	_recul = rig.spring_arm.spring_length
	_reculer()
	_camera.fov = voyageur.get_viewport().get_camera_3d().fov
	var air := Environment.new()
	air.background_mode = Environment.BG_COLOR
	air.background_color = Color.BLACK
	air.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	air.ambient_light_color = Color(0.45, 0.42, 0.5)
	air.ambient_light_energy = 0.5
	air.fog_enabled = true  # le bout du tunnel se perd
	air.fog_light_color = Color.BLACK
	air.fog_density = 0.035
	_camera.environment = air
	_camera.make_current()
	# Où l'on va, en bas de l'image : il se fond avec elle.
	var ou := Label.new()
	ou.name = "OuLOnVa"
	var vers: String = _destination.get("carte", "")
	ou.text = Mots.dire("voyage", [Cartes.CARTES[vers]["nom"] if Cartes.CARTES.has(vers) else vers])
	ou.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ou.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	ou.grow_horizontal = Control.GROW_DIRECTION_BOTH
	ou.offset_top -= 60.0
	ou.offset_bottom -= 60.0
	ou.add_theme_font_size_override("font_size", 22)
	ou.add_theme_constant_override("outline_size", 6)
	ou.add_theme_color_override("font_outline_color", Color.BLACK)
	_image.add_child(ou)
	Mots.noter(get_node_or_null("/root/Debug"), "train", ou.text)
	create_tween().tween_property(_image, "modulate:a", 1.0, FONDU)


# Le train va toujours vers les z qui montent, comme dans la galerie du départ.
func _defiler(metres: float) -> void:
	_defile += metres
	var tour := MORCEAUX * LONG
	for i in MORCEAUX:
		_murs[i].position.z = fposmod(i * LONG - _defile, tour) - tour / 2.0


# La caméra recule du voyageur, sans sortir des murs, du sol ni du toit.
func _reculer() -> void:
	var vers := _pivot.basis * _penche.basis.z
	var oeil := _pivot.position + _pivot.basis * _penche.position
	var place := _recul
	place = minf(place, (Tunnel.LARGEUR / 2.0 - MARGE) / maxf(absf(vers.x), 0.001))
	if vers.y > 0.0:
		place = minf(place, (Tunnel.HAUTEUR - MARGE - oeil.y) / vers.y)
	elif vers.y < 0.0:
		place = minf(place, (oeil.y - MARGE) / -vers.y)
	_camera.position.z = maxf(place, 0.5)


func _process(delta: float) -> void:
	_depuis += delta
	if _par_l_ouverture(_destination):
		OuvertureDAvance.avancer(get_node("/root/Debug"))
	var pas := float(_reglages["vitesse_m_s"]) * minf(delta, 0.1)
	_defiler(pas)
	_train.rouler(pas)
	_reculer()


# Bouton tenu, la souris tourne la vue. Rien ne descend jusqu'à la carte.
func _input(evenement: InputEvent) -> void:
	if evenement is InputEventMouseMotion \
			and evenement.button_mask & (MOUSE_BUTTON_MASK_LEFT | MOUSE_BUTTON_MASK_RIGHT):
		_pivot.rotation.y -= evenement.relative.x * _sensibilite
		_penche.rotation.x = clampf(_penche.rotation.x - evenement.relative.y * _sensibilite,
			deg_to_rad(-60.0), deg_to_rad(20.0))
	if evenement is InputEventMouse or evenement is InputEventKey and evenement.is_pressed():
		get_viewport().set_input_as_handled()


# --- Ce qui se passe derrière -------------------------------------------------

func _voyager() -> void:
	var arbre := get_tree()
	var sauvegarde := get_node("/root/Sauvegarde")
	var carte: String = _destination["carte"]
	await arbre.create_timer(FONDU).timeout
	if sauvegarde.actif and not sauvegarde.ecrire_maintenant():
		await _rebrousser("la partie n'a pas pu s'écrire")
		return
	var scene: PackedScene = await _lire(_scene_de(_destination))
	if scene == null:
		await _rebrousser("l'autre carte n'a pas pu se lire")
		return
	while _depuis < float(_reglages["tunnel_min_s"]) - FONDU:
		await arbre.process_frame

	_gare = null
	arbre.unload_current_scene()  # elle s'écrit encore une fois en sortant de l'arbre
	await arbre.process_frame
	Cartes.quitter(arbre)
	arbre.change_scene_to_packed(scene)
	await arbre.scene_changed
	arbre.root.move_child(self, -1)  # ses touches passent avant celles de la carte
	Accueil.retenir(carte)
	for i in 3:  # la position relue est rendue au héros (sauvegarde.gd)
		await arbre.physics_frame
	var gare := arbre.get_first_node_in_group("gare")
	var joueur := arbre.get_first_node_in_group("joueur") as CharacterBody3D
	if gare != null:
		gare.accueillir(joueur)
		# Dans le tunnel on roulait vers +Z ; il arrive la locomotive devant.
		_rendre_la_vue(joueur, gare.train.cap() - PI)
	await _attendre_que_tout_soit_pret()
	if gare != null:
		gare.entrer_en_gare()
	get_node("/root/Debug").noter("train", "carte changée : %s, en %.1f s de tunnel" % [carte, _depuis])
	await _disparaitre()


# La vue du tunnel rendue au héros, tournée comme la route du train.
func _rendre_la_vue(joueur: CharacterBody3D, tourne: float) -> void:
	var rig: Node3D = joueur.camera_rig
	rig.rotation.y = _pivot.rotation.y + tourne
	rig.pitch_pivot.rotation.x = _penche.rotation.x
	rig.spring_arm.spring_length = _recul
	joueur.knight.rotation.y = _double.rotation.y + tourne
	joueur.cap = joueur.knight.rotation.y - joueur.decalage_orientation


# La lecture en tâche de fond, déjà demandée au départ. null si elle échoue ou dure trop.
func _lire(chemin: String) -> PackedScene:
	if _par_l_ouverture(_destination):
		return await _lire_par_l_ouverture(chemin)
	if ResourceLoader.load_threaded_get_status(chemin) == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
		ResourceLoader.load_threaded_request(chemin)
	while _depuis < float(_reglages["attente_max_s"]):
		match ResourceLoader.load_threaded_get_status(chemin):
			ResourceLoader.THREAD_LOAD_LOADED:
				var scene := ResourceLoader.load_threaded_get(chemin) as PackedScene
				return scene if scene != null and scene.can_instantiate() else null
			ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				await get_tree().process_frame
			_:
				return null
	return null


# Par ouverture_d_avance.gd : la scène, puis ce que la carte lit en s'ouvrant, tant que le
# tunnel peut attendre. null si la scène ne se lit pas.
func _lire_par_l_ouverture(chemin: String) -> PackedScene:
	var journal := get_node("/root/Debug")
	OuvertureDAvance.demander(_destination["carte"], chemin, journal, true)
	var debut := _depuis
	while _depuis < float(_reglages["attente_max_s"]):
		OuvertureDAvance.avancer(journal)
		if OuvertureDAvance.finie() or (OuvertureDAvance.lue(chemin) == null and not OuvertureDAvance.en_lecture(chemin)):
			break
		await get_tree().process_frame
	var scene := OuvertureDAvance.lue(chemin) as PackedScene
	journal.noter("ouverture", "voyage vers %s : %s en %.1f s de tunnel, %s" % [_destination["carte"],
		"carte lue" if scene != null else "carte pas lue", _depuis - debut,
		"tout est lu" if OuvertureDAvance.finie() else "le reste se lit pendant l'arrivée"])
	return scene if scene != null and scene.can_instantiate() else null


# Le tour de caméra de prechauffage.gd est fini, et les images sont redevenues courtes.
func _attendre_que_tout_soit_pret() -> void:
	var arbre := get_tree()
	while not arbre.get_nodes_in_group("prechauffage").is_empty():
		await arbre.process_frame
	var calmes := 0
	var debut := _depuis
	while calmes < IMAGES_CALMES and _depuis - debut < ATTENTE_CALME:
		await arbre.process_frame
		calmes = calmes + 1 if arbre.root.get_process_delta_time() < CALME else 0


# La carte du départ est intacte : le train y revient.
func _rebrousser(pourquoi: String) -> void:
	echec = pourquoi
	push_warning("voyage.gd : %s" % pourquoi)
	if is_instance_valid(_gare):
		_rendre_la_vue(get_tree().get_first_node_in_group("joueur"), 0.0)
		_gare.revenir(pourquoi)
		_gare.message.emit("La voie est bloquée, retour à la gare.")
	await _disparaitre()


func _disparaitre() -> void:
	var fondu := create_tween()
	fondu.tween_property(_image, "modulate:a", 0.0, FONDU)
	await fondu.finished
	queue_free()
