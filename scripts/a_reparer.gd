extends Area3D
## =============================================================================
## a_reparer.gd — Un clic droit répare ce qui est cassé, contre des matériaux
## =============================================================================
##     var place := AReparer.poser(parent, centre, taille, {"nom": "le mur",
##         "objet": "pierre", "son": "coup_de_pioche",
##         "combien": func() -> int: ..., "reparer": func() -> void: ...})
## Couvre une boîte de [param taille] mètres. Tant que "combien" renvoie 0, il n'y a
## rien à réparer : ni texte, ni clic. Le texte dit ce qu'il faut et ce qu'on a, en gris
## quand il en manque. Réparer se fait même en plein combat, mais prend « reparer_s »
## secondes sur place (data/reglages.json) : un coup reçu ou un pas de côté l'interrompt,
## et rien n'est dépensé. Même règle pour les portes, les murs et les étals.

const Calques := preload("res://scripts/calques.gd")
const ToucheFouiller := preload("res://scripts/touche_fouiller.gd")
const Refus := preload("res://scripts/refus.gd")
const SCENE := "res://scenes/a_reparer.tscn"
const PORTEE := 3.0  # m, du héros au bord de la boîte
const HAUTEUR_TEXTE := 1.9
const COULEUR_REFUS := Color(1.0, 0.5, 0.4)
const COULEUR_MANQUE := Color(0.62, 0.62, 0.62)

## Pour un essai : la durée d'une réparation, à la place de « reparer_s » (négative : celle-là).
static var duree_forcee := -1.0

var quoi: Dictionary
var taille: Vector3

@onready var _forme: CollisionShape3D = $Forme
@onready var _invite: Label3D = $Invite

var _reste := -1.0       # secondes avant la fin de la réparation en cours ; négatif : aucune
var _duree := 0.0
var _depuis := Vector3.ZERO
var _pv := 0


static func poser(parent: Node3D, centre: Vector3, boite: Vector3, fiche: Dictionary) -> Area3D:
	var place: Area3D = (load(SCENE) as PackedScene).instantiate()
	place.quoi = fiche
	place.taille = boite
	parent.add_child(place, true)
	place.position = centre
	return place


func _ready() -> void:
	add_to_group(ToucheFouiller.GROUPE)
	var boite := BoxShape3D.new()
	boite.size = taille
	_forme.shape = boite
	_invite.position.y = HAUTEUR_TEXTE - taille.y / 2.0


func _process(delta: float) -> void:
	var combien: int = quoi["combien"].call()
	collision_layer = Calques.CLIC_PNJ if combien > 0 else 0
	if _reste >= 0.0:
		_avancer(delta, combien)
	_invite.visible = combien > 0 and a_portee()
	if _invite.visible:
		_invite.text = texte()
		_invite.modulate = COULEUR_MANQUE if _reste < 0.0 and _possede() < combien else Color.WHITE


## Ce qui se lit sur la place : "" s'il n'y a rien à réparer.
func texte() -> String:
	var combien: int = quoi["combien"].call()
	if combien <= 0:
		return ""
	if _reste >= 0.0:
		return "Tu répares %s… %d %%" % [quoi["nom"], roundi(100.0 * (1.0 - _reste / maxf(_duree, 0.001)))]
	return "Clic droit : réparer %s (%s, tu en as %d)" % [quoi["nom"], _prix(combien), _possede()]


func en_cours() -> bool:
	return _reste >= 0.0


## Pourquoi un clic ne réparerait rien maintenant (refus.gd), "" s'il répare.
func raison_du_refus() -> String:
	var combien: int = quoi["combien"].call()
	if combien <= 0:
		return "%s n'a rien à réparer" % quoi["nom"]
	if en_cours():
		return "tu répares déjà %s" % quoi["nom"]
	return "il te faut %s, tu en as %d" % [_prix(combien), _possede()] if _possede() < combien else ""


## Du bord de la boîte : une brèche est large. Faux pour un joueur mort.
func a_portee() -> bool:
	var joueur := get_tree().get_first_node_in_group("joueur") as Node3D
	if joueur == null or not get_node("/root/Joueur").personnage.est_vivant():
		return false
	var ici := to_local(joueur.global_position)
	return ici.distance_to(ici.clamp(-taille / 2.0, taille / 2.0)) <= PORTEE


