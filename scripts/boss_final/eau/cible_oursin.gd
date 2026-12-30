extends "res://scripts/boss_final/ossature/cible.gd"
## =============================================================================
## cible_oursin.gd — Ce que le joueur vise et frappe sur un oursin du Kraken
## =============================================================================
## Tout vient de cible.gd (ossature). Un oursin ne meurt pas : chaque coup le pousse,
## quelle que soit l'arme, et sa vie revient aussitôt.

## Il vient d'être frappé par cette attaque (« tir_rapide », « foudre »...).
signal frappe(sort: String)


func _init(fiche: Dictionary = {}) -> void:
	super(fiche)
	touchable = true


## Le courant emporte le joueur de 50 m pendant un sort de 2 s : la portée ne se juge
## qu'au début, comme pour un dragon en vol.
func suivi_en_vol() -> bool:
	return true


func subir_degats(montant: int) -> void:
	if not touchable or montant <= 0:
		return
	super(1)
	personnage.modifier_pv(1)
	frappe.emit(get_node("/root/Debug").coup_en_cours())
