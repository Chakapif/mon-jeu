extends Node
## =============================================================================
## gestes_lointains.gd — Les gestes des personnages loin ou hors de l'image
## =============================================================================
## Bouger les os d'un personnage coûte autant à cent mètres qu'à deux. Loin de la caméra,
## ses gestes avancent donc moins souvent, du temps passé d'un coup : ni retard, ni ralenti.
## Hors de l'image, lui et son ombre, ils attendent. Quand il y revient, il est déjà dans la
## bonne pose. Un grand personnage compte comme s'il était plus près.
##
## Seulement les gestes qui tournent en boucle (attendre, marcher, courir). Un coup, une
## blessure ou une mort se joue toujours à pleine cadence : le joueur le lit pour parer, et
## ennemi.gd en attend la fin. Le héros, sa cible et les boss aussi.
##
## Système « gestes_lointains » (data/systemes.json), posé par main.gd. Godot sait arrêter
## un lecteur hors de l'image (VisibleOnScreenEnabler3D), pas le ralentir ni rattraper le temps.

const SYSTEME := "gestes_lointains"
## Ceux qui ne sont pas des PNJ et veulent la même règle (les soldats du grand siège) : ce groupe, et « lecteur ».
const GROUPE := &"gestes_lointains"
## Mètres de la caméra -> secondes entre deux poses. Plus près : à chaque image. Pour un
## personnage de TAILLE mètres ; deux fois plus grand, deux fois plus loin.
const CADENCES := [[60.0, 1.0 / 10.0], [30.0, 1.0 / 15.0], [15.0, 1.0 / 30.0]]
## Hors de l'image mais plus près que cela, il bouge encore un peu : on peut se retourner.
const PRES := 15.0
const PRES_HORS_DE_L_IMAGE := 1.0 / 15.0
const TAILLE := 2.0
const AUTOUR := 2.0       # mètres autour de lui qui comptent comme lui : ses bras, son arme
const OMBRE_MAX := 6.0    # mètres d'ombre par mètre de haut, le soleil au ras du sol
const JAMAIS := INF
const RECENSER := 0.5     # secondes entre deux recherches de nouveaux venus
const SOLEILS_S := 5.0    # secondes entre deux recherches des soleils de la carte
const TOLERANCE := 0.004  # secondes : une image un peu courte ne fait pas sauter un tour

class Suivi:
	var qui: Node3D
	var lecteur: AnimationPlayer
	var hauteur := TAILLE
	var rayon := AUTOUR
	var retard := 0.0   # secondes de geste pas encore jouées
	var horloge := 0.0  # secondes depuis la dernière pose ; décalée pour chacun au départ
	var geste := ""     # à la dernière pose : le geste, et où il en était
	var moment := 0.0

var _suivis: Array[Suivi] = []
var _connus := {}      # lecteur -> vrai
var _recenser := 0.0
var _soleils: Array = []
var _chercher_les_soleils := 0.0
var _ombre := Vector3.ZERO  # du haut d'un personnage d'un mètre à la pointe de son ombre


func _ready() -> void:
	name = "GestesLointains"
	process_priority = 1000  # après tous les autres : leur geste et la caméra de cette image sont connus


func _exit_tree() -> void:
	for s: Suivi in _suivis:
		if is_instance_valid(s.lecteur):
			s.lecteur.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_IDLE


