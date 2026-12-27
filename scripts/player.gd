extends CharacterBody3D
## =========================================================================
## player.gd — Étape 1.4 : saut + animations KayKit
## =========================================================================
## - Déplacement horizontal relatif à la caméra (étape 1.3, inchangé)
## - Gravité simple + saut avec l'action "sauter", uniquement au sol et sur
##   appui (front montant via Input.is_action_just_pressed), pas de double saut
## - Le corps Player ne tourne JAMAIS ; seul Knight.rotation.y s'oriente,
##   et UNIQUEMENT sous l'effet de "avancer"/"reculer" (pas chassé exclu,
##   voir point 6 de _physics_process)
## - Animations KayKit chargées depuis les .glb séparés et appliquées au
##   Skeleton3D de Knight (Idle_A, Walking_A, Running_A, Jump_Full_Short)
##
## Actions de la table d'entrées (project.godot [input], codes physiques,
## donc indépendantes de la disposition clavier QWERTZ/QWERTY) :
##   "avancer" / "reculer"                -> axe avant/arrière (W/S), oriente le chevalier
##   "pas_gauche" / "pas_droite"          -> pas chassé latéral (Q/E), N'oriente PAS le chevalier
##   "sauter"                              -> barre espace
## Le pivot clavier (A/D, "pivoter_gauche"/"pivoter_droite") ne concerne pas
## ce script : il tourne la caméra, voir camera_rig.gd.

const Etourdissement := preload("res://scripts/etourdissement.gd")

# --- Animations KayKit -----------------------------------------------------
# Les animations ne sont PAS dans Knight.glb : elles sont dans les deux .glb
# du pack Rig_Medium (même squelette "Rig_Medium" que Knight.glb).
const ANIMATIONS_GENERAL := preload(
	"res://assets/kaykit/adventurers/Animations/gltf/Rig_Medium/Rig_Medium_General.glb"
)
const ANIMATIONS_MOVEMENT := preload(
	"res://assets/kaykit/adventurers/Animations/gltf/Rig_Medium/Rig_Medium_MovementBasic.glb"
)
const BIBLIOTHEQUE_ANIMS := "kaykit"

# Noms exacts trouvés dans les .glb (librairie préfixée "kaykit/").
const ANIM_IDLE := "kaykit/Idle_A"
const ANIM_MARCHE := "kaykit/Walking_A"
const ANIM_COURSE := "kaykit/Running_A"
const ANIM_SAUT := "kaykit/Jump_Full_Short"
const ANIMS_A_CHARGER := ["Idle_A", "Walking_A", "Running_A", "Jump_Full_Short"]
const ANIMS_EN_BOUCLE := ["Idle_A", "Walking_A", "Running_A"]
const SEUIL_COURSE := 3.0  # au-dessus de cette vitesse (m/s) : Running_A
# Running_A est à sa cadence normale à cette vitesse (m/s) ; au-delà elle
# accélère pour limiter le glissement des pieds, sans dépasser CADENCE_MAX.
const ALLURE_COURSE := 5.0
const CADENCE_MAX := 2.0

# --- Réglages modifiables dans l'Inspecteur (nœud Player) ----------------
@export var vitesse: float = 10.0           # vitesse horizontale (m/s)
@export var gravite: float = 18.0           # gravité (m/s²)
@export var force_saut: float = 7.5         # vitesse verticale initiale du saut
@export var vitesse_rotation: float = 12.0  # vitesse d'orientation du chevalier
## Décalage d'orientation en radians. KayKit regarde vers +Z : 0.0 convient.
## Si un jour le modèle marche à reculons, mettre PI (3.14159) ici.
@export var decalage_orientation: float = 0.0

@onready var knight: Node3D = $Knight
@onready var camera: Camera3D = $CameraPivot/PitchPivot/SpringArm3D/Camera3D
@onready var animation_player: AnimationPlayer = $AnimationPlayer

var _animation_courante := ""       # évite de relancer la même animation

func _ready() -> void:
	# L'AnimationPlayer est enfant de Player mais ses pistes ciblent Knight
	# (les chemins sont relatifs au nœud Knight, ex. "Skeleton3D:hips").
	animation_player.root_node = animation_player.get_path_to(knight)
	_charger_animations_kaykit()

