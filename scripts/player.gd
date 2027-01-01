extends CharacterBody3D
## =========================================================================
## player.gd — Étape 1.4 : saut + animations KayKit
## =========================================================================
## - Le héros a sa propre direction, le CAP, comme dans WoW (#95). La caméra ne
##   la change pas, sauf quand le clic droit est maintenu (voir camera_rig.gd).
## - Gravité simple + saut avec l'action "sauter", uniquement au sol et sur
##   appui (front montant via Input.is_action_just_pressed). Un second saut en
##   l'air si la tenue ou une carte le donne (styles.gd, "nombre_sauts")
## - Le corps Player ne tourne JAMAIS ; seul Knight.rotation.y s'oriente. Il
##   suit le cap, sauf pendant une attaque : il regarde alors l'ennemi visé.
## - Animations KayKit chargées depuis les .glb séparés et appliquées au
##   Skeleton3D de Knight (Idle_A, Walking_A, Running_A, Jump_Full_Short, et
##   Walking_Backwards pour reculer)
##
## Actions de la table d'entrées (project.godot [input], codes physiques,
## donc indépendantes de la disposition clavier QWERTZ/QWERTY) :
##   "avancer" / "reculer"          -> W/S, dans le cap ; reculer ne retourne pas le héros
##   "pas_gauche" / "pas_droite"    -> Q/E, pas de côté
##   "pivoter_gauche" / "pivoter_droite" -> A/D, tournent le héros (camera_rig.gd),
##                                     ou pas de côté si le clic droit est maintenu ;
##                                     avec camera_rig.a_d_de_cote, A/D et Q/E échangent leur rôle
##   "sauter"                       -> barre espace
##   "marcher" (maintenue)          -> Maj : marche au lieu de courir
##   les deux boutons de la souris  -> avancer

const Etourdissement := preload("res://scripts/etourdissement.gd")
const Nage := preload("res://scripts/nage.gd")
const LectureDAvance := preload("res://scripts/lecture_d_avance.gd")
const LimiteRattrapage := preload("res://scripts/limite_rattrapage.gd")
const BoutonSpecial := preload("res://scripts/bouton_special.gd")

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
const ANIM_PLANE := "vol/Jump_Idle"            # chargée par vol_plane.gd
const ANIM_RECUL := "recul/Walking_Backwards"  # rangée dans les squelettes
const ANIMS_A_CHARGER := ["Idle_A", "Walking_A", "Running_A", "Jump_Full_Short"]
const ANIMS_EN_BOUCLE := ["Idle_A", "Walking_A", "Running_A"]
# Running_A est à sa cadence normale à cette vitesse (m/s) ; au-delà elle
# accélère pour limiter le glissement des pieds, sans dépasser CADENCE_MAX.
const ALLURE_COURSE := 5.0
const CADENCE_MAX := 2.0

## Vitesse horizontale (m/s) : "vitesse_joueur" de data/reglages.json, qui peut
## différer d'une carte à l'autre, et ce qu'y ajoutent les talents.
var vitesse := 0.0

# --- Réglages modifiables dans l'Inspecteur (nœud Player) ----------------
## Vitesse tant que "marcher" est maintenue (m/s). Valeur provisoire (issue #2).
@export var vitesse_marche: float = 2.5
@export var part_recul: float = 0.65        # vitesse en reculant (1.0 = comme en avant)
## Vitesse de l'animation de marche arrière à un recul de 3,25 m/s.
@export var cadence_recul: float = 2.0
@export var gravite: float = 18.0           # gravité (m/s²)
@export var force_saut: float = 7.5         # vitesse verticale initiale du saut
@export var vitesse_rotation: float = 12.0  # vitesse d'orientation du chevalier
## Décalage d'orientation en radians. KayKit regarde vers +Z : 0.0 convient.
## Si un jour le modèle marche à reculons, mettre PI (3.14159) ici.
@export var decalage_orientation: float = 0.0

@onready var knight: Node3D = $Knight
@onready var camera_rig: Node3D = $CameraPivot
@onready var animation_player: AnimationPlayer = $AnimationPlayer

## Direction du héros, en radians autour de Y (0 = vers +Z, comme les modèles).
var cap := 0.0
## Vrai quand une touche, la souris ou une capacité le déplace.
var en_deplacement := false

## Plus de 0 : une façon de jouer choisit son allure (part de « vitesse ») ; Maj ne fait
## alors plus marcher.
var part_d_allure := 0.0

## Vitesse de chute à ne pas dépasser (m/s), 0 : aucune limite.
var chute_max := 0.0

