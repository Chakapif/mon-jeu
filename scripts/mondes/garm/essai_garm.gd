extends Node
## essai_garm.gd — La commande /garm : dans la cour de Garm, prêt à se battre.
## Elle emmène toujours, jamais l'inverse : déjà sur place, tout est remis à neuf ; dans un
## autre monde, on en revient d'abord. Pour rentrer : le portail, ou /lieu chateau.

const Commandes := "res://scripts/commandes_terminal.gd"
const PassageMonde := preload("res://scripts/mondes/passage_monde.gd")
const OutilsJoueur := preload("res://scripts/boss_final/ossature/outils_joueur.gd")
const COUR := "cour_de_garm"
const RETOUR_MAX_MS := 20000


func _ready() -> void:
	if Catalogue.systeme_actif("essai_garm") and ResourceLoader.exists(Commandes):
		load(Commandes).ajouter("garm", "va affronter Garm, le chien enchaîné (/lieu chateau pour rentrer)", _garm)


func _garm(_mots: PackedStringArray) -> String:
	var heros := get_tree().get_first_node_in_group("joueur") as CharacterBody3D
	if heros == null:
		return "Personne sur la carte."
	if not OutilsJoueur.vivant(heros):
		return "Tu es mort : attends d'être revenu, puis recommence."
	var passage := PassageMonde.de(heros)
	if passage.nom == COUR:
		passage.monde.recommencer()
		OutilsJoueur.poser(heros, passage.monde.get_node("Arrivee").global_transform)
		return "Garm est de nouveau couché, les six pierres debout. Approche-le pour le réveiller."
	if passage.ailleurs():
		_passer_par_la_carte(heros, passage)
		return "Je te ramène sur la carte, puis chez Garm."
	return "En route vers la cour de Garm. Approche-le pour le réveiller ; /lieu chateau te ramène." if passage.partir(heros, COUR) \
		else "Impossible maintenant : la raison est dans le journal de partie."


# Le retour d'un autre monde prend le temps d'un fondu (passage_monde.gd).
func _passer_par_la_carte(heros: CharacterBody3D, passage: Node) -> void:
	passage.revenir(heros)
	var fin := Time.get_ticks_msec() + RETOUR_MAX_MS
	while is_instance_valid(passage) and (passage.ailleurs() or passage._en_route):
		if Time.get_ticks_msec() > fin or not is_inside_tree():
			return
		await get_tree().process_frame
	if is_instance_valid(passage) and is_instance_valid(heros):
		passage.partir(heros, COUR)
