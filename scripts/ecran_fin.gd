extends CanvasLayer
## =============================================================================
## ecran_fin.gd — La partie est perdue : ce qu'on a accompli, puis recommencer
## =============================================================================
## Montré par retour_au_spawn.gd, le jeu en pause, quand la carte n'a pas la scène
## de la mort (système "mort_animee") : avec elle, tout repart sans bouton.

const Butin := preload("res://scripts/butin.gd")


func _init() -> void:
	name = "EcranFin"
	layer = 50
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	var fond := ColorRect.new()
	fond.color = Color(0.0, 0.0, 0.0, 0.8)
	fond.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(fond)
	var centre := CenterContainer.new()
	centre.set_anchors_preset(Control.PRESET_FULL_RECT)
	fond.add_child(centre)
	var colonne := VBoxContainer.new()
	colonne.add_theme_constant_override("separation", 12)
	centre.add_child(colonne)

	for ligne in bilan():
		var etiquette := Label.new()
		etiquette.text = ligne
		etiquette.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		etiquette.add_theme_font_size_override("font_size", 26)
		colonne.add_child(etiquette)

	var bouton := Button.new()
	bouton.name = "Recommencer"
	bouton.text = "Recommencer"
	bouton.add_theme_font_size_override("font_size", 26)
	bouton.pressed.connect(_recommencer)
	colonne.add_child(bouton)
	bouton.grab_focus()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


## Les lignes de l'écran, lues sur le joueur avant qu'il redevienne neuf.
func bilan() -> Array:
	var joueur: Node = get_node("/root/Joueur")
	var quetes := 0
	for quete in joueur.quetes.vers_dictionnaire().values():
		quetes += int(quete.get("fois_rendue", 0))
	var objets := 0
	for quantite in joueur.inventaire.vers_dictionnaire().values():
		objets += int(quantite)
	return [
		"Fin de la partie %d" % get_node("/root/Sauvegarde").manche(),
		"Niveau atteint : %d" % joueur.personnage.obtenir_niveau(),
		"Quêtes rendues : %d" % quetes,
		"Bourse : %s" % Butin.texte_monnaie(joueur.inventaire.pieces),
		"Objets dans le sac : %d" % objets,
	]


func _recommencer() -> void:
	queue_free()
	get_node("/root/Sauvegarde").recommencer()
