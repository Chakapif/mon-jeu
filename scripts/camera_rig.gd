extends Node3D
## =========================================================================
## camera_rig.gd — Caméra 3e personne et souris, comme dans WoW (#95)
## =========================================================================
## Ce script est posé sur CameraPivot (enfant de Player) :
##   Player
##   └── CameraPivot (yaw)            <- ce script
##       └── PitchPivot (pitch)
##           └── SpringArm3D          <- longueur = zoom, collision_mask = 1
##               └── Camera3D         <- current = true
##
## Le bras voit le terrain et les murs (calque 1), pas les arbres (calque 3).
## Sa forme sphérique évite qu'il rate le terrain. CameraPivot n'est pas
## interpolé (il tourne à chaque image) ; la caméra, elle, l'est.
##
## Dos au mur, le bras n'a plus de place et la caméra finit dans la tête du héros.
## Système « camera_dos_au_mur » : elle passe alors au-dessus de lui, peu à peu, et
## regarde un peu plus bas. Jamais de côté : gauche et droite restent au joueur.
##
## Commandes :
##   - Clic gauche MAINTENU : la caméra tourne autour du héros, qui garde son cap
##   - Clic droit MAINTENU  : la caméra et le héros tournent ensemble
##   - Les deux             : le héros avance (lu par player.gd)
##   - A / D                : tournent le héros, la caméra suit. Avec le clic
##                            droit maintenu, pas de côté (lu par player.gd), sauf
##                            avec le système « a_d_tournent » : clavier_tourne()
##   - Molette              : zoom (spring_length entre zoom_min et zoom_max)
##   - Quand le héros se déplace sans bouton tenu, la caméra revient derrière lui
##
## La souris ne doit JAMAIS rester capturée (#74) :
##   - un bouton n'est tenu que si l'appui a eu lieu dans le monde, pas sur
##     l'interface (_unhandled_input)
##   - ensuite tout est lu dans _input, AVANT l'interface : le curseur caché est
##     au centre de la fenêtre, un panneau y avalerait le relâchement
##   - _process vérifie à chaque image que les boutons sont vraiment tenus
##   - perte de focus, pause, scène quittée ou fenêtre qui montre le curseur
##     lâchent tout
##
## Un clic ne déplace pas le curseur : la rotation ne commence qu'après
## "souris_seuil_rotation_px" pixels de mouvement (data/reglages.json). En
## dessous, la souris n'est pas capturée ; c'est aussi la limite d'un clic bref
## pour dialogue.gd. Une vraie rotation cache le curseur, puis le rend toujours à
## l'endroit de l'appui.
##
## Le corps Player ne tourne JAMAIS : ce nœud tourne autour de lui, et le cap du
## héros est une valeur de player.gd.

const VITESSE_MONTEE := 8.0   # m/s, au plus ; trois fois plus pour redescendre
const VITESSE_RECUL := 15.0   # m/s, quand il y a de nouveau de la place
const Calques := preload("res://scripts/calques.gd")
const HAUTEUR_OEIL := 1.6     # m : celle de combat_joueur.gd, d'où partent les tirs

# --- Réglages modifiables dans l'Inspecteur (nœud CameraPivot) ------------
@export var sensibilite: float = 0.003          # radians par pixel de souris
@export var pitch_min_deg: float = -60.0        # limite basse (caméra haute)
@export var pitch_max_deg: float = 20.0         # limite haute du bras (caméra basse)
@export var zoom_min: float = 2.0               # longueur minimale du bras
@export var zoom_max: float = 8.0               # longueur maximale du bras
@export var zoom_pas: float = 0.5               # pas de zoom par cran de molette
@export var vitesse_pivot_clavier: float = 2.5  # radians/s, A/D ("pivoter_*")
@export var vitesse_retour: float = 2.0         # radians/s au plus, retour derrière le héros
@export var douceur_retour: float = 3.0         # plus petit = fin du retour plus douce

@onready var pitch_pivot: Node3D = $PitchPivot
@onready var spring_arm: SpringArm3D = $PitchPivot/SpringArm3D
@onready var _camera: Camera3D = $PitchPivot/SpringArm3D/Camera3D
@onready var _joueur := get_parent() as CharacterBody3D

