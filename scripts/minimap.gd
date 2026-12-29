extends "res://scripts/vue_carte.gd"
## Minimap en haut à droite, centrée sur le joueur (scenes/minimap.tscn).
## CHOIX PROVISOIRES, réglables dans l'Inspecteur : nord fixe en haut, 50 m
## visibles de chaque côté du joueur (sous le rayon de chargement des squelettes), 180 px, tous les ennemis de cette zone.
## Ni zoom ni brouillard. Le cadre est un PanelContainer (habillé par le
## thème), placé dans "ZoneMinimap" (groupe "zone_minimap") : le nom de la carte
## et les boutons s'y ajoutent dessous.

@export var taille: float = 180.0       ## côté, en pixels
@export var rayon_visible: float = 50.0 ## mètres entre le joueur et le bord


func _ready() -> void:
	super()
	images_par_seconde = 10.0
	custom_minimum_size = Vector2.ONE * taille


func _zone_visible() -> Rect2:
	var centre := au_sol(joueur) if is_instance_valid(joueur) else position_depart
	return Rect2(centre - Vector2.ONE * rayon_visible, Vector2.ONE * rayon_visible * 2.0)
