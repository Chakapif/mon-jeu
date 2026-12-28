extends Node
## =============================================================================
## vol_mj.gd — Voler partout, la longue-vue en main, pour observer la carte
## =============================================================================
## Enfant du joueur, posé par longue_vue.gd. Tant que la longue-vue est en main :
## « sauter » décolle puis monte, « marcher » (Maj) ou « descendre » descend, et le
## terrain touché en descendant finit le vol. Touches de course pour avancer, 1 et 2
## pour la vitesse. Sans limite de temps ni de hauteur. La molette garde son zoom.
## Changer d'arme arrête le vol : le joueur retombe, protégé jusqu'au sol.
##
## On traverse tout sauf le terrain : murs, arbres, îles et barrière de foudre ne
## gênent pas pour observer, et l'on ne passe pas sous la carte en descendant. Les
## ennemis croient le joueur mort (combat_joueur.gd) et rien ne le blesse.
##
## Un mode à part de vol_plane.gd : celui-ci déclenche les règles de l'évènement
## (dragon, tremplins, atterrissage), qui ne doivent pas voir ce vol.

## Vrai au décollage, faux quand le joueur retouche le sol.
signal change(en_vol: bool)

enum Etat { SOL, VOL, CHUTE }

const Calques := preload("res://scripts/calques.gd")
const HAUT_DU_MONDE := 3000.0
## Pour sortir d'un mur ou d'un rocher en s'éteignant : on remonte, de ce pas.
const PAS_DE_SORTIE := 0.5
const SORTIE_MAX := 150.0

var reglages: Dictionary  # longue_vue.json
var etat := Etat.SOL
var tenue := false        # la longue-vue est en main
var vitesse := 0.0        # gardée d'un vol à l'autre
## Où le vol a commencé : c'est ce point que la sauvegarde garde en vol.
var point_de_depart: Vector3

var _avant := {}  # ce que le vol change, à remettre
var _touches: Label

@onready var _joueur: CharacterBody3D = get_parent()
@onready var _combat: Node = _joueur.get_node("CombatJoueur")


## Vrai si ce joueur vole avec la longue-vue : l'évènement et le dragon l'ignorent.
static func en_vol(joueur: Node) -> bool:
	var vol := joueur.get_node_or_null("VolMJ")
	return vol != null and vol.actif()


func _ready() -> void:
	vitesse = reglages["vitesse_vol"]
	var calque := CanvasLayer.new()
	_touches = Label.new()
	_touches.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_touches.offset_top = 64.0
	_touches.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_touches.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_touches.add_theme_constant_override("outline_size", 6)
	_touches.add_theme_color_override("font_outline_color", Color.BLACK)
	calque.add_child(_touches)
	add_child(calque)
	tenir(false)


## Vrai du décollage jusqu'au retour au sol.
func actif() -> bool:
	return etat != Etat.SOL


## La longue-vue est prise en main, ou quittée.
func tenir(en_main: bool) -> void:
	tenue = en_main
	if not tenue:
		eteindre()
	set_process_input(tenue)
	_montrer_les_touches()


func allumer() -> void:
	# Ni mort, ni pendant une scène qui retient le joueur.
	if etat == Etat.VOL or etat == Etat.SOL and (not _joueur.is_physics_processing()
			or not _combat.est_vivant() or _combat._en_mort()):
		return
	_joueur.get_node("VolPlane").arreter()
	_combat.interrompre()
	if etat == Etat.SOL:
		point_de_depart = _joueur.global_position
		_avant = {"couche": _joueur.collision_layer, "masque": _joueur.collision_mask,
			"bas": _joueur.camera_rig.pitch_min_deg, "haut": _joueur.camera_rig.pitch_max_deg,
			"mode": _joueur.motion_mode}
		change.emit(true)
		get_node("/root/Debug").noter("longue_vue", "envol en " + get_node("/root/Debug").lieu(point_de_depart))
	etat = Etat.VOL
	_combat.intouchable = true
	_combat.ignore_des_ennemis = true
	_joueur.set_physics_process(false)  # player.gd : ni marche ni gravité
	_joueur.get_node("VolPlane").set_physics_process(false)  # il décroche un joueur immobile
	_joueur.motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	_joueur.collision_layer = 0
	_joueur.collision_mask = Calques.SOL
	_joueur.velocity = Vector3.ZERO
	_joueur.camera_rig.pitch_min_deg = reglages["regard_bas_degres"]
	_joueur.camera_rig.pitch_max_deg = reglages["regard_haut_degres"]
	_montrer_les_touches()


