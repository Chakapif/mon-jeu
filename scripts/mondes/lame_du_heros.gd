extends Node3D
## =============================================================================
## lame_du_heros.gd — Le sabre que le héros arrache, et son coup trois fois plus fort
## =============================================================================
## Clic droit sur un sabre planté tout proche, ou F : il l'arrache, même en courant. Son coup
## suivant qui touche, corps à corps ou sort, est multiplié par « fois » (monde.json, « lame »),
## puis la lame casse. Une brûlure, une chute ou un objet lancé ne comptent pas.
##
## facteur() est demandé par ce qui encaisse (mort_des_sabres.gd). Le clic droit et F passent
## par touche_fouiller.gd, comme une porte ou un coffre.

signal arrachee
signal cassee

const ToucheFouiller := preload("res://scripts/touche_fouiller.gd")
const Calques := preload("res://scripts/calques.gd")
const GESTE := "PickUp"
const DUREE_GESTE := 0.45
const RONDE := 0.1       # secondes entre deux regards autour du héros
const AUTO := "auto_attaque"

var tenue := false

var _monde: Node3D
var _heros: CharacterBody3D
var _combat: Node
var _lames: Node3D
var _regles: Dictionary
var _visee := -1         # le sabre à portée
var _prise := -1         # celui qu'il est en train d'arracher
var _avant_ronde := 0.0
var _image := -1         # le pas de physique où la lame a servi
var _bilan := ""
var _attache: BoneAttachment3D
var _cachee: Node3D
var _invites := 0
var _zone: Area3D
var _texte: Label3D


func configurer(monde: Node3D, heros: CharacterBody3D, lames: Node3D, regles: Dictionary) -> void:
	_monde = monde
	_heros = heros
	_combat = heros.get_node("CombatJoueur")
	_lames = lames
	_regles = regles


func _ready() -> void:
	add_to_group(ToucheFouiller.GROUPE)
	_charger_le_geste()
	_zone = Area3D.new()
	_zone.collision_layer = 0
	_zone.collision_mask = 0
	_zone.monitoring = false
	var forme := CollisionShape3D.new()
	forme.shape = CapsuleShape3D.new()
	forme.shape.radius = 0.22
	forme.shape.height = 1.5
	forme.position.y = 0.75
	_zone.add_child(forme)
	add_child(_zone)
	_texte = Label3D.new()
	_texte.name = "Invite"
	_texte.text = ToucheFouiller.invite("arracher le sabre")
	_texte.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_texte.font_size = 40
	_texte.outline_size = 10
	_texte.pixel_size = 0.005
	_texte.position.y = 1.75
	_texte.visible = false
	_zone.add_child(_texte)


# Le ramassage n'est pas dans les gestes de combat : on l'y ajoute.
func _charger_le_geste() -> void:
	var lecteur: AnimationPlayer = _heros.get_node("AnimationPlayer")
	if not lecteur.has_animation_library("combat") or lecteur.has_animation("combat/" + GESTE):
		return
	AnimationsKayKit.charger(lecteur, _heros.get_node("Knight"), "lame", [GESTE], [])
	if lecteur.has_animation("lame/" + GESTE):
		lecteur.get_animation_library("combat").add_animation(GESTE, lecteur.get_animation("lame/" + GESTE))
	if lecteur.has_animation_library("lame"):
		lecteur.remove_animation_library("lame")


# --- Arracher ---------------------------------------------------------------------

func a_portee() -> bool:
	return not tenue and _prise < 0 and _lames.plantee(_visee) and _combat.mains_libres()


func clic_droit() -> bool:
	return arracher()


func _shortcut_input(evenement: InputEvent) -> void:
	if evenement.is_action_pressed("fouiller"):
		arracher()


func _unhandled_key_input(evenement: InputEvent) -> void:
	if evenement.is_action_pressed("fouiller") and (tenue or _prise >= 0):
		ToucheFouiller.absorber(self)


