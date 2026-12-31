extends Area3D
## =============================================================================
## a_reparer.gd — Un clic droit répare ce qui est cassé, contre des matériaux
## =============================================================================
##     var place := AReparer.poser(parent, centre, taille, {"nom": "le mur",
##         "objet": "pierre", "son": "coup_de_pioche",
##         "combien": func() -> int: ..., "reparer": func() -> void: ...})
## Couvre une boîte de [param taille] mètres. Tant que "combien" renvoie 0, il n'y a
## rien à réparer : ni texte, ni clic. En plein combat, le texte dit d'attendre, et le
## clic passe au travers.

const Calques := preload("res://scripts/calques.gd")
const ToucheFouiller := preload("res://scripts/touche_fouiller.gd")
const Refus := preload("res://scripts/refus.gd")
const SCENE := "res://scenes/a_reparer.tscn"
const PORTEE := 3.0  # m, du héros au bord de la boîte
const HAUTEUR_TEXTE := 1.9
const COULEUR_REFUS := Color(1.0, 0.5, 0.4)

var quoi: Dictionary
var taille: Vector3

@onready var _forme: CollisionShape3D = $Forme
@onready var _invite: Label3D = $Invite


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


func _process(_delta: float) -> void:
	var combien: int = quoi["combien"].call()
	var calme := not _en_combat()
	collision_layer = Calques.CLIC_PNJ if combien > 0 and calme else 0
	_invite.visible = combien > 0 and a_portee()
	if _invite.visible:
		_invite.text = texte()


## Ce qui se lit sur la place : "" s'il n'y a rien à réparer.
func texte() -> String:
	var combien: int = quoi["combien"].call()
	if combien <= 0:
		return ""
	return "Clic droit : réparer %s (%s)" % [quoi["nom"], _prix(combien)] if not _en_combat() \
		else "Après le combat, tu pourras réparer %s" % quoi["nom"]


## Pourquoi un clic ne réparerait rien maintenant (refus.gd), "" s'il répare.
func raison_du_refus() -> String:
	var combien: int = quoi["combien"].call()
	if combien <= 0:
		return "%s n'a rien à réparer" % quoi["nom"]
	if _en_combat():
		return "après le combat, tu pourras réparer %s" % quoi["nom"]
	var possede: int = get_node("/root/Joueur").inventaire.compter(quoi["objet"])
	return "il te faut %s, tu en as %d" % [_prix(combien), possede] if possede < combien else ""


## Du bord de la boîte : une brèche est large. Faux pour un joueur mort.
func a_portee() -> bool:
	var joueur := get_tree().get_first_node_in_group("joueur") as Node3D
	if joueur == null or not get_node("/root/Joueur").personnage.est_vivant():
		return false
	var ici := to_local(joueur.global_position)
	return ici.distance_to(ici.clamp(-taille / 2.0, taille / 2.0)) <= PORTEE


func clic_droit() -> bool:
	var combien: int = quoi["combien"].call()
	if combien <= 0 or _en_combat():
		return false
	var sac: Inventaire = get_node("/root/Joueur").inventaire
	var possede := sac.compter(quoi["objet"])
	if possede < combien:
		Refus.dire(self, quoi["nom"], "il te faut %s, tu en as %d" % [_prix(combien), possede])
		return false
	sac.retirer(quoi["objet"], combien)
	quoi["reparer"].call()
	_dire("Réparé : %s (-%s)" % [quoi["nom"], _prix(combien)])
	var debug := get_node("/root/Debug")
	debug.noter("château", "réparé : %s, %s, en %s" % [quoi["nom"], _prix(combien), debug.lieu(global_position)])
	get_node("/root/Sons").jouer(quoi["son"], global_position)
	get_node("/root/Sauvegarde").demander_sauvegarde()
	return true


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
