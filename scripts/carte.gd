extends CanvasLayer
## Grande carte du monde (scenes/carte.tscn). Fermée au départ, ouverte par
## basculer() (signal "carte_demandee" du HUD, relié dans main.gd). Échap la
## ferme. Le jeu continue derrière. Ni zoom ni téléportation.
## Les ennemis en rouge, même lointains ou endormis : CHOIX PROVISOIRE.

## Émis à chaque ouverture (main.gd ferme alors les panneaux du HUD).
signal ouverte

const ThemeInterface := preload("res://scripts/theme_interface.gd")
const LegendeCarte := preload("res://scripts/legende_carte.gd")

## Vrai pendant le combat final : elle montrerait la forêt.
var interdite := false:
	set(valeur):
		interdite = valeur
		if interdite:
			fermer()

@onready var panneau: Panel = $Panneau
@onready var vue: Control = $Panneau/Marge/Contenu/Cadre/Vue


func _ready() -> void:
	panneau.visible = false
	if ThemeInterface.actif():
		var ancienne: Control = $Panneau/Marge/Contenu/Legende
		var encre := LegendeCarte.new()
		encre.visibility_changed.connect(func() -> void: ancienne.visible = not encre.visible)
		$Panneau/Marge/Contenu.add_child(encre)
	ThemeInterface.habiller(panneau, "carte")


func configurer(joueur: Node3D, depart: Vector2, chateau: Vector2) -> void:
	vue.configurer(joueur, depart, chateau)


func basculer() -> void:
	if est_ouverte():
		fermer()
	else:
		ouvrir()


func ouvrir() -> void:
	if interdite or est_ouverte():
		return
	panneau.visible = true
	vue.queue_redraw()
	get_node("/root/Debug").noter("fenetre", "ouverte : carte")
	ouverte.emit()


func fermer() -> void:
	panneau.visible = false


func est_ouverte() -> bool:
	return panneau.visible


# Avant le HUD, sans consommer la touche : Échap garde ses autres effets.
func _shortcut_input(evenement: InputEvent) -> void:
	if est_ouverte() and evenement.is_action_pressed("pause"):
		fermer()