func _process(delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	var bords: Array[Plane] = camera.get_frustum() if camera != null else []
	var cible := _cible()
	for s: Suivi in _suivis:
		if not is_instance_valid(s.lecteur) or not s.lecteur.active or not s.lecteur.is_playing() \
				or not s.lecteur.can_process():
			s.retard = 0.0
			continue
		# Un nouveau geste, ou le même repris du début : le temps de l'ancien n'est pas pour lui.
		# Lancé à cette image, il montre d'abord sa première pose, comme un lecteur ordinaire.
		if s.lecteur.current_animation != s.geste or s.lecteur.current_animation_position != s.moment:
			s.geste = s.lecteur.current_animation
			s.moment = s.lecteur.current_animation_position
			s.retard = -delta if s.moment == 0.0 else 0.0
		s.retard += delta
		s.horloge += delta
		if s.horloge + TOLERANCE >= _attente(s, camera, bords, cible):
			s.lecteur.advance(s.retard)
			s.retard = 0.0
			s.horloge = 0.0
			if s.lecteur.is_playing():
				s.geste = s.lecteur.current_animation
				s.moment = s.lecteur.current_animation_position
	# À la fin : ceux qu'on découvre ont déjà bougé d'eux-mêmes à cette image.
	_recenser -= delta
	if _recenser <= 0.0:
		_recenser = RECENSER
		_recenser_les_personnages()


# Un nouveau venu bouge de lui-même jusqu'au prochain passage.
func _recenser_les_personnages() -> void:
	_suivis = _suivis.filter(func(s: Suivi) -> bool: return is_instance_valid(s.lecteur))
	_connus.clear()
	for s: Suivi in _suivis:
		_connus[s.lecteur] = true
	_ombre = _ombre_du_soleil()
	for qui: Node in get_tree().get_nodes_in_group("pnj") + get_tree().get_nodes_in_group(GROUPE):
		var lecteur: AnimationPlayer = qui.get("lecteur")
		if lecteur == null or _connus.has(lecteur) or qui.get("inebranlable") == true or qui.is_in_group("boss") \
				or lecteur.callback_mode_process != AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_IDLE:
			continue
		var s := Suivi.new()
		s.qui = qui
		s.lecteur = lecteur
		s.horloge = randf() * 0.1
		_mesurer(s)
		lecteur.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		_suivis.append(s)


# Debout au repos, armes comprises.
static func _mesurer(s: Suivi) -> void:
	var ici := s.qui.global_position
	for maille: MeshInstance3D in s.qui.find_children("*", "MeshInstance3D", true, false):
		if maille.is_visible_in_tree():
			var boite: AABB = maille.global_transform * maille.get_aabb()
			s.hauteur = maxf(s.hauteur, boite.end.y - ici.y)
			s.rayon = maxf(s.rayon, maxf(boite.size.x, boite.size.z))


func _ombre_du_soleil() -> Vector3:
	_chercher_les_soleils -= RECENSER
	if _chercher_les_soleils <= 0.0:  # tout l'arbre à parcourir : rarement
		_chercher_les_soleils = SOLEILS_S
		_soleils = get_parent().find_children("*", "DirectionalLight3D", true, false)
	for soleil: Variant in _soleils:
		if is_instance_valid(soleil) and soleil.shadow_enabled and soleil.is_visible_in_tree():
			var rayon: Vector3 = -soleil.global_basis.z
			return (rayon / maxf(-rayon.y, 0.01)).limit_length(OMBRE_MAX)
	return Vector3.ZERO


func _cible() -> Node:
	for joueur: Node in get_tree().get_nodes_in_group("joueur"):
		var ciblage := joueur.get_node_or_null("Ciblage")
		if ciblage != null:
			return ciblage.cible_actuelle()
	return null


## Secondes entre deux poses de ce personnage. 0 : à chaque image.
func _attente(s: Suivi, camera: Camera3D, bords: Array[Plane], cible: Node) -> float:
	if camera == null or s.qui == cible \
			or s.lecteur.get_animation(s.lecteur.current_animation).loop_mode == Animation.LOOP_NONE:
		return 0.0
	var pieds := s.qui.global_position
	var tete := pieds + Vector3.UP * s.hauteur
	var pointe := tete + _ombre * s.hauteur
	var loin := camera.global_position.distance_to(pieds.lerp(tete, 0.5)) * TAILLE / s.hauteur
	for bord in bords:
		if bord.distance_to(pieds) > s.rayon and bord.distance_to(tete) > s.rayon and bord.distance_to(pointe) > s.rayon:
			return PRES_HORS_DE_L_IMAGE if loin < PRES else JAMAIS
	for c: Array in CADENCES:
		if loin >= c[0]:
			return c[1]
	return 0.0
