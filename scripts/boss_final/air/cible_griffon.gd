extends "res://scripts/dragon_cible.gd"
## =============================================================================
## cible_griffon.gd — Ce que le joueur vise et frappe sur le Griffon
## =============================================================================
## Tout vient de dragon_cible.gd (cible volante, portée jugée au lancement). En
## plus : les dégâts dépendent de ce qu'il fait (« facteurs » d'air.json).

## Par combien les dégâts reçus sont multipliés en ce moment.
var facteur := 1.0


func _init(fiche: Dictionary = {}) -> void:
	super(fiche)
	remove_from_group("dragons_volants")  # Tab et le vol le mettraient à part
	toujours_ciblable = true


func subir_degats(montant: int) -> void:
	if montant > 0:
		super(maxi(roundi(montant * facteur), 1))