## En l'air, le joueur retombe ; il reste protégé jusqu'au sol.
func eteindre() -> void:
	if etat != Etat.VOL:
		return
	etat = Etat.CHUTE
	_joueur.collision_layer = _avant["couche"]
	_joueur.collision_mask = _avant["masque"]
	_joueur.motion_mode = _avant["mode"]
	_joueur.velocity = Vector3.ZERO
	_sortir_du_decor()
	_joueur.set_physics_process(true)
	_joueur.get_node("VolPlane").set_physics_process(true)
	_joueur.reprendre_animation()
	var rig: Node3D = _joueur.camera_rig
	rig.pitch_min_deg = _avant["bas"]
	rig.pitch_max_deg = _avant["haut"]
	rig.tourner(0.0, 0.0, false)  # ramène le regard dans ses bornes
	_montrer_les_touches()


func _physics_process(delta: float) -> void:
	if etat == Etat.CHUTE and _joueur.is_on_floor():
		etat = Etat.SOL
		_combat.intouchable = false
		_combat.ignore_des_ennemis = false
		change.emit(false)
		get_node("/root/Debug").noter("longue_vue", "posé en " + get_node("/root/Debug").lieu(_joueur.global_position))
	if etat != Etat.VOL:
		return
	var direction: Vector3 = _joueur.direction_demandee()
	_joueur.en_deplacement = direction != Vector3.ZERO  # la caméra revient derrière
	direction.y = Input.get_action_strength("sauter") \
		- maxf(Input.get_action_strength("marcher"), Input.get_action_strength("descendre"))
	_joueur.velocity = direction * vitesse
	_joueur.move_and_slide()
	var chevalier: Node3D = _joueur.knight
	chevalier.rotation.y = lerp_angle(chevalier.rotation.y, _joueur.cap,
		clampf(_joueur.vitesse_rotation * delta, 0.0, 1.0))
	if direction.y < 0.0 and _joueur.get_slide_collision_count() > 0:
		eteindre()  # posé : seul le terrain l'arrête


# Avant l'interface : 1 et 2 y lancent les sorts, impossibles avec la longue-vue.
func _input(evenement: InputEvent) -> void:
	var touche := evenement as InputEventKey
	if touche == null or not touche.pressed or touche.alt_pressed:
		return
	if touche.is_action_pressed("sauter") and etat != Etat.VOL:
		allumer()
	elif touche.physical_keycode == KEY_1:
		changer_la_vitesse(-1.0)
	elif touche.physical_keycode == KEY_2:
		changer_la_vitesse(1.0)
	else:
		return
	get_viewport().set_input_as_handled()


## [param crans] positif : plus vite.
func changer_la_vitesse(crans: float) -> void:
	vitesse = clampf(vitesse * pow(reglages["pas_vitesse_vol"], crans),
		reglages["vitesse_vol_min"], reglages["vitesse_vol_max"])
	_montrer_les_touches()


func _montrer_les_touches() -> void:
	_touches.visible = tenue
	_touches.text = "%s   ·   1 / 2 : vol moins vite / plus vite (%d m/s)\nMaintenir clic droit : viser   ·   Molette : zoom   ·   %s : ranger la longue-vue" % [
		"Espace : monter   ·   Maj : descendre, et se poser" if etat == Etat.VOL else "Espace : s'envoler",
		roundi(vitesse), _touche_pour_ranger()]


# La case de la barre d'objets où elle se trouve, sinon une arme du sac.
func _touche_pour_ranger() -> String:
	var case: int = get_node("/root/Joueur").barre_objets.find("longue_vue")
	return "Alt + %d" % (case + 1) if case >= 0 else "clic droit sur une arme du sac (B)"


# Éteint dans un mur : on ressort par le haut. Hors de la carte : retour au départ.
func _sortir_du_decor() -> void:
	var espace := _joueur.get_world_3d().direct_space_state
	var ici := _joueur.global_position
	var sol := PhysicsRayQueryParameters3D.create(Vector3(ici.x, HAUT_DU_MONDE + maxf(ici.y, 0.0), ici.z),
		Vector3(ici.x, -HAUT_DU_MONDE, ici.z), Calques.SOL)
	if espace.intersect_ray(sol).is_empty():
		ici = point_de_depart
	var corps := _joueur.get_node("Collision") as CollisionShape3D
	var place := PhysicsShapeQueryParameters3D.new()
	place.shape = corps.shape
	place.collision_mask = Calques.OBSTACLES
	place.exclude = [_joueur.get_rid()]
	var monte := 0.0
	while monte < SORTIE_MAX:
		place.transform = Transform3D(Basis.IDENTITY, ici + corps.position + Vector3.UP * (monte + 0.05))
		if espace.intersect_shape(place, 1).is_empty():
			break
		monte += PAS_DE_SORTIE
	ici.y += monte
	if ici != _joueur.global_position:
		_joueur.global_position = ici
		_joueur.reset_physics_interpolation()
