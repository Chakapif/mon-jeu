extends Node3D
## =============================================================================
## canon.gd — Le canon : on entre dedans, on vise, on part en vol plané
## =============================================================================
## À poser sur un sol plat (scenes/canon.tscn). F ou clic droit : le héros entre. La
## souris vise, des points montrent la courbe et un anneau le point d'arrivée si
## l'on ne touche plus à rien. Clic gauche : il part ; en haut de la courbe,
## vol_plane.gd ouvre la voile et le joueur dirige. F ou Échap : il ressort.
##
## La courbe est calculée par vol_plane.gd, avec les règles du vol lui-même.
## Puissance et angles : bdd/data/canon.json.

const ToucheFouiller := preload("res://scripts/touche_fouiller.gd")
const Signes := preload("res://scripts/signes/signes.gd")
const CHEMIN_REGLAGES := "res://scripts/bdd/data/canon.json"
const VISEE := "res://scripts/apercu_lancer.gd"  # chargé seulement avec « canon_realiste »
## Le modèle réaliste (habits_canon.gd), posé si son système est allumé.
const HABITS := "res://scenes/canon_realiste.tscn"
## Le dessus du canon (m), où le héros caché reste assis.
const SELLE := 1.65
## Tant qu'un nœud est dans ce groupe, Échap n'ouvre pas le menu (menu_pause.gd).
const GROUPE := &"fenetres_ouvertes"

## Ces touches ouvrent une fenêtre : le héros ressort, et elles font leur travail.
const FENETRES: Array[Key] = [KEY_F3, KEY_F9, KEY_ENTER, KEY_KP_ENTER]
const FENETRES_ACTIONS: Array[StringName] = [&"fiches_essais", &"liste_essais"]

## Où pointe le fût, tous les 45° : un cap de 0 regarde vers +Z, le sud.
const CAPS := ["sud", "sud-est", "est", "nord-est", "nord", "nord-ouest", "ouest", "sud-ouest"]

## Là où les ennemis montent chercher le héros (« ennemis_dans_les_tours »), le canon se
## pousse d'autant : contre le garde-corps, il fermait un coin où personne n'allait.
@export var ecart_pour_les_ennemis := Vector3.ZERO

## Le héros vient d'être tiré.
signal tire

var reglages: Dictionary
var occupe := false
var lacet := 0.0   # radians, comme le cap du héros
var angle := 0.0   # degrés au-dessus de l'horizon
## La courbe prévue ; son dernier point est l'arrivée.
var courbe := PackedVector3Array()
## Vrai si l'on peut tirer là : pas dans un mur, pas sur les îles fermées.
var permis := false

var _joueur: CharacterBody3D
var _zoom := 0.0
var _f_a_servi := false
var _habits: Node3D  # null : le modèle d'origine
var _apercu: Node3D  # la visée sobre des objets à lancer ; null : points et rond de couleur

@onready var _tourelle: Node3D = $Tourelle
@onready var _fut: Node3D = $Tourelle/Fut
@onready var _bouche: Marker3D = $Tourelle/Fut/Bouche
@onready var _invite: Label3D = $Invite
@onready var _points: MultiMeshInstance3D = $Courbe
@onready var _arrivee: MeshInstance3D = $Arrivee


func _ready() -> void:
	add_to_group(ToucheFouiller.GROUPE)
	add_to_group(&"decor_qui_reste")  # fondu_arbres.gd : on vise avec lui, il ne s'efface jamais
	if Catalogue.systeme_actif("ennemis_dans_les_tours"):
		position += ecart_pour_les_ennemis
	_invite.text = ToucheFouiller.invite("entrer dans le canon")
	Signes.ecrire(_invite)
	reglages = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN_REGLAGES))
	angle = float(reglages["angle_repos"])
	lacet = _tourelle.global_rotation.y
	_points.multimesh = _points.multimesh.duplicate()
	_points.multimesh.instance_count = int(reglages["points_max"])
	_montrer(false)
	if Catalogue.systeme_actif("canon_realiste"):
		_apercu = (load(VISEE) as GDScript).new()
		add_child(_apercu)
		_habits = (load(HABITS) as PackedScene).instantiate()
		_tourelle.add_child(_habits)
		_habits.position.y = -_tourelle.position.y
		_fut.get_node("Modele").visible = false
	_orienter()


