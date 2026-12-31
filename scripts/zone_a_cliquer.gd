extends Area3D
## =============================================================================
## zone_a_cliquer.gd — Un clic droit sur un objet, avec son texte quand on est près
## =============================================================================
##     ZoneACliquer.poser(cloche, Vector3(2.3, 2.9, 0.9), 4.0,
##         func() -> String: return "sonner la cloche",   # "" : rien à faire maintenant
##         func() -> bool: ...)                           # faux : le clic n'a rien fait
## La boîte de [param taille] mètres est posée sur le sol de [param objet].
## « refus » (() -> String), s'il est donné : pourquoi rien ne se fait maintenant, lu à portée
## à la place du texte, et dit par pourquoi_pas() à qui essaie quand même.

const Calques := preload("res://scripts/calques.gd")
const ToucheFouiller := preload("res://scripts/touche_fouiller.gd")
const HAUTEUR_TEXTE := 1.9

var portee := 3.0          # m, du héros au milieu de l'objet
var texte: Callable        # () -> String
var action: Callable       # () -> bool
var refus := Callable()    # () -> String : pourquoi le texte est vide ("" : rien à dire)

var _invite := Label3D.new()


static func poser(objet: Node3D, taille: Vector3, a_moins_de: float, le_texte: Callable, l_action: Callable) -> Area3D:
	var zone: Area3D = (load("res://scripts/zone_a_cliquer.gd") as GDScript).new()
	zone.portee = a_moins_de
	zone.texte = le_texte
	zone.action = l_action
	var boite := BoxShape3D.new()
	boite.size = taille
	var forme := CollisionShape3D.new()
	forme.shape = boite
	forme.position.y = taille.y / 2.0
	zone.add_child(forme)
	objet.add_child(zone)
	return zone


func _init() -> void:
	name = "ZoneACliquer"
	collision_layer = Calques.CLIC_PNJ
	collision_mask = 0
	monitoring = false
	_invite.position.y = HAUTEUR_TEXTE
	_invite.pixel_size = 0.001
	_invite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_invite.no_depth_test = true
	_invite.fixed_size = true
	_invite.outline_size = 8
	_invite.visible = false
	add_child(_invite)


func _ready() -> void:
	add_to_group(ToucheFouiller.GROUPE)


func _process(_delta: float) -> void:
	var pret := a_portee()
	var raison := "" if pret else _refus_a_portee()
	_invite.visible = pret or raison != ""
	if _invite.visible:
		_invite.text = invite() if raison == "" else raison


func invite() -> String:
	return ToucheFouiller.invite(texte.call())


func a_portee() -> bool:
	return texte.call() != "" and assez_pres()


## Assez près, qu'il y ait quelque chose à faire maintenant ou non : le clic est pour elle.
func assez_pres() -> bool:
	var joueur := get_tree().get_first_node_in_group("joueur") as Node3D
	return joueur != null and get_node("/root/Joueur").personnage.est_vivant() \
		and joueur.global_position.distance_to(global_position) <= portee


## Pourquoi a_portee() est faux, en clair et vrai : trop loin seulement s'il l'est (« trop loin,
## à 4.1 m (2.8 au plus) »), sinon la raison de l'objet, ou « rien à faire ici pour l'instant ».
## "" s'il est à portée.
func pourquoi_pas() -> String:
	if a_portee():
		return ""
	var joueur := get_tree().get_first_node_in_group("joueur") as Node3D
	if joueur == null:
		return "aucun héros"
	if not get_node("/root/Joueur").personnage.est_vivant():
		return "le héros est à terre"
	var loin := joueur.global_position.distance_to(global_position)
	if loin > portee:
		return "trop loin, à %.1f m (%.1f au plus)" % [loin, portee]
	var raison := str(refus.call()) if refus.is_valid() else ""
	return raison if raison != "" else "rien à faire ici pour l'instant"


# À portée de main, mais rien ne se fait : la raison donnée par l'objet, ou "".
func _refus_a_portee() -> String:
	var joueur := get_tree().get_first_node_in_group("joueur") as Node3D
	if not refus.is_valid() or joueur == null or joueur.global_position.distance_to(global_position) > portee:
		return ""
	return str(refus.call())


func clic_droit() -> bool:
	return action.call()


## Pourquoi son clic ne fait rien maintenant (refus.gd) : la raison de l'objet, "" sans elle.
func raison_du_refus() -> String:
	return str(refus.call()) if refus.is_valid() else ""