func clic_droit() -> bool:
	var combien: int = quoi["combien"].call()
	if combien <= 0 or en_cours():
		return false
	var possede := _possede()
	var debug := get_node("/root/Debug")
	if possede < combien:
		Refus.dire(self, quoi["nom"], "il te faut %s, tu en as %d" % [_prix(combien), possede])
		debug.noter("château", "réparer %s refusé : %s, il en a %d" % [quoi["nom"], _prix(combien), possede])
		return false
	_duree = duree_forcee if duree_forcee >= 0.0 else float(Catalogue.reglage("reparer_s"))
	_reste = _duree
	var joueur := get_tree().get_first_node_in_group("joueur") as Node3D
	_depuis = joueur.global_position if joueur != null else global_position
	_pv = get_node("/root/Joueur").personnage.obtenir_pv()
	debug.noter("château", "commence à réparer %s (%.1f s%s), en %s" % [quoi["nom"], _duree,
		", en plein combat" if _en_combat() else "", debug.lieu(global_position)])
	if _duree <= 0.0:
		_finir(combien)
	return true


func _possede() -> int:
	return (get_node("/root/Joueur").inventaire as Inventaire).compter(quoi["objet"])


# Sur place, sans être frappé : le temps passe. Un coup ou un pas, et tout est à refaire.
func _avancer(delta: float, combien: int) -> void:
	var joueur := get_tree().get_first_node_in_group("joueur") as Node3D
	var pv: int = get_node("/root/Joueur").personnage.obtenir_pv()
	var pourquoi := ""
	if combien <= 0:
		pourquoi = "plus rien à réparer"
	elif joueur == null or not get_node("/root/Joueur").personnage.est_vivant():
		pourquoi = "le héros est tombé"
	elif pv < _pv:
		pourquoi = "un coup reçu"
	elif joueur.global_position.distance_to(_depuis) > float(Catalogue.reglage("reparer_bouge_m")):
		pourquoi = "il a bougé"
	_pv = pv
	if pourquoi != "":
		_reste = -1.0
		_dire("Réparation interrompue : %s" % pourquoi, COULEUR_REFUS)
		get_node("/root/Debug").noter("château", "réparer %s interrompu : %s, rien dépensé" % [quoi["nom"], pourquoi])
		return
	_reste -= delta
	if _reste <= 0.0:
		_finir(combien)


func _finir(combien: int) -> void:
	_reste = -1.0
	var sac: Inventaire = get_node("/root/Joueur").inventaire
	if sac.compter(quoi["objet"]) < combien:
		_dire("Il te faut %s, tu en as %d" % [_prix(combien), sac.compter(quoi["objet"])], COULEUR_REFUS)
		return
	sac.retirer(quoi["objet"], combien)
	if quoi.get("au_chateau", false):  # une mort remet le château comme au début de la quête : ce qu'il y a mis lui revient
		get_node("/root/Joueur").histoire.prendre(quoi["objet"], combien)
	quoi["reparer"].call()
	_dire("Réparé : %s (-%s)" % [quoi["nom"], _prix(combien)])
	var debug := get_node("/root/Debug")
	debug.noter("château", "réparé : %s, %s, en %s" % [quoi["nom"], _prix(combien), debug.lieu(global_position)])
	get_node("/root/Sons").jouer(quoi["son"], global_position)
	get_node("/root/Sauvegarde").demander_sauvegarde()


func _prix(combien: int) -> String:
	var nom: String = Catalogue.obtenir_objet(quoi["objet"])["nom"]
	return "%d %s%s" % [combien, nom.to_lower(), "s" if combien > 1 else ""]


func _en_combat() -> bool:
	var joueur := get_tree().get_first_node_in_group("joueur")
	return joueur != null and joueur.get_node("Regeneration").en_combat()


func _dire(texte: String, couleur := Color.WHITE) -> void:
	var butin := ToucheFouiller.butin_joueur(self)
	if butin != null:
		butin.message(texte, couleur)
