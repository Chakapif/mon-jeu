extends Node
## =============================================================================
## retour_au_spawn.gd — À 0 point de vie, le joueur revient au point de départ
## =============================================================================
## Points de vie et mana repartent au maximum, aucun écran. Rien n'est perdu,
## sauf ce que la carte demande de perdre (systèmes "niveaux_perdus_a_la_mort"
## et "equipement_perdu_a_la_mort").
## Si la partie doit être perdue à la mort (sauvegarde.gd), c'est l'écran de fin
## (ecran_fin.gd) à la place.
##
## Avec le système « mort_animee » (data/systemes.json), le retour se voit : le
## chevalier tombe, reste au sol, l'écran s'assombrit, il réapparaît. Les
## durées sont dans data/reglages.json. Tant que la scène dure, le joueur reste
## à 0 PV. Sans le système, le retour a lieu dans l'image.
##
## Ce qui doit repartir de zéro à la mort passe par quand_sombre() : avec la
## scène, l'action attend que l'écran soit noir.
##
## Enfant du nœud Player, placé APRÈS "Regeneration" : il utilise le même
## personnage qu'elle. Le point de retour est le nœud "SpawnPoint" voisin de
## Player dans la scène ; s'il n'y en a pas, la position de départ du joueur.

## L'écran est noir et le joueur vient de réapparaître : une fois par mort.
signal au_noir

const EcranFin := preload("res://scripts/ecran_fin.gd")
const JournalObjets := preload("res://scripts/journal_objets.gd")
const GROUPE := &"retour_au_spawn"
const BIBLIOTHEQUE := "mort_joueur"
const CHUTE := "Death_A"
const REPOS := "kaykit/Idle_A"

enum Phase { VIVANT, AU_SOL, ASSOMBRIT, ECLAIRCIT }

@onready var _corps: CharacterBody3D = get_parent()
@onready var _personnage: Personnage = $"../Regeneration".personnage

var _depart: Vector3
var _lieu_de_la_mort: Vector3
var _phase := Phase.VIVANT
var _temps := 0.0      # depuis le début de la phase
var _pose := 0.0       # temps passé à terre
var _voile: ColorRect


func _ready() -> void:
	add_to_group(GROUPE)
	_depart = _corps.global_position
	_personnage.pv_change.connect(_sur_pv_change)


## Lance [param action] quand l'écran sera noir, si le joueur est en train de
## mourir ; sinon tout de suite. [param differe] : à la fin de l'image.
static func quand_sombre(noeud: Node, action: Callable, differe := false) -> void:
	var retour := noeud.get_tree().get_first_node_in_group(GROUPE)
	# Les PV plutôt que la phase : l'ordre des abonnés à pv_change ne compte pas.
	if retour != null and Catalogue.systeme_actif("mort_animee") \
			and not retour._personnage.est_vivant():
		if not retour.au_noir.is_connected(action):
			retour.au_noir.connect(action,
				CONNECT_ONE_SHOT | (CONNECT_DEFERRED if differe else 0))
	elif differe:
		action.call_deferred()
	else:
		action.call()


## Vrai de la chute jusqu'au retour de l'image : ni commande ni dégât.
func en_cours() -> bool:
	return _phase != Phase.VIVANT


## La partie se ferme en pleine scène : le retour se fait sur-le-champ.
func terminer_maintenant() -> void:
	if _phase == Phase.AU_SOL or _phase == Phase.ASSOMBRIT:
		_revenir()
	_finir()


func _sur_pv_change(pv: int, _pv_max: int) -> void:
	if pv > 0:
		return
	_lieu_de_la_mort = _corps.global_position
	if not Catalogue.systeme_actif("mort_animee"):
		# Différé : les autres abonnés (l'interface) reçoivent d'abord le 0,
		# puis les nouvelles valeurs, et non l'inverse.
		_reapparaitre.call_deferred()
	elif _phase == Phase.VIVANT and not has_node("EcranFin"):
		_tomber()
	# Au noir, ou sans la scène après le retour, à la fin de l'image. Au noir
	# l'action est immédiate : une fermeture du jeu écrit déjà le résultat.
	quand_sombre(self, _perdre_a_la_mort, not Catalogue.systeme_actif("mort_animee"))


# Ce que coûte la mort quand la partie n'est pas perdue tout entière.
func _perdre_a_la_mort() -> void:
	var niveaux := Catalogue.systeme_actif("niveaux_perdus_a_la_mort")
	var equipement := Catalogue.systeme_actif("equipement_perdu_a_la_mort")
	if has_node("EcranFin") or not (niveaux or equipement):
		return
	if equipement:
		_noter_la_perte("mort")
		get_node("/root/Joueur").perdre_l_equipement()
	if niveaux:
		_personnage.perdre_les_niveaux()
	get_node("/root/Joueur").perdre_le_style()
	_personnage.restaurer_tout()
	get_node("/root/Sauvegarde").demander_sauvegarde()