func _montrer(visee: bool) -> void:
	if _apercu != null:  # montré par _prevoir(), avec la courbe
		_apercu.cacher()
		return
	_points.visible = visee
	_arrivee.visible = visee


func _trouver_joueur() -> CharacterBody3D:
	return get_tree().get_first_node_in_group("joueur") as CharacterBody3D


func a_portee() -> bool:
	var joueur := _trouver_joueur()
	return joueur != null and joueur.get_node("CombatJoueur").est_vivant() \
		and joueur.is_on_floor() and not joueur.get_node("VolPlane").actif() \
		and joueur.global_position.distance_to(global_position) <= float(reglages["portee"])


func entrer() -> void:
	if occupe or not a_portee():
		return
	_joueur = _trouver_joueur()
	occupe = true
	add_to_group(GROUPE)
	_joueur.get_node("CombatJoueur").interrompre()
	_joueur.velocity = Vector3.ZERO
	_joueur.set_physics_process(false)
	_joueur.knight.visible = false
	var camera: Node3D = _joueur.camera_rig
	camera._tout_lacher()
	for quoi: String in ["set_process", "set_process_input", "set_process_unhandled_input"]:
		camera.call(quoi, false)
	_zoom = camera.spring_arm.spring_length - camera.recul_ajoute  # le Géant peut finir ici
	camera.spring_arm.spring_length = float(reglages["recul_camera"])
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	get_viewport().gui_release_focus()
	_noter("entré en %s%s" % [get_node("/root/Debug").lieu(global_position), ", canon réaliste" if _habits != null else ""])
	_viser(Vector2.ZERO)
	_montrer(true)


# Une fois le clic fini : la caméra le reçoit aussi, et rendrait le curseur.
## Pourquoi on n'y entre pas maintenant (refus.gd), "" si on y entre.
func raison_du_refus() -> String:
	return "le héros est déjà au canon" if occupe else ""


func clic_droit() -> bool:
	if occupe:
		return false
	entrer.call_deferred()
	return true


## Le héros ressort à côté du canon, sans tirer.
func sortir(pourquoi := "par le joueur") -> void:
	if not occupe:
		return
	var place := _place_libre()
	_liberer(pourquoi)
	if place != Vector3.INF:
		_joueur.global_position = place
	_joueur.reset_physics_interpolation()


