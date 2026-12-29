extends "res://scripts/dragon_cible.gd"
## =============================================================================
## cible.gd — Un corps du combat final que le joueur vise et frappe
## =============================================================================
## Le contrat des ennemis est déjà écrit dans dragon_cible.gd (vie, plancher,
## touchable, signal blesse) : on n'y ajoute que ce qui change ici. Il ne bouge pas
## tout seul et n'attaque pas.

func _init(fiche: Dictionary = {}) -> void:
	super(fiche)
	remove_from_group("dragons_volants")
	add_to_group("hors_carte")  # loin au-dessus de la carte : rien à y montrer
	top_level = false
	donnees = {"famille": ""}.merged(fiche, true)


## Sa grosseur à plat, en mètres : ce qu'on touche et ce qu'on clique.
func grossir(rayon: float, hauteur: float) -> void:
	rayon_corps = rayon
	hauteur_visee = hauteur
	for forme in find_children("*", "CollisionShape3D", false, false):
		(forme.shape as SphereShape3D).radius = rayon
