extends "res://scripts/ennemi.gd"
## =============================================================================
## mannequin.gd — Mannequin d'entraînement (scenes/mannequin.tscn)
## =============================================================================
## Un ennemi qui ne bouge pas (distance_detection 0 dans pnjs.json) et ne perd
## jamais de points de vie : la force de chaque coup s'affiche au-dessus de lui,
## comme les dégâts sur les autres ennemis (chiffres_degats.gd).

var ne_perd_jamais_de_vie := true  # lu par coup_donne.gd


func repoussable() -> bool:
	return false


func subir_degats(montant: int) -> void:
	if montant <= 0:
		return
	_jouer(anim_touche, true)
	get_tree().create_timer(0.6).timeout.connect(_jouer.bind(anim_repos))
