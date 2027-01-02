extends Area3D
## =============================================================================
## place_d_un_mort.gd — À la place d'un mort : qui il était, et où est passé son métier
## =============================================================================
## Un étal sans marchand, le lutrin sans Mélusine : un joueur qui revient doit y lire ce qui s'est
## passé. Clic droit dessus : la fenêtre des conversations le dit et, si le métier se fait encore là (« ouvre »), un
## bouton y mène. Posée par histoire.gd quand il cache le mort, ôtée s'il revient.
## Fiche : « place » dans data/essai/histoire/personnages.json : « noeud » et « forme » (ce qu'on
## clique, sous la carte), « nom », « texte », « ouvre ».
## L'étal d'un mort ne demande plus de bois : brûlé, il est rebâti sans le héros une fois le feu éteint.

const Calques := preload("res://scripts/calques.gd")
const ToucheFouiller := preload("res://scripts/touche_fouiller.gd")
const MARGE := 0.14     # m : juste devant la zone à réparer d'un étal (etals_pilles.gd)
const PORTEE := 2.5     # m, du héros au bord de ce qu'on clique
const HAUTEUR_TEXTE := 1.9

var mort: Node3D        # le personnage caché : ses données, et son métier s'il s'ouvre encore ici
var fiche: Dictionary

var _taille := Vector3.ONE
var _invite := Label3D.new()
var _f_a_servi := false


## null si la fiche n'a pas de « place », ou si cette carte n'a pas ce qu'elle nomme.
static func poser(carte: Node, le_mort: Node3D, sa_fiche: Dictionary) -> Area3D:
	if sa_fiche.is_empty() or carte == null:
		return null
	var forme := carte.get_node_or_null(str(sa_fiche["noeud"]).path_join(str(sa_fiche["forme"]))) as CollisionShape3D
	if forme == null:
		return null
	var place: Area3D = (load("res://scripts/histoire/place_d_un_mort.gd") as GDScript).new()
	place.mort = le_mort
	place.fiche = sa_fiche
	place._taille = forme.shape.get_debug_mesh().get_aabb().size + Vector3.ONE * MARGE
	carte.add_child(place)
	place.global_transform = forme.global_transform
	return place


func _ready() -> void:
	name = "PlaceDUnMort"
	add_to_group(ToucheFouiller.GROUPE)
	collision_layer = Calques.CLIC_PNJ
	collision_mask = 0
	monitoring = false
	var forme := CollisionShape3D.new()
	forme.shape = BoxShape3D.new()
	forme.shape.size = _taille
	add_child(forme)
	_invite.text = ToucheFouiller.invite("voir %s" % fiche["nom"])
	_invite.pixel_size = 0.001
	_invite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_invite.no_depth_test = true
	_invite.fixed_size = true
	_invite.font_size = 32
	_invite.outline_size = 8
	_invite.position.y = HAUTEUR_TEXTE - _taille.y / 2.0
	add_child(_invite)


func _process(_delta: float) -> void:
	_invite.visible = a_portee() and not _dialogue().est_ouvert()
	for etals: Node in get_tree().get_nodes_in_group(&"etals_pilles"):
		etals.remettre_debout(str(mort.id_pnj))


func a_portee() -> bool:
	var heros := get_tree().get_first_node_in_group("joueur") as Node3D
	if heros == null or _dialogue() == null or not get_node("/root/Joueur").personnage.est_vivant():
		return false
	var ici := to_local(heros.global_position)
	# La conversation se ferme trop loin du milieu (dialogue.gd) : là, elle ne s'ouvre pas.
	return ici.distance_to(ici.clamp(-_taille / 2.0, _taille / 2.0)) <= PORTEE and _dialogue()._a_portee(self)


func clic_droit() -> bool:
	if not a_portee():
		return false
	get_node("/root/Debug").noter("histoire", "place d'un mort : %s" % fiche["nom"])
	var metiers: Array = [[fiche["ouvre"][0], fiche["ouvre"][1], mort]] if fiche.has("ouvre") else []
	_dialogue().ouvrir_une_place(self, _majuscule(str(fiche["nom"])), str(fiche["texte"]), metiers)
	return true


static func _majuscule(mots: String) -> String:
	return mots.left(1).to_upper() + mots.substr(1)


func _dialogue() -> Node:
	return get_parent().get_node_or_null("Dialogue")


func _shortcut_input(evenement: InputEvent) -> void:
	if evenement.is_action_pressed("fouiller"):
		_f_a_servi = clic_droit()


func _unhandled_key_input(evenement: InputEvent) -> void:
	if _f_a_servi and evenement.is_action_pressed("fouiller"):
		_f_a_servi = false
		ToucheFouiller.absorber(self)