func _physics_process(delta: float) -> void:
	# En vol (tremplin), vol_plane.gd fait tout le déplacement.
	if $VolPlane.actif():
		$VolPlane.avancer(delta)
		return
	# --- 1) Saut + gravité ------------------------------------------------
	# IMPORTANT : si le saut démarre, on ne remet PAS velocity.y à 0 dans la
	# même frame. La remise à 0 n'a lieu que si on reste au sol sans sauter.
	var etourdi := Etourdissement.est_etourdi(self)
	if is_on_floor():
		if Input.is_action_just_pressed("sauter") and not etourdi:
			velocity.y = force_saut
		else:
			velocity.y = 0.0
	else:
		velocity.y -= gravite * delta

	# --- 2) Lecture des actions de déplacement (table d'entrées) ----------
	# input_avant : axe avant/arrière (W/S) -> oriente le chevalier.
	# input_lateral : pas chassé (Q/E) -> déplace SANS orienter le chevalier.
	var input_avant := Input.get_axis("reculer", "avancer")
	var input_lateral := Input.get_axis("pas_gauche", "pas_droite")
	if etourdi:
		input_avant = 0.0
		input_lateral = 0.0

	# --- 3) Base horizontale de la caméra en espace GLOBAL ----------------
	var cam_basis := camera.global_basis

	var forward := -cam_basis.z
	forward.y = 0.0
	if forward.length_squared() > 0.0:
		forward = forward.normalized()

	var right := cam_basis.x
	right.y = 0.0
	if right.length_squared() > 0.0:
		right = right.normalized()

	# --- 4) Direction de déplacement relative à la caméra -----------------
	# direction_face : composante avant/arrière SEULE, sert uniquement à
	# orienter le chevalier (point 6). Le pas chassé n'y participe jamais.
	var direction_face := forward * input_avant
	if direction_face.length_squared() > 0.0:
		direction_face = direction_face.normalized()

	# direction : mouvement complet (avant/arrière + latéral), normalisé
	# pour ne pas aller plus vite en diagonale.
	var direction := forward * input_avant + right * input_lateral
	if direction.length_squared() > 0.0:
		direction = direction.normalized()

	# --- 5) Vitesse horizontale constante ---------------------------------
	velocity.x = direction.x * vitesse
	velocity.z = direction.z * vitesse
	# Une capacité (dash) peut imposer son propre déplacement.
	var imposee := Vector3.ZERO
	var combat := get_node_or_null("CombatJoueur")
	if combat != null:
		imposee = combat.vitesse_imposee(delta)
	if imposee != Vector3.ZERO:
		velocity.x = imposee.x
		velocity.z = imposee.z

	# --- 6) Orientation du chevalier (Knight uniquement) ------------------
	# Pilotée UNIQUEMENT par direction_face : un pas chassé pur (Q ou E
	# seul) laisse knight.rotation.y strictement inchangé.
	if direction_face.length_squared() > 0.0 and imposee == Vector3.ZERO:
		var cible := atan2(direction_face.x, direction_face.z) + decalage_orientation
		knight.rotation.y = lerp_angle(
			knight.rotation.y, cible, clampf(vitesse_rotation * delta, 0.0, 1.0)
		)

	# --- 7) Déplacement avec collisions -----------------------------------
	move_and_slide()

	# --- 8) Machine d'état des animations ---------------------------------
	if imposee == Vector3.ZERO:
		_mettre_a_jour_animation()

## Fait rejouer l'animation de l'état courant (après un geste de combat).
func reprendre_animation() -> void:
	_animation_courante = ""

