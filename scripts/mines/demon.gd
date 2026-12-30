extends Node3D
## =============================================================================
## demon.gd — Le démon de feu, après la dixième manche des mines
## =============================================================================
## À FAIRE : ce fichier est à l'agent « démon ». Le déroulé et les points d'accroche sont
## dans docs/conception/2026-12-30-mines-contrat.md. Tant qu'il est vide, la dixième
## manche finit comme les autres.

## Les tambours se taisent, les torches vont s'éteindre.
signal commence
## Il est mort : la dixième manche peut finir.
signal vaincu

const Assaut := preload("res://scripts/assaut.gd")


## assauts_demon.json.
static func reglages() -> Dictionary:
	return Assaut.reglages()["demon"]
