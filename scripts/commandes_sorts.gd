extends Node
## =============================================================================
## commandes_sorts.gd — /ulti, /sorts : les sorts tout de suite prêts ; /barre : les ranger
## =============================================================================
## /barre : voir rangement_sorts.gd. Créé par main.gd sur la carte à
## arbre de talents. Jeanzantest a son propre /ulti (commandes_styles.gd).

const Commandes := preload("res://scripts/commandes_terminal.gd")
const RangementSorts := preload("res://scripts/rangement_sorts.gd")

var _combat: Node


func _init(combat: Node) -> void:
	name = "CommandesSorts"
	_combat = combat


func _ready() -> void:
	for nom: String in ["ulti", "sorts"]:
		Commandes.ajouter(nom, "tous tes sorts sont prêts tout de suite, coups ultimes compris", rendre)
	Commandes.ajouter("barre", "range tes sorts : meilleurs, 6 boule de feu, ou annuler", func(mots: PackedStringArray) -> String:
		return RangementSorts.commande(get_node("/root/Joueur"), mots)["texte"])
	Commandes.ajouter("talents", "meilleurs : met tes points libres et range ta barre ; annuler : rend tout ; ouvrir arc : la fenêtre", func(mots: PackedStringArray) -> String:
		return RangementSorts.commande_talents(get_node("/root/Joueur"), mots)["texte"])


func rendre(_arguments: PackedStringArray) -> String:
	var rendus: Array = _combat.rendre_tous_les_sorts()
	get_node("/root/Debug").noter("sorts", "attentes remises à zéro : %s" % (", ".join(rendus) if not rendus.is_empty() else "aucune"))
	return "Tes sorts sont tous prêts, coups ultimes compris."
