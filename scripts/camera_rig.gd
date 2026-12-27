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
## Commandes :
##   - Clic gauche MAINTENU : la caméra tourne autour du héros, qui garde son cap
##   - Clic droit MAINTENU  : la caméra et le héros tournent ensemble
##   - Les deux             : le héros avance (lu par player.gd)
##   - A / D                : tournent le héros, la caméra suit. Avec le clic
##                            droit maintenu, pas de côté (lu par player.gd)
##   - Molette              : zoom (spring_length entre zoom_min et zoom_max)
##   - Quand le héros se déplace sans bouton tenu, la caméra revient derrière lui
##
## La souris ne doit JAMAIS rester capturée (#74) :
##   - un bouton n'est tenu que si l'appui a eu lieu dans le monde, pas sur
##     l'interface (_unhandled_input)
##   - ensuite tout est lu dans _input, AVANT l'interface : le curseur caché est
##     au centre de la fenêtre, un panneau y avalerait le relâchement
##   - _process vérifie à chaque image que les boutons sont vraiment tenus
##   - perte de focus, pause et scène quittée lâchent tout
##
## Le corps Player ne tourne JAMAIS : ce nœud tourne autour de lui, et le cap du
## héros est une valeur de player.gd.

# --- Réglages modifiables dans l'Inspecteur (nœud CameraPivot) ------------
@export var sensibilite: float = 0.003          # radians par pixel de souris
@export var pitch_min_deg: float = -60.0        # limite basse (caméra haute)
@export var pitch_max_deg: float = 20.0         # limite haute (caméra basse)
@export var zoom_min: float = 2.0               # longueur minimale du bras
@export var zoom_max: float = 8.0               # longueur maximale du bras
@export var zoom_pas: float = 0.5               # pas de zoom par cran de molette
@export var vitesse_pivot_clavier: float = 2.5  # radians/s, A/D ("pivoter_*")
@export var vitesse_retour: float = 2.0         # radians/s au plus, retour derrière le héros
@export var douceur_retour: float = 3.0         # plus petit = fin du retour plus douce

@onready var pitch_pivot: Node3D = $PitchPivot
@onready var spring_arm: SpringArm3D = $PitchPivot/SpringArm3D
@onready var _joueur := get_parent() as CharacterBody3D

## Boutons tenus dont l'appui a commencé dans le monde.
var clic_gauche := false
var clic_droit := false
## Vrai pendant la rotation à la souris.
var curseur_cache := false
## Où remettre le curseur ensuite (coordonnées du viewport).
var position_curseur := Vector2.ZERO
## Ce que le Géant ajoute au bras (ultimes.gd) : la molette règle le zoom choisi,
## sans compter ce recul.
var recul_ajoute := 0.0

func _ready() -> void:
	# Au démarrage, la souris est visible et non capturée.
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	# Exclut le Player (capsule de collision) du rayon du SpringArm3D :
	# sinon le bras s'arrêterait sur le joueur lui-même.
	if _joueur != null:
		spring_arm.add_excluded_object(_joueur.get_rid())
	else:
		# Posée sans héros (un test, par exemple) : rien à piloter.
		set_process(false)
		set_process_input(false)
		set_process_unhandled_input(false)

func _exit_tree() -> void:
	_tout_lacher()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT or what == NOTIFICATION_PAUSED:
		_tout_lacher()

func _process(delta: float) -> void:
	# Filet de sécurité : un relâchement jamais reçu ne bloque pas la souris.
	if clic_gauche and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_relacher(MOUSE_BUTTON_LEFT)
	if clic_droit and not Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		_relacher(MOUSE_BUTTON_RIGHT)

	# A/D tournent le héros. Avec le clic droit, ce sont des pas de côté.
	var pivot := Input.get_axis("pivoter_gauche", "pivoter_droite")
	if pivot != 0.0 and not clic_droit:
		tourner(-pivot * vitesse_pivot_clavier * delta, 0.0, true)

	# En déplacement, la caméra revient derrière le héros, en ralentissant à la fin.
	if _joueur.en_deplacement and not en_rotation():
		var ecart := angle_difference(rotation.y, _joueur.cap + PI)
		rotation.y += clampf(ecart * douceur_retour, -vitesse_retour, vitesse_retour) * delta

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
		_cacher_curseur()
		tourner(-event.relative.x * sensibilite, -event.relative.y * sensibilite, clic_droit)
	elif event is InputEventMouseButton:
		if event.pressed:
			_appuyer(event)
			get_viewport().set_input_as_handled()
		else:
			_relacher(event.button_index)

## Vrai tant qu'un bouton de la souris tient la caméra.
func en_rotation() -> bool:
	return clic_gauche or clic_droit

## Tourne la caméra (radians). [param avec_le_heros] : le cap tourne d'autant.
func tourner(yaw: float, pitch: float, avec_le_heros: bool) -> void:
	rotation.y += yaw
	# Borné pour ne pas passer sous le sol ni au-dessus de la tête.
	pitch_pivot.rotation.x = clampf(
		pitch_pivot.rotation.x + pitch, deg_to_rad(pitch_min_deg), deg_to_rad(pitch_max_deg)
	)
	if avec_le_heros:
		_joueur.tourner(yaw)

## Le héros prend la direction de la caméra. Le chevalier s'y tourne en douceur.
func aligner_le_heros() -> void:
	_joueur.cap = rotation.y + PI  # la caméra regarde vers -Z, les modèles vers +Z

func _appuyer(clic: InputEventMouseButton) -> void:
	match clic.button_index:
		MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT:
			if not en_rotation():
				position_curseur = clic.position
			if clic.button_index == MOUSE_BUTTON_LEFT:
				clic_gauche = true
			else:
				clic_droit = true
				aligner_le_heros()
		MOUSE_BUTTON_WHEEL_UP:
			_zoomer(-zoom_pas)
		MOUSE_BUTTON_WHEEL_DOWN:
			_zoomer(zoom_pas)

func _relacher(bouton: MouseButton) -> void:
	if bouton == MOUSE_BUTTON_LEFT:
		clic_gauche = false
	elif bouton == MOUSE_BUTTON_RIGHT:
		clic_droit = false
	if curseur_cache and not en_rotation():
		_rendre_curseur()
		# Une fois visible seulement : capturé, Windows le garde au centre.
		get_viewport().warp_mouse(position_curseur)

## Lâche tout sans déplacer le curseur, qui est peut-être déjà dans une autre fenêtre.
func _tout_lacher() -> void:
	clic_gauche = false
	clic_droit = false
	_rendre_curseur()

# Au premier mouvement et non à l'appui : un clic court ne fait pas clignoter le curseur.
func _cacher_curseur() -> void:
	if not curseur_cache:
		curseur_cache = true
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _rendre_curseur() -> void:
	curseur_cache = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

## Molette vers le haut = rapproche la caméra, vers le bas = l'éloigne.
func _zoomer(pas: float) -> void:
	spring_arm.spring_length = clampf(spring_arm.spring_length - recul_ajoute + pas,
		zoom_min, zoom_max) + recul_ajoute