var _elan := 0.0                    # vitesse verticale à prendre à la prochaine image
var _recule := false
var _sauts_en_air := 0              # sauts encore possibles sans toucher le sol
var _animation_courante := ""       # évite de relancer la même animation
var _cadence := 1.0                 # et sa vitesse
var _nage: Nage                     # null si le système « nage » est éteint

func _ready() -> void:
	_actualiser_vitesse()
	get_node("/root/Joueur").talents.change.connect(_actualiser_vitesse)
	get_node("/root/Joueur").style_change.connect(_actualiser_vitesse)
	# L'AnimationPlayer est enfant de Player mais ses pistes ciblent Knight
	# (les chemins sont relatifs au nœud Knight, ex. "Skeleton3D:hips").
	animation_player.root_node = animation_player.get_path_to(knight)
	_charger_animations_kaykit()
	AnimationsKayKit.charger(animation_player, knight, "recul",
		["Walking_Backwards"], ["Walking_Backwards"])
	cap = knight.rotation.y - decalage_orientation
	_nage = Nage.du_heros()
	LectureDAvance.poser(self)
	LimiteRattrapage.poser(self)
	if Catalogue.systeme_actif("decoincer"):
		add_child(load("res://scripts/maillages_pleins.gd").new())
	if Catalogue.reglage("bouton_du_moment") > 0.0:
		BoutonSpecial.de(self)  # l'action du moment, au-dessus de la barre d'objets
	if Catalogue.systeme_actif("deplacements_fins"):
		vitesse_rotation = Catalogue.reglage("fins_rotation_heros")
		camera_rig.vitesse_pivot_clavier = Catalogue.reglage("fins_rotation_clavier")
		# En descente rapide, les pieds restent au sol (Godot : 0,1 m).
		floor_snap_length = Catalogue.reglage("fins_accroche_sol")
		# Presque face à un mur, Godot fige le corps sous 15°. À 0, il glisserait, mais
		# il monte sur le rebord des parapets, vibre et ne peut presque plus sauter.
		wall_min_slide_angle = deg_to_rad(Catalogue.reglage("fins_mur_bloquant_deg"))
	HerosVisible.habiller(knight)

# Par son chemin : écrit "Joueur.", ce script échouerait au contrôle de syntaxe.
func _actualiser_vitesse() -> void:
	if not is_inside_tree():  # la carte vient d'être quittée
		return
	var joueur := get_node("/root/Joueur")
	vitesse = Styles.valeur(joueur, "vitesse", joueur.talents.valeur("vitesse", Catalogue.reglage("vitesse_joueur")))

func _sauter() -> void:
	velocity.y = _vitesse_de_saut()

func _vitesse_de_saut() -> float:
	return force_saut * sqrt(Styles.valeur(get_node("/root/Joueur"), "hauteur_saut", 1.0))

## Part vers le haut à la prochaine image, même les pieds au sol.
func s_elancer(vitesse_verticale: float) -> void:
	_elan = vitesse_verticale

## Ses sauts en l'air lui reviennent, comme chaque fois qu'il touche le sol.
func rendre_les_sauts() -> void:
	_sauts_en_air = roundi(Styles.valeur(get_node("/root/Joueur"), "nombre_sauts", 1.0)) - 1

## Direction horizontale du cap.
func devant() -> Vector3:
	return Vector3(sin(cap), 0.0, cos(cap))

## Direction demandée par les touches et les boutons de la souris, par rapport au
## cap ; nulle si rien n'est tenu. Sert à la marche et au vol (vol_plane.gd).
func direction_demandee() -> Vector3:
	var avance := Input.get_axis("reculer", "avancer")
	var lateral := Input.get_axis("pas_gauche", "pas_droite")
	if camera_rig.clic_gauche and camera_rig.clic_droit:
		avance += 1.0
	if camera_rig.a_d_de_cote:
		lateral = Input.get_axis("pivoter_gauche", "pivoter_droite")
	elif not camera_rig.clavier_tourne():
		lateral += Input.get_axis("pivoter_gauche", "pivoter_droite")
	# Normalisée pour ne pas aller plus vite en diagonale.
	return (devant() * clampf(avance, -1.0, 1.0)
		+ devant().cross(Vector3.UP) * clampf(lateral, -1.0, 1.0)).normalized()

## Tourne le héros de [param angle] radians (positif = vers la gauche). Le
## chevalier tourne d'autant tout de suite, sans traîner derrière la caméra. En
## vol, c'est vol_plane.gd qui l'oriente.
func tourner(angle: float) -> void:
	cap += angle
	if not _vise_un_ennemi() and not $VolPlane.actif():
		knight.rotation.y += angle

func _vise_un_ennemi() -> bool:
	var combat := get_node_or_null("CombatJoueur")
	return combat != null and combat.vise_un_ennemi()

