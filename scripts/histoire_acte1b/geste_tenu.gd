extends Area3D
## =============================================================================
## geste_tenu.gd — Un geste qui prend du temps : arracher des pierres, allumer, lire
## =============================================================================
## Quêtes 4 à 6 de l'histoire (scripts/histoire_acte1b/). Clic droit ou F, à côté : le
## héros s'y met, tout seul, tant qu'il reste là. Un coup reçu ou un pas de trop, et il
## s'arrête ; ce qui est fait reste fait. Même conduite que la trappe du navire.
## Au journal, « [histoire] geste : <quoi> … » : commencé, interrompu, fait.

signal fait
## Une part du geste est faite (de 0 à 1) : une pierre qui tombe, une page tournée.
signal avance(part: float)

const Calques := preload("res://scripts/calques.gd")
const ToucheFouiller := preload("res://scripts/touche_fouiller.gd")

var quoi := ""          ## au journal : « la porte murée », « le feu »
var duree_s := 2.0
var portee_m := 2.5
var en_cours := false
var fini := false
## Faux : pas encore (l'histoire n'en est pas là) ; rien ne s'affiche, rien ne se fait.
var permis := true
var _fait_s := 0.0
var _pv := 0
var _invite: Label3D
var _f_a_servi := false


func _init(le_quoi: String, action: String, la_duree_s: float, la_portee_m: float, boite: Vector3) -> void:
	name = "Geste"
	quoi = le_quoi
	duree_s = maxf(la_duree_s, 0.1)
	portee_m = la_portee_m
	collision_layer = Calques.CLIC_PNJ
	collision_mask = 0
	monitoring = false
	var forme := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = boite
	forme.shape = b
	forme.position.y = boite.y / 2.0
	add_child(forme)
	_invite = Label3D.new()
	_invite.text = ToucheFouiller.invite(action)
	_invite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_invite.font_size = 40
	_invite.outline_size = 12
	_invite.position.y = boite.y + 0.4
	_invite.visible = false
	add_child(_invite)


func _ready() -> void:
	add_to_group(ToucheFouiller.GROUPE)


func _physics_process(delta: float) -> void:
	if fini:
		return
	_invite.visible = permis and a_portee() and not en_cours
	if not en_cours:
		return
	var pv: int = get_node("/root/Joueur").personnage.obtenir_pv()
	if pv < _pv or not a_portee():
		_lacher("frappé" if pv < _pv else "trop loin")
		return
	_pv = pv
	var avant := _fait_s / duree_s
	_fait_s += delta
	var part := minf(_fait_s / duree_s, 1.0)
	if floorf(part * 10.0) > floorf(avant * 10.0):
		avance.emit(part)
	if part >= 1.0:
		finir()


## Le geste est fait (par le héros, ou par un essai).
func finir() -> void:
	if fini:
		return
	fini = true
	en_cours = false
	_invite.visible = false
	remove_from_group(ToucheFouiller.GROUPE)
	_noter("fait")
	fait.emit()


func a_portee() -> bool:
	var heros := get_tree().get_first_node_in_group("joueur") as Node3D
	return heros != null and heros.get_node("CombatJoueur").est_vivant() \
		and heros.global_position.distance_to(global_position) <= portee_m


func _lacher(pourquoi: String) -> void:
	en_cours = false
	_noter("interrompu, %s, à %d %%" % [pourquoi, roundi(100.0 * _fait_s / duree_s)])


func _noter(suite: String) -> void:
	var debug := get_node("/root/Debug")
	debug.noter("histoire", "geste : %s, %s, en %s" % [quoi, suite, debug.lieu(global_position)])


# --- Clic droit et touche F (touche_fouiller.gd) --------------------------------------

func clic_droit() -> bool:
	if en_cours or fini or not permis or not a_portee():
		return false
	en_cours = true
	_pv = get_node("/root/Joueur").personnage.obtenir_pv()
	var heros := get_tree().get_first_node_in_group("joueur")
	var arbre := heros.get_node_or_null("ArbreAnimation") if heros != null else null
	if arbre != null and arbre.has_method("montrer"):
		arbre.montrer("ouvrir")
	_noter("commencé")
	return true


## Un clic de plus pendant le geste ne l'arrête pas (refus.gd). Choix provisoire : le texte.
func raison_du_refus() -> String:
	return "Continue, ne t'éloigne pas." if en_cours else ""


func _shortcut_input(evenement: InputEvent) -> void:
	if evenement.is_action_pressed("fouiller"):
		_f_a_servi = clic_droit()


func _unhandled_key_input(evenement: InputEvent) -> void:
	if _f_a_servi and evenement.is_action_pressed("fouiller"):
		_f_a_servi = false
		ToucheFouiller.absorber(self)
