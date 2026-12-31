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
		load(Commandes).ajouter("garm", "va affronter Garm, le chien enchaîné (/lieu chateau pour rentrer ; /garm pierre : droit à la pierre qui cède)", _garm)


func _garm(mots: PackedStringArray) -> String:
	var heros := get_tree().get_first_node_in_group("joueur") as CharacterBody3D
	var pierre := not mots.is_empty() and mots[0].to_lower() == "pierre"
	if heros == null:
		return "Personne sur la carte."
	if not OutilsJoueur.vivant(heros):
		return "Tu es mort : attends d'être revenu, puis recommence."
	var passage := PassageMonde.de(heros)
	if passage.nom == COUR:
		passage.marquer_essai()
		passage.monde.recommencer()
		OutilsJoueur.poser(heros, passage.monde.get_node("Arrivee").global_transform)
		if pierre:
			_pris_derriere_une_pierre(heros, passage.monde)
			return "Garm est réveillé, sa chaîne prise autour d'une pierre : il va l'arracher. Reste loin, ou reviens l'enrouler."
		return "Garm est de nouveau couché, les six pierres debout. Approche-le pour le réveiller."
	if passage.ailleurs():
		_passer_par_la_carte(heros, passage, pierre)
		return "Je te ramène sur la carte, puis chez Garm."
	if not passage.partir(heros, COUR, true):
		return "Impossible maintenant : la raison est dans le journal de partie."
	if pierre:
		_une_fois_arrive(heros, passage)
	return "En route vers la cour de Garm. Approche-le pour le réveiller ; /lieu chateau te ramène."


# « /garm pierre » d'ailleurs : arrivé dans la cour, sa chaîne est déjà prise.
func _une_fois_arrive(heros: CharacterBody3D, passage: Node) -> void:
	var fin := Time.get_ticks_msec() + RETOUR_MAX_MS
	while is_instance_valid(passage) and (passage.nom != COUR or passage._en_route):
		if Time.get_ticks_msec() > fin or not is_inside_tree():
			return
		await get_tree().process_frame
	if is_instance_valid(passage) and is_instance_valid(heros):
		_pris_derriere_une_pierre(heros, passage.monde)


# Droit à la pierre qui cède : sa chaîne déjà prise une fois et demie autour de la première
# pierre, le héros de l'autre côté de la cour, hors d'atteinte.
static func _pris_derriere_une_pierre(heros: CharacterBody3D, cour: Node3D) -> void:
	var garm: Node = cour.combat.garm
	garm.enrouler_autour(0, 1.5)
	garm._courir()
	garm._changer_etat(garm.Etat.ATTAQUE)
	OutilsJoueur.poser(heros, Transform3D(Basis.IDENTITY, cour.to_global(Vector3(-30.0, 0.2, 10.0))))
	cour.get_node("/root/Debug").noter("garm", "/garm pierre : chaîne prise autour de la pierre 0, %.1f m libres" % garm.ficelle.libre())


# Le retour d'un autre monde prend le temps d'un fondu (passage_monde.gd).
func _passer_par_la_carte(heros: CharacterBody3D, passage: Node, pierre := false) -> void:
	passage.revenir(heros)
	var fin := Time.get_ticks_msec() + RETOUR_MAX_MS
	while is_instance_valid(passage) and (passage.ailleurs() or passage._en_route):
		if Time.get_ticks_msec() > fin or not is_inside_tree():
			return
		await get_tree().process_frame
	if is_instance_valid(passage) and is_instance_valid(heros) and passage.partir(heros, COUR, true) and pierre:
		_une_fois_arrive(heros, passage)