func _noter_la_perte(cause: String) -> void:
	JournalObjets.noter(get_node("/root/Joueur").equipements(), cause, JournalObjets.PERDU, _lieu_de_la_mort)


func _reapparaitre() -> void:
	if _personnage.est_vivant() or has_node("EcranFin"):
		return
	if get_node("/root/Sauvegarde").perdre_la_partie():
		_noter_la_perte("mort, partie perdue")
		add_child(EcranFin.new())
		get_tree().paused = true
		return
	var point := _corps.get_parent().get_node_or_null("SpawnPoint") as Node3D
	_corps.global_position = point.global_position if point != null else _depart
	_corps.velocity = Vector3.ZERO
	_corps.reset_physics_interpolation()  # saut, pas glissade
	_personnage.restaurer_tout()


# --- La scène de la mort ------------------------------------------------------

func _tomber() -> void:
	_phase = Phase.AU_SOL
	_temps = 0.0
	_pose = 0.0
	# L'élan est coupé : il tombe à la verticale.
	_corps.velocity = Vector3(0.0, minf(_corps.velocity.y, 0.0), 0.0)
	var camera := _corps.get_node_or_null("CameraPivot")
	if camera != null:
		camera._tout_lacher()
		camera.set_process(false)  # A et D ne tournent plus
	var lecteur := _corps.get_node_or_null("AnimationPlayer") as AnimationPlayer
	var chevalier := _corps.get_node_or_null("Knight")
	if lecteur != null and chevalier != null:
		if not lecteur.has_animation_library(BIBLIOTHEQUE):
			AnimationsKayKit.charger(lecteur, chevalier, BIBLIOTHEQUE, [CHUTE], [])
		if lecteur.has_animation(BIBLIOTHEQUE + "/" + CHUTE):
			lecteur.play(BIBLIOTHEQUE + "/" + CHUTE, 0.1)


func _physics_process(delta: float) -> void:
	if _phase == Phase.VIVANT:
		return
	_temps += delta
	var fondu := maxf(Catalogue.reglage("mort_fondu_s"), 0.01)
	match _phase:
		Phase.AU_SOL:
			if _corps.is_on_floor():
				_pose += delta
			# Mort en l'air : on attend qu'il touche le sol, sans attendre toujours.
			if (_temps >= Catalogue.reglage("mort_au_sol_s") \
					and _pose >= Catalogue.reglage("mort_repos_s")) \
					or _temps >= Catalogue.reglage("mort_chute_max_s"):
				_phase = Phase.ASSOMBRIT
				_temps = 0.0
				_creer_voile()
		Phase.ASSOMBRIT:
			_voile.color.a = minf(_temps / fondu, 1.0)
			if _temps >= fondu:
				_revenir()
		Phase.ECLAIRCIT:
			_voile.color.a = maxf(1.0 - _temps / fondu, 0.0)
			if _temps >= fondu:
				_finir()


# L'écran est noir.
func _revenir() -> void:
	_phase = Phase.ECLAIRCIT
	_temps = 0.0
	var lecteur := _corps.get_node_or_null("AnimationPlayer") as AnimationPlayer
	if lecteur != null:
		# Debout avant que l'image revienne.
		if lecteur.has_animation(REPOS):
			lecteur.play(REPOS, 0.0)
			lecteur.advance(0.0)
		_corps.reprendre_animation()
	_reapparaitre()
	if get_tree().paused:  # partie perdue : l'écran de fin prend la place
		_finir()
		return
	au_noir.emit()


func _finir() -> void:
	_phase = Phase.VIVANT
	var camera := _corps.get_node_or_null("CameraPivot")
	if camera != null:
		camera.set_process(true)
	if _voile != null:
		_voile.get_parent().queue_free()
		_voile = null


func _creer_voile() -> void:
	var calque := CanvasLayer.new()
	calque.layer = 50  # sur le jeu et l'interface
	_voile = ColorRect.new()
	_voile.color = Color(0.0, 0.0, 0.0, 0.0)
	_voile.set_anchors_preset(Control.PRESET_FULL_RECT)
	_voile.mouse_filter = Control.MOUSE_FILTER_IGNORE
	calque.add_child(_voile)
	add_child(calque)


# Aucune commande pendant la scène ; la pause et le son restent. Les
# relâchements passent : rien ne reste enfoncé.
func _input(evenement: InputEvent) -> void:
	if en_cours() and evenement.is_pressed() \
			and (evenement is InputEventKey or evenement is InputEventMouseButton) \
			and not evenement.is_action("pause") and not evenement.is_action("couper_son"):
		get_viewport().set_input_as_handled()