func _physics_process(delta: float) -> void:
	# En vol (tremplin), vol_plane.gd fait tout le déplacement.
	if $VolPlane.actif():
		en_deplacement = true
		$VolPlane.avancer(delta)
		return
	# --- 1) Saut + gravité ------------------------------------------------
	# IMPORTANT : si le saut démarre, on ne remet PAS velocity.y à 0 dans la
	# même frame. La remise à 0 n'a lieu que si on reste au sol sans sauter.
	# Mort, il ne fait que tomber : ni course ni saut.
	var a_terre: bool = $RetourAuSpawn.en_cours()
	var etourdi: bool = a_terre or Etourdissement.est_etourdi(self) or $CombatJoueur.met_a_mort()
	if _elan > 0.0:
		velocity.y = _elan
		_elan = 0.0
	elif is_on_floor():
		rendre_les_sauts()
		if Input.is_action_just_pressed("sauter") and not etourdi:
			_sauter()
		else:
			velocity.y = 0.0
	# Un saut plus lent que sa montée (bond de géant) la casserait : il est gardé pour après.
	elif _sauts_en_air > 0 and not etourdi and Input.is_action_just_pressed("sauter") \
			and velocity.y <= _vitesse_de_saut():
		_sauts_en_air -= 1
		_sauter()
		# L'animation de saut est déjà en cours : on la relance.
		animation_player.stop()
		reprendre_animation()
	else:
		velocity.y -= gravite * delta
	if chute_max > 0.0:
		velocity.y = maxf(velocity.y, -chute_max)

	# --- 2) Direction de déplacement (clavier et boutons de la souris) ----
	var direction := Vector3.ZERO if etourdi else direction_demandee()
	_recule = direction.dot(devant()) < -0.01

	# --- 3) Vitesse horizontale constante, réduite en reculant ------------
	var allure := vitesse * part_d_allure if part_d_allure > 0.0 \
		else vitesse_marche if Input.is_action_pressed("marcher") else vitesse
	if _recule:
		allure *= part_recul
	allure *= get_node("/root/Joueur").personnage.effets.facteur("vitesse")
	if _nage != null:
		allure *= _nage.facteur(self)
	velocity.x = direction.x * allure
	velocity.z = direction.z * allure
	# Une capacité (dash) peut imposer son propre déplacement.
	var imposee := Vector3.ZERO
	var combat := get_node_or_null("CombatJoueur")
	if combat != null:
		velocity.x *= combat.facteur_vitesse()
		velocity.z *= combat.facteur_vitesse()
		imposee = combat.vitesse_imposee(delta)
	if imposee != Vector3.ZERO:
		velocity.x = imposee.x
		velocity.z = imposee.z
	en_deplacement = direction != Vector3.ZERO or imposee != Vector3.ZERO

	# --- 4) Orientation du chevalier (Knight uniquement) ------------------
	if not _vise_un_ennemi():
		knight.rotation.y = lerp_angle(
			knight.rotation.y, cap + decalage_orientation,
			clampf(vitesse_rotation * delta, 0.0, 1.0)
		)

	# --- 5) Déplacement avec collisions -----------------------------------
	move_and_slide()

	# --- 6) Machine d'état des animations ---------------------------------
	# Étourdi ou mort, c'est un autre script qui anime le chevalier.
	if imposee == Vector3.ZERO and not etourdi:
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
		anim_voulue = ANIM_PLANE if $CombatJoueur.plane() else ANIM_SAUT
	elif vitesse_horizontale > 0.1:
		# Au sol et en mouvement : course si rapide, sinon marche. Le seuil est à
		# mi-chemin des deux allures : il suit les réglages.
		var seuil := (vitesse_marche + vitesse) / 2.0
		anim_voulue = ANIM_COURSE if vitesse_horizontale > seuil else ANIM_MARCHE
		if _recule:
			anim_voulue = ANIM_RECUL

	# La marche arrière suit l'allure : elle ralentit avec Maj.
	var cadence := 1.0
	if anim_voulue == ANIM_RECUL:
		cadence = minf(cadence_recul * vitesse_horizontale / (ALLURE_COURSE * part_recul),
			CADENCE_MAX)
	elif anim_voulue == ANIM_COURSE:
		cadence = minf(vitesse / ALLURE_COURSE, CADENCE_MAX)

	if (anim_voulue != _animation_courante or not is_equal_approx(cadence, _cadence)) \
			and animation_player.has_animation(anim_voulue):
		# Rejouer l'animation en cours change sa vitesse sans la reprendre au début.
		animation_player.play(anim_voulue, -1.0, cadence)
		_animation_courante = anim_voulue
		_cadence = cadence
