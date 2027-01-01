extends "res://scripts/coffre.gd"
## Un coffre qui tient ce qu'un boss devait au héros (butin_laisse.gd) : la ligne « ennemi:… » de
## butin.json, à la place d'une ligne « coffre:… ». Tout le reste est celui de tous les coffres.

var gain := ""


func source() -> String:
	return gain