## Charge les animations des .glb Rig_Medium et les copie dans une
## AnimationLibrary sur l'AnimationPlayer, avec les pistes redirigées vers
## le Skeleton3D de Knight. Aucun fichier de Knight.glb n'est modifié.
func _charger_animations_kaykit() -> void:
	var squelette := _trouver_skeleton(knight)
	if squelette == null:
		push_warning("player.gd : Skeleton3D introuvable dans Knight.glb")
		return

	# Chemin du Skeleton3D relatif au root_node de l'AnimationPlayer (Knight).
	var racine_anim := animation_player.get_node(animation_player.root_node)
	var chemin_squelette := racine_anim.get_path_to(squelette)

	var bibliotheque := AnimationLibrary.new()
	for scene_anim in [ANIMATIONS_GENERAL, ANIMATIONS_MOVEMENT]:
		# On instancie temporairement le .glb d'animations pour lire son
		# AnimationPlayer, puis on le libère (aucun mannequin ne reste en scène).
		var temp: Node = scene_anim.instantiate()
		var source_ap := _trouver_animation_player(temp)
		if source_ap != null:
			var noms_source := source_ap.get_animation_list()
			for nom in ANIMS_A_CHARGER:
				if bibliotheque.has_animation(nom):
					continue
				# Tolère une librairie nommée dans le .glb source
				# (ex. "Rig/Idle_A") en cherchant le nom exact ou son suffixe.
				var nom_source := ""
				for candidat in noms_source:
					if candidat == nom or String(candidat).ends_with("/" + nom):
						nom_source = candidat
						break
				if nom_source == "":
					continue
				var anim := source_ap.get_animation(nom_source).duplicate(true) as Animation
				# Les pistes du .glb source ciblent son propre "Skeleton3D".
				# On réécrit la partie nœud pour viser le Skeleton3D de Knight
				# en conservant le nom d'os (subname après ":").
				_rediriger_pistes(anim, chemin_squelette)
				# Locomotion et idle bouclent ; le saut est joué une fois.
				anim.loop_mode = (
					Animation.LOOP_LINEAR
					if nom in ANIMS_EN_BOUCLE
					else Animation.LOOP_NONE
				)
				bibliotheque.add_animation(nom, anim)
		temp.free()

	if bibliotheque.get_animation_list().size() > 0:
		animation_player.add_animation_library(BIBLIOTHEQUE_ANIMS, bibliotheque)

## Réécrit chaque piste de type "chemin:os" pour qu'elle pointe vers le
## Skeleton3D cible : remplace la partie nœud, garde le nom d'os.
func _rediriger_pistes(anim: Animation, chemin_squelette: NodePath) -> void:
	for i in range(anim.get_track_count()):
		var ancien_chemin := anim.track_get_path(i)
		var nom_os := ancien_chemin.get_concatenated_subnames()
		if nom_os != "":
			anim.track_set_path(
				i, NodePath(str(chemin_squelette) + ":" + String(nom_os))
			)

## Cherche récursivement le Skeleton3D sous un nœud.
func _trouver_skeleton(noeud: Node) -> Skeleton3D:
	if noeud is Skeleton3D:
		return noeud as Skeleton3D
	for enfant in noeud.get_children():
		var resultat := _trouver_skeleton(enfant)
		if resultat != null:
			return resultat
	return null

## Cherche récursivement l'AnimationPlayer d'un .glb importé.
func _trouver_animation_player(noeud: Node) -> AnimationPlayer:
	if noeud is AnimationPlayer:
		return noeud as AnimationPlayer
	for enfant in noeud.get_children():
		var resultat := _trouver_animation_player(enfant)
		if resultat != null:
			return resultat
	return null

## Choisit l'animation selon l'état et ne la relance que si elle change.
func _mettre_a_jour_animation() -> void:
	var anim_voulue := ANIM_IDLE
	var vitesse_horizontale := Vector2(velocity.x, velocity.z).length()

	if not is_on_floor() or velocity.y > 0.0:
		# En l'air (montée, retombée ou tout juste décollé) : animation de saut.
		anim_voulue = ANIM_SAUT
	elif vitesse_horizontale > 0.1:
		# Au sol et en mouvement : course si rapide, sinon marche.
		anim_voulue = ANIM_COURSE if vitesse_horizontale > SEUIL_COURSE else ANIM_MARCHE

	if anim_voulue != _animation_courante and animation_player.has_animation(anim_voulue):
		var cadence := 1.0
		if anim_voulue == ANIM_COURSE:
			cadence = minf(vitesse / ALLURE_COURSE, CADENCE_MAX)
		animation_player.play(anim_voulue, -1.0, cadence)
		_animation_courante = anim_voulue