## Boutons tenus dont l'appui a commencé dans le monde.
var clic_gauche := false
var clic_droit := false
## La souris tourne la vue et le héros sans bouton tenu, curseur caché. Demandé par
## longue_vue.gd ; une fenêtre qui montre le curseur, ou la pause, y met fin.
var vue_libre := false:
	set(libre):
		if libre == vue_libre:
			return
		if libre and not en_rotation():
			position_curseur = get_viewport().get_mouse_position()
		vue_libre = libre
		if libre:
			_chemin = Catalogue.reglage("souris_seuil_rotation_px")  # tout mouvement compte
			aligner_le_heros()
			_cacher_curseur()
		elif not en_rotation():
			_rendre_curseur()
## La pause ne rend pas le curseur. Demandé par longue_vue.gd, qui met le jeu en pause
## pour viser et garde la souris.
var souris_gardee := false
## Le clic gauche maintenu tourne aussi le héros. Demandé par longue_vue.gd en vol, où
## le clic droit maintenu sert à viser.
var gauche_tourne_le_heros := false
## A et D servent à autre chose : ils ne tournent rien. Demandé par soldat/avion.gd.
var a_d_prises := false
## A et D font les pas de côté, Q et E tournent. Demandé par le Soldat du futur, à pied.
var a_d_de_cote := false
## Vrai pendant la rotation à la souris.
var curseur_cache := false
## Où remettre le curseur ensuite (coordonnées du viewport).
var position_curseur := Vector2.ZERO
## Ce que le vol (vol_plane.gd), le Géant (ultimes.gd) et s_ecarter ajoutent au bras : la
## molette règle le zoom choisi, sans compter ce recul. Chacun y ajoute le sien et ne
## retire que lui.
var recul_ajoute := 0.0
## La souris du système. Un test met la sienne : sans fenêtre, il n'y en a pas.
var souris: Object = Input
## Une autre caméra prend la souris quand elle est à l'écran : la vue de près de l'arène
## (exposition.gd). Appelée avec (lacet, tangage, crans de molette) en radians, comme
## tourner() ; elle rend vrai si elle s'en est servie, et rien d'autre ne bouge. Le seuil,
## le curseur caché et le clic bref restent ceux du jeu.
var guide := Callable()

var _chemin := 0.0       # pixels parcourus par la souris depuis l'appui
var _capturee := false   # le système a bien capturé la souris (pas sans fenêtre)
var _serree := 0.0       # 0 : de la place derrière le héros ; 1 : dos au mur
var _retenue := INF      # longueur du bras à ne pas dépasser (m)
## Posé par fondu_arbres.gd : longueur du bras à ne pas dépasser, ce qui reste du décor (le sol
## qui le porte, un mur porteur) cacherait le héros. INF : rien.
var devant_le_decor := INF
var _montee_notee := false
var _leve := 0.0         # radians : la caméra levée en plus du bras, pour voir au-dessus
var _leve_note := false
var _embrasure := false  # la caméra est dans une meurtrière (voir _dans_l_embrasure)
var _ecart := Vector2.ZERO  # ce que s_ecarter a ajouté : au bras (m), au regard (degrés)
var _glisse: Tween

func _ready() -> void:
	# Au démarrage, la souris est visible et non capturée.
	souris.mouse_mode = Input.MOUSE_MODE_VISIBLE

	# Exclut le Player (capsule de collision) du rayon du SpringArm3D :
	# sinon le bras s'arrêterait sur le joueur lui-même.
	if _joueur != null:
		spring_arm.add_excluded_object(_joueur.get_rid())
		process_physics_priority = 1
	else:
		# Posée sans héros (un test, par exemple) : rien à piloter.
		set_process(false)
		set_physics_process(false)
		set_process_input(false)
		set_process_unhandled_input(false)

func _exit_tree() -> void:
	_tout_lacher()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT or what == NOTIFICATION_PAUSED and not souris_gardee:
		_tout_lacher()

func _process(delta: float) -> void:
	# Filet de sécurité : un relâchement jamais reçu ne bloque pas la souris.
	if clic_gauche and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_relacher(MOUSE_BUTTON_LEFT)
	if clic_droit and not Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		_relacher(MOUSE_BUTTON_RIGHT)
	# Une fenêtre vient de montrer le curseur (F1, terminal...) : il est à elle.
	if _capturee and souris.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		_tout_lacher()

	# A/D tournent le héros, en plus de la souris. Sans « a_d_tournent », ce sont des pas
	# de côté quand elle le tourne.
	var pivot := Input.get_axis("pivoter_gauche", "pivoter_droite")
	if a_d_de_cote:
		pivot = Input.get_axis("pas_gauche", "pas_droite")
	if pivot != 0.0 and (clavier_tourne() or a_d_de_cote and not a_d_prises):
		tourner(-pivot * vitesse_pivot_clavier * delta, 0.0, true)

	# En déplacement, la caméra revient derrière le héros, en ralentissant à la fin.
	if _joueur.en_deplacement and not en_rotation():
		var ecart := angle_difference(rotation.y, _joueur.cap + PI)
		rotation.y += clampf(ecart * douceur_retour, -vitesse_retour, vitesse_retour) * delta

