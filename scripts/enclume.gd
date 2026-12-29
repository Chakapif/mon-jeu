extends "res://scripts/poste_metier.gd"
## L'enclume du château, où travaille le forgeron (forgeron.gd). Créée par metiers.gd ;
## sa place est dans data/metiers.json, « enclume ».

const FenetreForge := preload("res://scripts/fenetre_forge.gd")


func _ready() -> void:
	name = "EnclumeDuForgeron"
	_reglages = Metiers.reglages("forgeron")["enclume"]
	action = "forger"
	la_sienne = "res://scenes/essais/enclume.tscn"
	forme = Vector3(1.3, 1.15, 0.9)
	fenetre = FenetreForge.new()
	fenetre.enclume = self
	fenetre.forgeron = metier
	super()
