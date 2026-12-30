extends "res://scripts/pnj.gd"
## =============================================================================
## montre_elephant.gd — L'éléphant de guerre, à regarder seulement (montrer.gd)
## =============================================================================
## Son corps change avec le système « elephant_sauvage », comme dans elephant.gd.

const SAUVAGE := "elephant_sauvage"


func _varier_les_animations() -> void:
	if Catalogue.systeme_actif(SAUVAGE):
		chemin_modele = donnees["elephant"]["sauvage"]["modele"]