# Après le bras, qui vient de placer la caméra (process_physics_priority).
func _physics_process(delta: float) -> void:
	# Levée seulement le bras au plus bas : un script qui a remis le bras ailleurs la rabaisse.
	if _leve != 0.0 and pitch_pivot.rotation.x < deg_to_rad(pitch_max_deg) - 0.001:
		_lever(0.0)
	if _dans_l_embrasure():
		return
	_camera.position.z = minf(_camera.position.z, devant_le_decor)
	var court := Catalogue.reglage("camera_bras_court_m")
	var place := _place_derriere(court)
	if place >= court and _serree == 0.0 and _retenue == INF:
		return
	# Tout de suite : elle ne passe pas par-dessus le mur, qui cacherait le héros.
	if place < court:
		_retenue = place
	else:
		_retenue += VITESSE_RECUL * delta
		if _retenue >= spring_arm.spring_length:
			_retenue = INF
	_camera.position.z = minf(_camera.position.z, _retenue)

	# Peu à peu : elle monte, sans traverser le plafond, et regarde plus bas.
	var rayon: float = spring_arm.shape.radius
	_serree = move_toward(_serree, 1.0 - clampf((place - rayon) / (court - rayon), 0.0, 1.0),
		delta / Catalogue.reglage("camera_montee_s"))
	var part := smoothstep(0.0, 1.0, _serree)
	var hauteur := part * _libre(Vector3.UP, Catalogue.reglage("camera_montee_m"))
	pitch_pivot.position.y = move_toward(pitch_pivot.position.y, hauteur,
		VITESSE_MONTEE * delta * (1.0 if hauteur > pitch_pivot.position.y else 3.0))
	# Les yeux levés exprès au-dessus du bras (_leve) : elle ne regarde plus plus bas.
	var regard := pitch_pivot.rotation.x
	var levee := _leve / maxf(deg_to_rad(Catalogue.reglage("camera_regard_haut_deg") - pitch_max_deg), 0.001)
	spring_arm.rotation.x = part * (1.0 - clampf(levee, 0.0, 1.0)) \
		* (minf(regard, deg_to_rad(Catalogue.reglage("camera_regard_bas_deg"))) - regard)
	_noter_la_montee()

# Le clic droit tenu, face à une meurtrière (sa « CollisionMeurtriere », calque des créneaux) :
# la caméra passe dans l'embrasure, à hauteur d'œil, comme l'œil de combat_joueur.gd ; on ne
# vise pas dans la pierre. « camera_meurtriere_m » : à quelle distance devant le héros (0 : jamais).
func _dans_l_embrasure() -> bool:
	var avance: float = Catalogue.reglage("camera_meurtriere_m")
	var devant := Vector3.ZERO
	if avance > 0.0 and clic_droit and _joueur.is_physics_processing():
		devant = -global_basis.z
		devant.y = 0.0
		devant = devant.normalized()
		var ceinture := _joueur.global_position + Vector3.UP * 0.6
		var touche := get_world_3d().direct_space_state.intersect_ray(
			PhysicsRayQueryParameters3D.create(ceinture, ceinture + devant * avance, Calques.CRENEAUX))
		if touche.is_empty() or not _est_une_meurtriere(touche):
			devant = Vector3.ZERO
	var dedans := devant != Vector3.ZERO
	if dedans != _embrasure:
		_embrasure = dedans
		var debug := get_node("/root/Debug")
		debug.noter("camera", ("dans l'embrasure d'une meurtrière, %.1f m devant le héros, en %s" % [avance,
			debug.lieu(_joueur.global_position)]) if dedans else "sortie de l'embrasure, en %s" % debug.lieu(_joueur.global_position))
	if dedans:
		_camera.global_position = _joueur.global_position + Vector3.UP * HAUTEUR_OEIL + devant * avance
	return dedans


static func _est_une_meurtriere(touche: Dictionary) -> bool:
	var corps := touche["collider"] as CollisionObject3D
	if corps == null:
		return false
	var forme := corps.shape_owner_get_owner(corps.shape_find_owner(touche["shape"])) as Node
	return forme != null and (String(forme.name).begins_with("CollisionMeurtriere") or forme.has_meta("meurtriere"))


