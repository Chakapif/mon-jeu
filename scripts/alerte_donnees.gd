extends CanvasLayer
## Bandeau affiché en jeu quand un fichier de données a une faute : sans lui,
## rien à l'écran n'expliquerait ce qui manque. Créé par main.gd.

const LIGNES_MAX := 6

var _erreurs: Array


func _init(erreurs: Array) -> void:
	_erreurs = erreurs
	name = "AlerteDonnees"
	layer = 50


func _ready() -> void:
	var cadre := PanelContainer.new()
	cadre.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 80)
	cadre.grow_horizontal = Control.GROW_DIRECTION_BOTH
	add_child(cadre)
	var colonne := VBoxContainer.new()
	cadre.add_child(colonne)

	var lignes := _erreurs.slice(0, LIGNES_MAX)
	if _erreurs.size() > LIGNES_MAX:
		lignes.append("... et %d autre(s), voir le journal" % (_erreurs.size() - LIGNES_MAX))
	var texte := Label.new()
	texte.name = "Texte"
	texte.text = "Faute dans les données du jeu :\n" + "\n".join(lignes)
	texte.custom_minimum_size.x = 700
	texte.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	texte.add_theme_color_override("font_color", Color(1.0, 0.75, 0.4))
	colonne.add_child(texte)

	var fermer := Button.new()
	fermer.text = "Fermer"
	fermer.focus_mode = Control.FOCUS_NONE  # sinon la barre d'espace le presse
	fermer.pressed.connect(queue_free)
	colonne.add_child(fermer)
