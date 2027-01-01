extends "res://scripts/rocher_roulant.gd"
## boule_qui_roule.gd — La boule de pierre d'un piège du labyrinthe (pieges/boule.gd)
## Le rocher qui roule du jeu, tel quel : il dévale, écrase le héros et les ennemis sur sa
## route (rochers_roulants.json). Deux différences : on ne le pousse pas d'un clic, c'est la
## dalle du piège qui le lâche ; et il épargne ceux que le piège prend lui-même (Talos, qui
## tombe à genoux au lieu de perdre une part de sa vie).

var epargnes: Array = []


func _ready() -> void:
	super()
	remove_from_group(ToucheFouiller.GROUPE)
	remove_from_group("rochers_roulants")  # il ne retourne pas à sa place : il ne sert qu'une fois


func a_portee() -> bool:
	return false


func clic_droit() -> bool:
	return false


func raison_du_refus() -> String:
	return ""


func _ecraser_un_ennemi(ennemi: Node3D) -> void:
	if not ennemi in epargnes:
		super(ennemi)
