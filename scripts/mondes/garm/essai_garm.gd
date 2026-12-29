extends Node
## essai_garm.gd — La commande /garm : droit dans la cour de Garm, sans attendre le sorcier.
## Une deuxième fois, elle le ramène ; une troisième, le combat est neuf.

const Commandes := preload("res://scripts/commandes_terminal.gd")
const PassageMonde := preload("res://scripts/mondes/passage_monde.gd")


func _ready() -> void:
	if Catalogue.systeme_actif("essai_garm"):
		Commandes.ajouter("garm", "l'essai de Garm : y aller, ou en revenir", _garm)


func _garm(_mots: PackedStringArray) -> String:
	var heros := get_tree().get_first_node_in_group("joueur") as CharacterBody3D
	if heros == null:
		return "Personne sur la carte."
	var passage := PassageMonde.de(heros)
	if passage.ailleurs():
		return "Retour sur la carte." if passage.revenir(heros) else "Pas maintenant."
	return "En route vers la cour de Garm." if passage.partir(heros, "cour_de_garm") \
		else "Impossible maintenant : la raison est dans le journal de partie."