# [param sans_tirer] : pourquoi, s'il n'est pas parti en boulet.
func _liberer(sans_tirer := "") -> void:
	occupe = false
	if sans_tirer != "":
		_noter("sorti sans tirer, " + sans_tirer)
	remove_from_group(GROUPE)
	_montrer(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if not is_instance_valid(_joueur):
		return
	_joueur.set_physics_process(true)
	_joueur.knight.visible = true
	var camera: Node3D = _joueur.camera_rig
	for quoi: String in ["set_process", "set_process_input", "set_process_unhandled_input"]:
		camera.call(quoi, true)
	camera.spring_arm.spring_length = _zoom + camera.recul_ajoute


func tirer() -> void:
	if not occupe:
		return
	if not permis:
		_jouer("refus")
		_noter("tir refusé, %s" % _visee())
		return
	var vitesse := direction() * float(reglages["puissance"])
	var place := _place_libre()
	_noter("tiré, %s" % _visee())
	_liberer()
	_joueur.global_position = _bouche.global_position
	_joueur.cap = lacet
	_joueur.reset_physics_interpolation()
	var vol: Node3D = _joueur.get_node("VolPlane")
	vol.tirer(vitesse)
	if place != Vector3.INF:
		vol.point_de_depart = place  # sur le sol, pas dans le fût
	if _habits != null:
		_habits.tirer()
	else:
		for effet: CPUParticles3D in [$Tourelle/Fut/Bouche/Fumee, $Tourelle/Fut/Bouche/Eclats]:
			effet.restart()
	_jouer("canon")
	var recul := create_tween()
	recul.tween_property(_fut, "position:z", -0.25, 0.06)
	recul.tween_property(_fut, "position:z", 0.0, 0.6)
	tire.emit()


func _noter(message: String) -> void:
	get_node("/root/Debug").noter("canon", message)


func _visee() -> String:
	var arrivee := "" if courbe.is_empty() else ", arrivée prévue à %d m" % roundi(
		Vector2(courbe[-1].x - global_position.x, courbe[-1].z - global_position.z).length())
	return "cap %s, angle %d°, force %d m/s%s" % [CAPS[posmod(roundi(lacet / (PI / 4.0)), 8)],
		roundi(angle), roundi(float(reglages["puissance"])), arrivee]


## Là où pointe le fût.
func direction() -> Vector3:
	var a := deg_to_rad(angle)
	return Vector3(sin(lacet) * cos(a), sin(a), cos(lacet) * cos(a))


func _viser(souris: Vector2) -> void:
	lacet = wrapf(lacet - souris.x * _sensibilite(), -PI, PI)
	angle = clampf(angle - rad_to_deg(souris.y * _sensibilite()),
		float(reglages["angle_min"]), float(reglages["angle_max"]))
	_orienter()


func _sensibilite() -> float:
	return float(reglages["sensibilite"])


func _orienter() -> void:
	_tourelle.global_rotation = Vector3(0.0, lacet, 0.0)
	_fut.rotation.x = -deg_to_rad(angle)
	if _habits != null:
		_habits.orienter(angle)


func _process(_delta: float) -> void:
	_invite.visible = not occupe and a_portee()


func _physics_process(_delta: float) -> void:
	if not occupe:
		return
	if not is_instance_valid(_joueur) or not _joueur.get_node("CombatJoueur").est_vivant():
		_liberer("mort")
		return
	# Une fenêtre attend du texte (terminal) : le clavier et la souris sont à elle.
	if get_viewport().gui_get_focus_owner() != null:
		sortir("une fenêtre s'ouvre")
		return
	# Emmené ailleurs (« Y aller », partie chargée) : il n'est plus dans le canon.
	if _joueur.global_position.distance_to(global_position) > float(reglages["portee"]) + 1.0:
		_liberer("emmené ailleurs")
		return
	# Sur le canon, pas dedans : une partie enregistrée ici se reprend debout.
	_joueur.global_position = global_position + Vector3.UP * SELLE
	var camera: Node3D = _joueur.camera_rig
	camera.rotation.y = lacet + PI
	camera.pitch_pivot.rotation.x = deg_to_rad(lerpf(float(reglages["regard_bas"]), float(reglages["regard_haut"]),
		inverse_lerp(float(reglages["angle_min"]), float(reglages["angle_max"]), angle)))
	_prevoir()


func _prevoir() -> void:
	var vol: Node3D = _joueur.get_node("VolPlane")
	var depart := _bouche.global_position
	courbe = vol.prevoir(depart, direction() * float(reglages["puissance"]))
	var exclus: Array[RID] = [_joueur.get_rid()]
	var mur := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 1.0, depart + direction() * 1.0, 1, exclus)
	permis = courbe.size() > 1 and get_world_3d().direct_space_state.intersect_ray(mur).is_empty() \
		and not vol.trop_pres_des_iles(courbe)
	if _apercu != null:
		if courbe.size() > 1:
			_apercu.refuser(not permis)
			_apercu.montrer(courbe, clampf(courbe[-1].distance_to(get_viewport().get_camera_3d().global_position) * 0.03, 1.0, 8.0))
		else:
			_apercu.cacher()
		return
	var nombre := mini(courbe.size() - 1, _points.multimesh.instance_count)
	_points.global_transform = Transform3D.IDENTITY
	_points.multimesh.visible_instance_count = nombre
	var oeil := get_viewport().get_camera_3d().global_position
	for i in nombre:
		var p := courbe[i * (courbe.size() - 1) / maxi(nombre, 1) + 1]
		# Plus gros au loin : la courbe se voit jusqu'au bout.
		var taille := clampf(p.distance_to(oeil) * 0.012, 0.08, 2.0)
		_points.multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * taille), p))
	if courbe.size() > 1:
		var fin := courbe[-1]
		var large := clampf(fin.distance_to(oeil) * 0.03, 1.0, 8.0)
		_arrivee.global_transform = Transform3D(Basis.from_scale(Vector3(large, 1.0, large)), fin + Vector3.UP * 0.3)
	var couleur := Color(1.0, 0.85, 0.25) if permis else Color(1.0, 0.2, 0.15)
	(_arrivee.material_override as StandardMaterial3D).albedo_color = couleur
	(_points.material_override as StandardMaterial3D).albedo_color = couleur