## Vrai si le héros se met à arracher le sabre à sa portée.
func arracher() -> bool:
	_regarder_autour()
	if not a_portee():
		return false
	_prise = _visee
	if not _combat.en_action():
		_combat._jouer(GESTE, DUREE_GESTE)
	var geste := create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	geste.tween_interval(float(_regles["prise_s"]))
	geste.tween_callback(_prendre)
	return true


func _prendre() -> void:
	var rang := _prise
	_prise = -1
	if tenue or not _combat.est_vivant() or not _lames.arracher(rang):
		return
	tenue = true
	_image = -1
	_invites += 1
	_mettre_en_main(rang)
	_lames.son("coup_dague", _heros.global_position)
	_monde.noter("le héros arrache un sabre en %s, il en reste %d" % [_monde.debug().lieu(_lames.place(rang)), _lames.combien()])
	arrachee.emit()


# Comme la dague (pouvoirs.gd) : dans la main droite, à la place de son arme.
func _mettre_en_main(rang: int) -> void:
	var squelettes := _heros.get_node("Knight").find_children("*", "Skeleton3D", true, false)
	if squelettes.is_empty():
		return
	_attache = BoneAttachment3D.new()
	_attache.name = "SabreEnMain"
	_attache.bone_name = "handslot.r"
	squelettes[0].add_child(_attache)
	_attache.add_child(_lames.en_main(rang))
	var arme := squelettes[0].get_node_or_null("Equipement_arme") as Node3D
	if arme != null and arme.visible:
		_cachee = arme
		arme.hide()


# --- Frapper ----------------------------------------------------------------------

## Par combien multiplier le coup que [param cible] reçoit à cet instant. Tous ceux que le
## même coup touche le sentent passer.
func facteur(cible: Node3D) -> float:
	if not tenue or not _est_un_coup(_monde.debug().coup_en_cours()) or not cible.est_vivant():
		return 1.0
	var maintenant := Engine.get_physics_frames()
	if _image >= 0 and _image != maintenant:
		return 1.0
	_image = maintenant
	_bilan += (", " if _bilan != "" else "") + str(_monde.debug().id_de(cible))
	return float(_regles["fois"])


func _est_un_coup(sort: String) -> bool:
	return sort == AUTO or not Catalogue.obtenir_capacite(sort).is_empty()


func _casser() -> void:
	_monde.noter("coup au sabre arraché, %.1f fois plus fort, sur %s : la lame casse" % [float(_regles["fois"]), _bilan])
	_lames.eclater(_attache.global_position if is_instance_valid(_attache) else _heros.global_position + Vector3.UP)
	_lames.son("interrompu", _heros.global_position)
	lacher()
	cassee.emit()


## Il n'a plus de sabre en main ; son arme revient. Sans effet s'il n'en avait pas.
func lacher() -> void:
	tenue = false
	_prise = -1
	_image = -1
	_bilan = ""
	if is_instance_valid(_attache):
		_attache.queue_free()
	if is_instance_valid(_cachee):
		_cachee.show()
	_attache = null
	_cachee = null


# --- Chaque pas -------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if not is_instance_valid(_heros):
		return
	if tenue and _image >= 0 and Engine.get_physics_frames() > _image:
		_casser()
	elif tenue and not _combat.est_vivant():
		_monde.noter("le héros tombe, son sabre arraché est perdu")
		lacher()
	_avant_ronde -= delta
	if _avant_ronde <= 0.0:
		_avant_ronde = RONDE
		_regarder_autour()


func _regarder_autour() -> void:
	_visee = -1 if tenue else _lames.la_plus_proche(_heros.global_position, float(_regles["portee_m"]))
	var montre := a_portee()
	_zone.collision_layer = Calques.CLIC_PNJ if montre else 0
	_texte.visible = montre and _invites < int(_regles["invites"])
	if montre:
		_zone.global_position = _lames.place(_visee)


func _exit_tree() -> void:
	lacher()
