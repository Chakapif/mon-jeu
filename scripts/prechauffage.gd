extends CanvasLayer
## =========================================================================
## prechauffage.gd — Compile les shaders pendant l'écran « Chargement… »
## =========================================================================
## Sans cela, le jeu gèle la première fois qu'un matériau entre dans le champ.
## Avec gl_compatibility, Godot n'a pas de précompilation : sa documentation
## demande d'afficher les matériaux au moins une image pendant le chargement
## (« Reducing stutter from shader compilations »). On fait donc faire un tour
## à la caméra derrière un écran noir, puis ce nœud s'efface.
##
## Ne couvre que ce qui est visible depuis le point de départ : un effet qui
## n'existe pas encore (sort, montée de niveau) se compile à sa première vue.
## Sur la carte d'essai, prechauffage_effets.gd en prépare une partie.

## Quarts de tour : le champ horizontal dépasse 90°, ils couvrent tout.
const DIRECTIONS := 4
const Effets := preload("res://scripts/prechauffage_effets.gd")

var pivot: Node3D


func _ready() -> void:
	# Sans écran (tests, --headless), il n'y a rien à compiler.
	if DisplayServer.get_name() == "headless" or pivot == null:
		queue_free()
		return
	add_to_group("prechauffage")
	_prechauffer()
	# Rechargée derrière l'écran noir de la mort, qui attend la fin de ce tour.
	if get_tree().get_first_node_in_group("ecran_mort") != null:
		return
	layer = 100
	var fond := ColorRect.new()
	fond.color = Color.BLACK
	fond.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(fond)
	var texte := Label.new()
	texte.text = "Chargement…"
	texte.set_anchors_preset(Control.PRESET_FULL_RECT)
	texte.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	texte.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(texte)


func _prechauffer() -> void:
	# D'abord sans la 3D, pour que le texte soit affiché avant la longue image.
	get_viewport().disable_3d = true
	for i in 2:
		await get_tree().process_frame
	get_viewport().disable_3d = false
	var depart := pivot.rotation.y
	for i in DIRECTIONS:
		pivot.rotation.y = depart + i * TAU / DIRECTIONS
		# Deux images : la première peut être celle d'avant la rotation.
		for j in 2:
			await get_tree().process_frame
	pivot.rotation.y = depart
	if Catalogue.systeme_actif(Effets.SYSTEME):
		await Effets.preparer(pivot)
	queue_free()