# Une ligne au journal de partie à chaque fois qu'elle est montée.
func _noter_la_montee() -> void:
	if _serree == 0.0:
		_montee_notee = false
	elif _serree > 0.9 and not _montee_notee:
		_montee_notee = true
		var debug := get_node("/root/Debug")
		debug.noter("camera", "dos au mur : au-dessus du héros (+%.1f m) en %s" % [
			pitch_pivot.position.y, debug.lieu(_joueur.global_position)])

# Mètres libres derrière le héros, au plus [param court]. Mesurés à la hauteur
# normale, pas à celle où elle est montée : au-dessus d'un muret, elle retrouverait
# de la place, et redescendrait sans fin. En vol, les tirs suivent la caméra : elle
# n'y change rien. Le héros figé (canon, trajet), la caméra est à un autre script.
func _place_derriere(court: float) -> float:
	if not Catalogue.systeme_actif("camera_dos_au_mur") or not _joueur.is_physics_processing() \
			or spring_arm.spring_length <= court or _joueur.get_node("VolPlane").actif():
		return court
	return _libre(pitch_pivot.global_basis.z, court)

# Mètres libres depuis le héros vers [param sens], au plus [param longueur].
func _libre(sens: Vector3, longueur: float) -> float:
	var requete := PhysicsShapeQueryParameters3D.new()
	requete.shape = spring_arm.shape
	requete.transform.origin = global_position
	requete.motion = sens * longueur
	requete.collision_mask = spring_arm.collision_mask
	requete.exclude = [_joueur.get_rid()]
	return get_world_3d().direct_space_state.cast_motion(requete)[0] * longueur

# Un appui n'arrive ici que si l'interface ne l'a pas pris.
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		_appuyer(event)

# Rotation en cours : la souris est à nous, avant l'interface. Mouvement et
# relâchement ne sont pas marqués comme traités : d'autres scripts s'en servent
# pour reconnaître un clic droit bref (parler, désigner un ennemi).
func _input(event: InputEvent) -> void:
	if not en_rotation():
		return
	if event is InputEventMouseMotion:
		_suivre(event.relative)
	elif event is InputEventMouseButton:
		if not event.pressed:
			_relacher(event.button_index)
		elif clic_gauche or clic_droit:
			_appuyer(event)
			get_viewport().set_input_as_handled()

## Vrai tant que la souris tient la caméra.
func en_rotation() -> bool:
	return clic_gauche or tourne_le_heros()

## Vrai quand la souris tourne aussi le héros.
func tourne_le_heros() -> bool:
	return clic_droit or vue_libre or clic_gauche and gauche_tourne_le_heros

## Vrai quand A et D tournent le héros ; faux, ce sont des pas de côté (player.gd). Avec le
## système « a_d_tournent » (carte d'essai), toujours vrai.
func clavier_tourne() -> bool:
	return not a_d_prises and (not tourne_le_heros() or Catalogue.systeme_actif("a_d_tournent"))

# Seul ce qui dépasse le seuil tourne la vue : elle part de zéro, sans saut.
func _suivre(mouvement: Vector2) -> void:
	var seuil := Catalogue.reglage("souris_seuil_rotation_px")
	var avant := _chemin
	_chemin += mouvement.length()
	if _chemin <= seuil:
		return
	if avant < seuil:
		mouvement *= (_chemin - seuil) / mouvement.length()
	_cacher_curseur()
	if _guidee(-mouvement.x * sensibilite, -mouvement.y * sensibilite, 0):
		return
	tourner(-mouvement.x * sensibilite, -mouvement.y * sensibilite, tourne_le_heros())

func _guidee(lacet: float, tangage: float, crans: int) -> bool:
	return guide.is_valid() and guide.call(lacet, tangage, crans)

## Tourne la caméra (radians). [param avec_le_heros] : le cap tourne d'autant.
## Le bras est borné pour ne pas passer sous le sol ni au-dessus de la tête. Plus haut que
## sa limite basse, la caméra seule se lève, jusqu'à « camera_regard_haut_deg » : on voit
## au-dessus de soi, la caméra restant où elle est.
func tourner(yaw: float, pitch: float, avec_le_heros: bool) -> void:
	rotation.y += yaw
	var bras_max := deg_to_rad(pitch_max_deg)
	var haut := maxf(bras_max, deg_to_rad(Catalogue.reglage("camera_regard_haut_deg")))
	var leve := _leve if pitch_pivot.rotation.x >= bras_max - 0.001 else 0.0
	var regard := clampf(pitch_pivot.rotation.x + leve + pitch, deg_to_rad(pitch_min_deg), haut)
	pitch_pivot.rotation.x = minf(regard, bras_max)
	_lever(regard - pitch_pivot.rotation.x)
	if avec_le_heros:
		_joueur.tourner(yaw)

