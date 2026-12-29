extends "res://scripts/boss_final/ossature/cible.gd"
## =============================================================================
## cible_feu.gd — Ce que le joueur vise et frappe : le Phénix, ou son œuf
## =============================================================================
## Tout vient de cible.gd (ossature). En plus : « facteur » (en vol, les coups portent
## peu) et « par_coup » (l'œuf : chaque coup vaut un, quelle que soit l'arme).

var facteur := 1.0
var par_coup := false


func _init(fiche: Dictionary = {}) -> void:
	super(fiche)
	toujours_ciblable = true


func pourquoi_intouchable() -> String:
	if touchable and par_coup:
		return "chaque coup compte pour un, encore %d : à refaire tout de suite" % personnage.obtenir_pv()
	return super()


func subir_degats(montant: int) -> void:
	if montant <= 0:
		return
	super(1 if par_coup else maxi(roundi(montant * facteur), 1))