# Dans le canon, la souris et les touches sont pour lui, avant l'interface.
func _input(evenement: InputEvent) -> void:
	if not occupe:
		return
	if evenement is InputEventMouseMotion:
		_viser(evenement.relative)
	elif evenement is InputEventMouseButton:
		if evenement.button_index == MOUSE_BUTTON_LEFT and evenement.pressed:
			tirer()
	elif evenement.is_action_pressed("fouiller") or evenement.is_action_pressed("pause"):
		sortir()
	elif evenement is InputEventKey and (evenement.physical_keycode in FENETRES
			or FENETRES_ACTIONS.any(func(a: StringName) -> bool: return evenement.is_action(a))):
		if evenement.pressed:
			sortir("une fenêtre s'ouvre")
		return
	elif not evenement is InputEventKey:
		return
	get_viewport().set_input_as_handled()


# F sert aussi à fouiller et à ramasser : l'ordre est celui de touche_fouiller.gd.
func _shortcut_input(evenement: InputEvent) -> void:
	if not occupe and evenement.is_action_pressed("fouiller") and a_portee():
		_f_a_servi = true
		entrer()


func _unhandled_key_input(evenement: InputEvent) -> void:
	if _f_a_servi and evenement.is_action_pressed("fouiller"):
		_f_a_servi = false
		ToucheFouiller.absorber(self)


# Un endroit plat autour du canon où le héros tient debout ; INF s'il n'y en a pas.
func _place_libre() -> Vector3:
	var espace := get_world_3d().direct_space_state
	var sauvegarde := get_node("/root/Sauvegarde")
	for rayon: float in [1.6, 2.0, 1.2]:
		for i in 12:
			var a := lacet + PI + TAU * i / 12.0
			var ou := global_position + Vector3(sin(a) * rayon, 0.0, cos(a) * rayon)
			var sol := espace.intersect_ray(PhysicsRayQueryParameters3D.create(
				ou + Vector3.UP, ou + Vector3.DOWN * 0.3, 1, [_joueur.get_rid()]))
			if not sol.is_empty() and sauvegarde.position_valide(_joueur, sol["position"] + Vector3.UP * 0.02):
				return sol["position"] + Vector3.UP * 0.02
	return Vector3.INF


func _jouer(evenement: String) -> void:
	var sons := get_node_or_null("/root/Sons")
	if sons != null:
		sons.jouer(evenement, global_position)


func _notification(quoi: int) -> void:
	if quoi == NOTIFICATION_WM_WINDOW_FOCUS_IN and occupe:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _exit_tree() -> void:
	if occupe:
		_liberer()