## Combien la caméra est levée en plus du bras (radians).
func levee() -> float:
	return _leve

func _lever(angle: float) -> void:
	if angle == _leve:
		return
	_leve = angle
	_camera.rotation.x = angle + deg_to_rad(_ecart.y)
	if angle == 0.0:
		_leve_note = false
	elif angle > deg_to_rad(30.0) and not _leve_note:
		_leve_note = true
		var debug := get_node("/root/Debug")
		debug.noter("camera", "regarde au-dessus du héros : %d° au-dessus de l'horizon, en %s" % [
			roundi(rad_to_deg(pitch_pivot.rotation.x + angle)), debug.lieu(_joueur.global_position)])

## Contre un monstre immense : le bras s'allonge jusqu'à [param longueur] m, et la vue se
## lève de [param regard_deg]. En douceur, en [param duree] s ; (0, 0) : elle revient. La
## molette et l'angle choisis par la personne ne bougent pas, et le bras voit les murs.
func s_ecarter(longueur: float, regard_deg: float, duree: float) -> void:
	if not is_inside_tree():
		return
	var but := Vector2(maxf(longueur - spring_arm.spring_length + recul_ajoute, 0.0), regard_deg)
	if _glisse != null:
		_glisse.kill()
	_glisse = create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	_glisse.tween_method(_prendre_l_ecart, _ecart, but, duree).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

# Seul ce qui change est ajouté : le vol et le Géant règlent le même bras.
func _prendre_l_ecart(ecart: Vector2) -> void:
	spring_arm.spring_length += ecart.x - _ecart.x
	recul_ajoute += ecart.x - _ecart.x
	_camera.rotation.x = _leve + deg_to_rad(ecart.y)
	_ecart = ecart

## Le héros prend la direction de la caméra. Le chevalier s'y tourne en douceur.
func aligner_le_heros() -> void:
	_joueur.cap = rotation.y + PI  # la caméra regarde vers -Z, les modèles vers +Z

func _appuyer(clic: InputEventMouseButton) -> void:
	match clic.button_index:
		MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT:
			if not en_rotation():
				position_curseur = clic.position
				_chemin = 0.0
			if clic.button_index == MOUSE_BUTTON_LEFT:
				clic_gauche = true
				if gauche_tourne_le_heros:
					aligner_le_heros()
			else:
				clic_droit = true
				aligner_le_heros()
		MOUSE_BUTTON_WHEEL_UP:
			if not _guidee(0.0, 0.0, -1):
				_zoomer(-zoom_pas)
		MOUSE_BUTTON_WHEEL_DOWN:
			if not _guidee(0.0, 0.0, 1):
				_zoomer(zoom_pas)

func _relacher(bouton: MouseButton) -> void:
	if bouton == MOUSE_BUTTON_LEFT:
		clic_gauche = false
	elif bouton == MOUSE_BUTTON_RIGHT:
		clic_droit = false
	if not en_rotation():
		_rendre_curseur()

func _tout_lacher() -> void:
	clic_gauche = false
	clic_droit = false
	vue_libre = false
	_rendre_curseur()

func _cacher_curseur() -> void:
	if not curseur_cache:
		curseur_cache = true
		souris.mouse_mode = Input.MOUSE_MODE_CAPTURED
		_capturee = souris.mouse_mode == Input.MOUSE_MODE_CAPTURED

# Le curseur caché est au centre de la fenêtre. S'il ne l'a pas été, on n'y
# touche pas : il est peut-être déjà dans une autre fenêtre.
func _rendre_curseur() -> void:
	souris.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if not curseur_cache:
		return
	curseur_cache = false
	_capturee = false
	# Une fois visible seulement : capturé, Windows le garde au centre. Arrondi :
	# Godot coupe les décimales, et la fenêtre agrandie étire le jeu.
	souris.warp_mouse((get_viewport().get_final_transform() * position_curseur).round())

## Molette vers le haut = rapproche la caméra, vers le bas = l'éloigne.
func _zoomer(pas: float) -> void:
	spring_arm.spring_length = clampf(spring_arm.spring_length - recul_ajoute + pas,
		zoom_min, zoom_max) + recul_ajoute
