extends Area3D
## =============================================================================
## trappe_clouee.gd — Des planches clouées sur l'écoutille, et des gens dessous
## =============================================================================
## Les morts y enferment les vivants qu'ils ont pris sur la côte. On frappe : les planches
## tressautent. Clic droit ou F, et le héros les arrache une à une, tout seul, tant qu'il
## reste à côté. Un coup reçu ou un pas de trop, et il s'arrête ; ce qui est fait reste fait.
## Une chandelle dessous : sa lueur passe entre les planches, et c'est là que l'œil va.

signal planche_arrachee(reste: int)
signal ouverte

const Calques := preload("res://scripts/calques.gd")
const Signes := preload("res://scripts/signes/signes.gd")
const ToucheFouiller := preload("res://scripts/touche_fouiller.gd")
const BOITE := Vector3(2.6, 0.7, 1.3)

var arrache := false        # il est à l'œuvre
var planches: Array[Node3D] = []

var _fiche: Dictionary
var _invite: Label3D
var _fait_s := 0.0
var _pv := 0
var _frappe_dans := 0.0
var _f_a_servi := false
var _lueur: OmniLight3D
var _vacille := 0.0


func _init(fiche: Dictionary, les_planches: Array[Node3D]) -> void:
	name = "TrappeClouee"
	_fiche = fiche
	planches = les_planches
	collision_layer = Calques.CLIC_PNJ
	collision_mask = 0
	monitoring = false


func _ready() -> void:
	add_to_group(ToucheFouiller.GROUPE)
	var forme := CollisionShape3D.new()
	var boite := BoxShape3D.new()
	boite.size = BOITE
	forme.shape = boite
	forme.position.y = BOITE.y / 2.0
	add_child(forme)
	_invite = Label3D.new()
	_invite.text = ToucheFouiller.invite("arracher les planches")
	_invite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_invite.font_size = 40
	_invite.outline_size = 12
	_invite.position.y = 1.2
	_invite.visible = false
	add_child(_invite)
	Signes.ecrire(_invite)
	for planche in planches:
		planche.set_meta("place", planche.position)
	_allumer_dessous()


func _allumer_dessous() -> void:
	var fiche: Dictionary = _fiche.get("lueur", {})
	if fiche.is_empty():
		return
	_lueur = OmniLight3D.new()
	_lueur.name = "Lueur"
	_lueur.light_color = Color(fiche["couleur"][0], fiche["couleur"][1], fiche["couleur"][2])
	_lueur.light_energy = fiche["force"]
	_lueur.omni_range = fiche["portee_m"]
	_lueur.shadow_enabled = false
	_lueur.distance_fade_enabled = true
	_lueur.distance_fade_begin = 40.0
	_lueur.distance_fade_length = 15.0
	_lueur.position.y = fiche["hauteur_m"]
	add_child(_lueur)


func _physics_process(delta: float) -> void:
	if planches.is_empty():
		return
	if _lueur != null:
		_vacille += delta
		_lueur.light_energy = float(_fiche["lueur"]["force"]) * (0.8 + 0.12 * sin(_vacille * 7.0) + 0.08 * sin(_vacille * 17.0))
	_faire_frapper(delta)
	_invite.visible = a_portee() and not arrache
	if not arrache:
		return
	var pv: int = get_node("/root/Joueur").personnage.obtenir_pv()
	if pv < _pv or not a_portee():
		_lacher("il est frappé" if pv < _pv else "il s'éloigne")
		return
	_pv = pv
	_fait_s += delta
	if _fait_s >= float(_fiche["planche_s"]):
		_fait_s = 0.0
		_arracher(planches.pop_back())


# Trois coups, un silence. Rien d'écrit : on le voit au bois qui saute.
func _faire_frapper(delta: float) -> void:
	_frappe_dans -= delta
	if _frappe_dans > 0.0:
		return
	_frappe_dans = float(_fiche["frappe_toutes_les_s"]) * randf_range(0.8, 1.3)
	if _fiche["son"] != "":
		var coups := create_tween()
		for i in 3:
			coups.tween_callback(func() -> void: get_node("/root/Sons").jouer(_fiche["son"], global_position))
			coups.tween_interval(0.18)
	for planche in planches:
		var pose: float = (planche.get_meta("place") as Vector3).y
		var saute := planche.create_tween()
		planche.set_meta("saute", saute)
		for i in 3:
			saute.tween_property(planche, "position:y", pose + randf_range(0.02, 0.05), 0.05)
			saute.tween_property(planche, "position:y", pose, 0.13)


func _arracher(planche: Node3D) -> void:
	_geste()
	if planche.has_meta("saute"):
		(planche.get_meta("saute") as Tween).kill()
	var vole := planche.create_tween()
	vole.tween_property(planche, "position", planche.position + Vector3(randf_range(-0.8, 0.8), 0.55, -1.5), 0.35).set_ease(Tween.EASE_OUT)
	vole.parallel().tween_property(planche, "rotation", Vector3(0.0, randf_range(0.4, 1.2), 0.0), 0.35)
	vole.tween_property(planche, "position:y", planche.position.y + 0.06, 0.22).set_ease(Tween.EASE_IN)
	get_node("/root/Debug").noter("navire", "planche arrachée, reste %d" % planches.size())
	planche_arrachee.emit(planches.size())
	if planches.is_empty():
		arrache = false
		_invite.visible = false
		remove_from_group(ToucheFouiller.GROUPE)
		if _lueur != null:
			var meurt := create_tween()
			meurt.tween_property(_lueur, "light_energy", 0.0, 1.5)
			meurt.tween_callback(_lueur.hide)
		ouverte.emit()


func _geste() -> void:
	var heros := get_tree().get_first_node_in_group("joueur")
	var arbre := heros.get_node_or_null("ArbreAnimation") if heros != null else null
	if arbre != null:
		arbre.montrer("ouvrir")


func _lacher(pourquoi: String) -> void:
	arrache = false
	get_node("/root/Debug").noter("navire", "les planches : %s, reste %d" % [pourquoi, planches.size()])


# --- Clic droit et touche F (touche_fouiller.gd) --------------------------------------

func a_portee() -> bool:
	var heros := get_tree().get_first_node_in_group("joueur") as Node3D
	return heros != null and heros.get_node("CombatJoueur").est_vivant() \
		and heros.global_position.distance_to(global_position) <= float(_fiche["portee_m"])


func clic_droit() -> bool:
	if arrache or planches.is_empty() or not a_portee():
		return false
	arrache = true
	_pv = get_node("/root/Joueur").personnage.obtenir_pv()
	_geste()
	return true


## Un clic de plus pendant le geste ne l'arrête pas (refus.gd). Choix provisoire : le texte.
func raison_du_refus() -> String:
	return "Continue, ne t'éloigne pas." if arrache else ""


func _shortcut_input(evenement: InputEvent) -> void:
	if evenement.is_action_pressed("fouiller"):
		_f_a_servi = clic_droit()


func _unhandled_key_input(evenement: InputEvent) -> void:
	if _f_a_servi and evenement.is_action_pressed("fouiller"):
		_f_a_servi = false
		ToucheFouiller.absorber(self)
