extends Node3D
## =========================================================================
## camera_rig.gd — Étape 1.3 : caméra 3e personne (orbite + zoom)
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
##   - Clic droit MAINTENU   : capture la souris + rotation yaw/pitch
##   - Clic droit RELÂCHÉ    : libère la souris (MOUSE_MODE_VISIBLE)
##   - Molette HAUT / BAS    : zoom (spring_length borné entre 2.0 et 8.0)
##   - A / D ("pivoter_gauche"/"pivoter_droite") : pivot yaw au clavier,
##     continu tant que la touche est maintenue, actif EN MÊME TEMPS que
##     le clic droit (les deux pilotent rotation.y, voir _process)
##
## Le Player (CharacterBody3D) ne tourne JAMAIS : seule CameraPivot tourne
## en yaw autour du joueur.

# --- Réglages modifiables dans l'Inspecteur (nœud CameraPivot) ------------
@export var sensibilite: float = 0.003          # radians par pixel de souris
@export var pitch_min_deg: float = -60.0        # limite basse (caméra haute)
@export var pitch_max_deg: float = 20.0         # limite haute (caméra basse)
@export var zoom_min: float = 2.0               # longueur minimale du bras
@export var zoom_max: float = 8.0               # longueur maximale du bras
@export var zoom_pas: float = 0.5               # pas de zoom par cran de molette
@export var vitesse_pivot_clavier: float = 2.5  # radians/s, pivot A/D ("pivoter_*")

@onready var pitch_pivot: Node3D = $PitchPivot
@onready var spring_arm: SpringArm3D = $PitchPivot/SpringArm3D

func _ready() -> void:
	# Au démarrage, la souris est visible et non capturée.
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	# Exclut le Player (capsule de collision) du rayon du SpringArm3D :
	# sinon le bras s'arrêterait sur le joueur lui-même.
	var parent := get_parent()
	if parent is CollisionObject3D:
		spring_arm.add_excluded_object((parent as CollisionObject3D).get_rid())

func _exit_tree() -> void:
	# Sécurité : si la scène est quittée pendant une capture, on libère la souris.
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _notification(what: int) -> void:
	# Sécurité : si la fenêtre perd le focus (Alt+Tab, etc.), on libère la souris.
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _process(delta: float) -> void:
	# Pivot clavier (A/D) : fait tourner tout le rig en yaw, comme un
	# glissement de souris en continu. Indépendant du clic droit : les
	# deux s'additionnent sur rotation.y s'ils sont utilisés ensemble.
	var pivot := Input.get_axis("pivoter_gauche", "pivoter_droite")
	if pivot != 0.0:
		rotation.y -= pivot * vitesse_pivot_clavier * delta

func _unhandled_input(event: InputEvent) -> void:
	# --- 1) Boutons de la souris : clic droit (capture) + molette (zoom) ---
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_RIGHT:
			if mb.pressed:
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			else:
				Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		elif mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			# Molette vers le haut = rapproche la caméra.
			spring_arm.spring_length = clampf(
				spring_arm.spring_length - zoom_pas, zoom_min, zoom_max
			)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			# Molette vers le bas = éloigne la caméra.
			spring_arm.spring_length = clampf(
				spring_arm.spring_length + zoom_pas, zoom_min, zoom_max
			)

	# --- 2) Mouvement souris : uniquement si la souris est capturée --------
	elif event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var motion := event as InputEventMouseMotion

		# Yaw : fait tourner tout le bras autour de l'axe Y du Player.
		rotation.y -= motion.relative.x * sensibilite

		# Pitch : incline le bras, borné pour ne pas passer sous le sol
		# ni au-dessus de la tête.
		pitch_pivot.rotation.x -= motion.relative.y * sensibilite
		pitch_pivot.rotation.x = clampf(
			pitch_pivot.rotation.x,
			deg_to_rad(pitch_min_deg),
			deg_to_rad(pitch_max_deg)
		)
