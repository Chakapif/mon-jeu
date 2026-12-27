extends "res://scripts/dragon_cible.gd"
## =============================================================================
## cible_feu.gd — Ce que le joueur vise et frappe : le Phénix, ou son œuf
## =============================================================================
## Tout vient de dragon_cible.gd. En plus : « facteur » (en vol, les coups portent
## peu) et « par_coup » (l'œuf : chaque coup vaut un, quelle que soit l'arme).

var facteur := 1.0
var par_coup := false


func _init(fiche: Dictionary = {}) -> void:
	super(fiche)
	remove_from_group("dragons_volants")  # Tab et le vol le mettraient à part
	toujours_ciblable = true


func subir_degats(montant: int) -> void:
	if montant <= 0:
		return
	super(1 if par_coup else maxi(roundi(montant * facteur), 1))
