extends Node
## =============================================================================
## vol_mj.gd — Voler partout, la longue-vue en main, pour observer la carte
## =============================================================================
## Enfant du joueur, posé par longue_vue.gd. Longue-vue en main, on marche et on saute
## comme avec une arme ; « sauter » tenu « appui_envol » secondes décolle, puis monte.
## « marcher » (Maj) ou « descendre » descend, et le premier sol sous les pieds finit le
## vol : terrain, île, pont, toit. Touches de course pour avancer, 1 et 2 pour la
## vitesse. Sans limite de temps ni de hauteur. La molette garde son zoom.
## La ranger arrête le vol : le joueur retombe, protégé jusqu'au sol.
##
## À l'horizontale et en montant, on traverse tout sauf le terrain : murs, arbres, îles
## et barrière de foudre ne gênent pas pour observer. Les ennemis croient le joueur
## mort (combat_joueur.gd) et rien ne le blesse.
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
## En descendant, le sol se cherche depuis cette hauteur au-dessus des pieds. Plus bas
## que la tête : passé dans un mur, on ne se pose pas sur son sommet.
const MARGE_DU_SOL := 0.3

var reglages: Dictionary  # longue_vue.json
var etat := Etat.SOL
var tenue := false        # la longue-vue est en main
var permis := true         # et elle permet de voler
var vitesse := 0.0        # gardée d'un vol à l'autre
## Où le vol a commencé : c'est ce point que la sauvegarde garde en vol.
var point_de_depart: Vector3

var _avant := {}  # ce que le vol change, à remettre
var _touches: Label
var _appui := -1.0  # secondes depuis l'appui sur « sauter » qui peut décoller ; -1 : aucun
var _lieu_appui: Vector3  # où il était à cet appui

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


## La longue-vue est prise en main, ou quittée. [param vole] : celle-ci permet de voler.
func tenir(en_main: bool, vole := true) -> void:
	tenue = en_main
	permis = vole
	_appui = -1.0
	if not tenue:
		eteindre()
	set_process_input(tenue and permis)
	_montrer_les_touches()


## [param depart] : d'où part le vol, s'il ne part pas d'ici (un saut l'a précédé).
func allumer(depart := Vector3.INF) -> void:
	# Ni mort, ni pendant une scène qui retient le joueur.
	if etat == Etat.VOL or etat == Etat.SOL and (not _joueur.is_physics_processing()
			or not _combat.est_vivant() or _combat._en_mort()):
		return
	_joueur.get_node("VolPlane").arreter()
	_combat.interrompre()
	if etat == Etat.SOL:
		point_de_depart = depart if depart.is_finite() else _joueur.global_position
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
	_suivre_l_appui(delta)
	if etat != Etat.VOL:
		return
	var direction: Vector3 = _joueur.direction_demandee()
	_joueur.en_deplacement = direction != Vector3.ZERO  # la caméra revient derrière
	direction.y = Input.get_action_strength("sauter") \
		- maxf(Input.get_action_strength("marcher"), Input.get_action_strength("descendre"))
	_joueur.velocity = direction * vitesse
	if direction.y < 0.0 and _se_poser(delta):
		return
	_joueur.move_and_slide()
	_rester_dans_les_limites()
	var chevalier: Node3D = _joueur.knight
	chevalier.rotation.y = lerp_angle(chevalier.rotation.y, _joueur.cap,
		clampf(_joueur.vitesse_rotation * delta, 0.0, 1.0))
	if direction.y < 0.0 and _joueur.get_slide_collision_count() > 0:
		eteindre()  # posé : seul le terrain l'arrête


# Une carte à part peut borner le vol (longue_vue.json, « vol_min », « vol_max »).
func _rester_dans_les_limites() -> void:
	var bas: Array = reglages["vol_min"]
	var haut: Array = reglages["vol_max"]
	if bas.size() == 3 and haut.size() == 3:
		_joueur.global_position = _joueur.global_position.clamp(Vector3(bas[0], bas[1], bas[2]), Vector3(haut[0], haut[1], haut[2]))


# Un appui bref est un saut ordinaire (player.gd). Tenu, il décolle. Pendant un vol de
# combat, « sauter » tenu sert déjà à monter (vol_plane.gd).
func _suivre_l_appui(delta: float) -> void:
	if _appui < 0.0:
		return
	if not Input.is_action_pressed("sauter") or etat == Etat.VOL or _joueur.get_node("VolPlane").attaques_permises():
		_appui = -1.0
		return
	_appui += delta
	if _appui >= float(reglages["appui_envol"]):
		_appui = -1.0
		allumer(_lieu_appui)


# Vrai si ce pas vers le bas atteint un sol où l'on tient debout. Le vol traverse les
# îles, les ponts et les toits : sans cela, on ne pourrait plus y marcher.
func _se_poser(delta: float) -> bool:
	var pieds := _joueur.global_position
	var pas := _joueur.velocity * delta
	var rayon := PhysicsRayQueryParameters3D.create(
		pieds + Vector3(pas.x, MARGE_DU_SOL, pas.z), pieds + pas, Calques.DECOR, [_joueur.get_rid()])
	rayon.hit_back_faces = false
	var sol := _joueur.get_world_3d().direct_space_state.intersect_ray(rayon)
	if sol.is_empty() or sol["normal"].angle_to(Vector3.UP) > _joueur.floor_max_angle:
		return false
	_joueur.global_position = sol["position"]
	eteindre()
	return true


# Avant l'interface : 1 et 2 y lancent les sorts, impossibles avec la longue-vue.
func _input(evenement: InputEvent) -> void:
	var touche := evenement as InputEventKey
	if touche == null or not touche.pressed or touche.alt_pressed:
		return
	if touche.is_action_pressed("sauter") and etat != Etat.VOL:
		_appui = 0.0
		_lieu_appui = _joueur.global_position
		return  # player.gd le lit aussi : c'est peut-être un saut
	elif etat != Etat.VOL:
		return  # au sol, 1 et 2 sont une attaque : elle fait lâcher la longue-vue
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
	_touches.text = "Maintenir clic gauche : tourner la vue%s   ·   Maintenir clic droit : viser\nClic droit : fouiller, ouvrir, parler   ·   Molette : zoom   ·   %s : la ranger" % [
		" et le vol" if etat == Etat.VOL else "", _pour_ranger()]
	if permis:
		_touches.text = "%s   ·   En vol, 1 / 2 : moins vite / plus vite (%d m/s)\n" % [
			"Espace : monter   ·   Maj : descendre, et se poser" if etat == Etat.VOL else "Maintenir Espace : s'envoler",
			roundi(vitesse)] + _touches.text


# Selon la façon de la tenir : la touche se relâche, ou s'appuie de nouveau.
func _pour_ranger() -> String:
	var touche: String = load("res://scripts/longue_vue.gd").touche()
	if touche.ends_with(" maintenu"):
		return "Relâcher " + touche.trim_suffix(" maintenu")
	return touche + ", ou un clic sur elle"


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
