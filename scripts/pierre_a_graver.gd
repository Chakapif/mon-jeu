extends "res://scripts/poste_metier.gd"
## La pierre à graver du château, où travaille le graveur (graveur.gd). Créée par
## metiers.gd ; sa place est dans data/metiers.json, « pierre_a_graver ».

const FenetreGraveur := preload("res://scripts/fenetre_graveur.gd")


func _ready() -> void:
	name = "PierreAGraver"
	_reglages = Metiers.reglages("graveur")["pierre_a_graver"]
	action = "graver une rune"
	la_sienne = "res://scenes/essais/pierre_a_graver.tscn"
	forme = Vector3(1.0, 1.35, 0.6)
	fenetre = FenetreGraveur.new()
	fenetre.pierre = self
	fenetre.graveur = metier
	super()
