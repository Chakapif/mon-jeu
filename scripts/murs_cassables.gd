extends Node3D
## =============================================================================
## murs_cassables.gd — Quels murs de la carte se cassent
## =============================================================================
## Système « murs_cassables » (data/systemes.json), éteint par défaut. Réglages dans
## data/murs_cassables.json, qu'une carte complète dans son dossier (data/essai/...) :
##   "murs"  : les pans du château qui se cassent, par leur nom dans chateau.tscn
##             (pans droits seulement : Mur_Nord_1, Mur_Sud_2...) ;
##   "isoles": des pans posés à part, pour s'exercer ;
##   "coups", "tour", "reste" : ce que tient chaque morceau d'un pan (mur_cassable.gd).
## /mur au terminal de test frappe le plus proche, /mur reparer les refait tous.

const MurCassable := preload("res://scripts/mur_cassable.gd")
const Commandes := "res://scripts/commandes_terminal.gd"
const MODELE_ISOLE := "Mur_Sud_1"


func _ready() -> void:
	name = "MursCassables"
	add_to_group("systeme_murs_cassables")
	var chateau := get_parent().get_node_or_null("Chateau")
	var reglages := Catalogue.reglages_murs()
	# D'abord les pans à part : leur modèle est copié tant qu'il est encore ordinaire.
	if chateau != null:
		for place: Dictionary in reglages["isoles"]:
			_poser_a_part(chateau.get_node(MODELE_ISOLE), place, reglages)
	for nom: String in reglages["murs"]:
		var pan := chateau.get_node_or_null(nom) as StaticBody3D if chateau != null else null
		if pan == null:
			push_warning("murs_cassables.json : aucun mur « %s » dans ce château" % nom)
		else:
			MurCassable.rendre_cassable(pan, reglages)
	if ResourceLoader.exists(Commandes):
		(load(Commandes) as GDScript).ajouter("mur", "frappe le mur cassable le plus proche (reparer : les refait)", commande)


# Tout de suite, avant que la carte des chemins ne lise les murs.
func _poser_a_part(modele: Node, place: Dictionary, reglages: Dictionary) -> void:
	var pan := modele.duplicate() as StaticBody3D
	pan.name = "MurIsole"
	add_child(pan, true)
	pan.global_transform = Transform3D(Basis(Vector3.UP, deg_to_rad(place["cap_degres"])),
		Vector3(place["x"], place["y"], place["z"]))
	MurCassable.rendre_cassable(pan, reglages).bouts_tenus = false


## Réponse à /mur.
func commande(arguments: PackedStringArray) -> String:
	var murs := get_tree().get_nodes_in_group(MurCassable.GROUPE)
	if murs.is_empty():
		return "Aucun mur cassable sur cette carte."
	if not arguments.is_empty():
		if arguments[0].to_lower() != "reparer":
			return "Usage : /mur, /mur reparer"
		for mur in murs:
			mur.reparer()
		return "Murs réparés."
	var joueur := get_tree().get_first_node_in_group("joueur") as Node3D
	murs.sort_custom(func(a: Node3D, b: Node3D) -> bool:
		return a.global_position.distance_squared_to(joueur.global_position) \
			< b.global_position.distance_squared_to(joueur.global_position))
	var pan: Node3D = murs[0].pan
	var devant: Vector3 = pan.global_position - joueur.global_position
	var ici := pan.to_local(joueur.global_position)
	var bout: float = murs[0].taille_courtine().x / 2.0
	var point := pan.to_global(Vector3(clampf(ici.x, -bout, bout), ici.y, ici.z))
	if not murs[0].tient_en(point):
		return "Plus rien à casser ici."
	var quoi: String = murs[0].nom_en(point)
	return "Tombé : %s." % quoi if murs[0].encaisser(1, point, devant) else "Abîmé, fissuré : %s." % quoi
