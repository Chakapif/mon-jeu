extends ScrollContainer
## =============================================================================
## choix_recompense.gd — Les objets au choix d'une quête, par emplacement
## =============================================================================
## Dans scenes/dialogue.tscn. Trois colonnes, celles du profil ("colonne" dans
## emplacements.json). Pour chaque emplacement : son nom, ce que le joueur y
## porte, et un bouton par objet proposé avec ce qu'il apporte. Trop d'objets
## pour l'écran : la liste défile.

## Un autre objet vient d'être choisi.
signal change

const Butin := preload("res://scripts/butin.gd")
const FournisseurJoueur := preload("res://scripts/fournisseur_donnees_personnage_joueur.gd")
const COLONNES := ["gauche", "droite", "bas"]
const LARGEUR_COLONNE := 392.0
## Le panneau s'arrête au-dessus de la barre de sorts (1280 x 720).
const HAUTEUR_MAX := 440.0
const TAILLE_ICONE := 22
const TAILLE_TITRE := 14
const TAILLE_OBJET := 13
const TAILLE_PORTE := 12

var boutons: Array[Button] = []

var _donnees: FournisseurJoueur
var _groupe: ButtonGroup

@onready var _colonnes: HBoxContainer = $Colonnes


func _ready() -> void:
	_donnees = FournisseurJoueur.new(get_node("/root/Joueur"))


## [param cles] : les objets proposés (clés de butin.gd).
func montrer(cles: Array[String]) -> void:
	for ancienne in _colonnes.get_children():
		_colonnes.remove_child(ancienne)
		ancienne.queue_free()
	boutons.clear()
	_groupe = ButtonGroup.new()
	var equipement: Dictionary = _donnees.obtenir_equipement_detaille()
	for cote: String in COLONNES:
		var colonne := VBoxContainer.new()
		colonne.custom_minimum_size.x = LARGEUR_COLONNE
		colonne.add_theme_constant_override("separation", 2)
		var faites: Array = []
		for emplacement in Catalogue.lister_emplacements():
			var sorte: String = emplacement["accepte"]
			if emplacement["colonne"] != cote or sorte in faites:
				continue
			faites.append(sorte)
			var proposes := cles.filter(func(cle: String) -> bool:
				return Catalogue.obtenir_objet(cle)["emplacement"] == sorte)
			if proposes.is_empty():
				continue
			colonne.add_child(_entete(emplacement["nom"], sorte, equipement))
			for cle: String in proposes:
				colonne.add_child(_bouton(cle))
		if colonne.get_child_count() == 0:
			colonne.free()
		else:
			_colonnes.add_child(colonne)
	scroll_vertical = 0
	var besoin := _colonnes.get_combined_minimum_size()
	custom_minimum_size = Vector2(besoin.x + 12.0, minf(besoin.y, HAUTEUR_MAX))


## La clé de l'objet choisi, "" tant qu'il n'y en a pas.
func choisi() -> String:
	var bouton := _groupe.get_pressed_button() if _groupe != null else null
	return "" if bouton == null else str(bouton.get_meta("cle"))


# « Anneau », et en face ce qui est porté : une ligne par place, deux pour les anneaux.
func _entete(nom: String, sorte: String, equipement: Dictionary) -> HBoxContainer:
	var entete := HBoxContainer.new()
	entete.set_meta("sorte", sorte)
	var titre := Label.new()
	titre.text = nom
	titre.add_theme_font_size_override("font_size", TAILLE_TITRE)
	titre.add_theme_color_override("font_color", Color("#e8c987"))
	titre.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	entete.add_child(titre)
	var portes := VBoxContainer.new()
	portes.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	portes.add_theme_constant_override("separation", 0)
	entete.add_child(portes)
	for place: String in Equipement.emplacements_pour(sorte):
		var porte: Dictionary = equipement.get(place, {})
		var ligne := Label.new()
		ligne.text = "rien de porté" if porte.is_empty() \
			else "porté : %s, %s" % [porte["nom"], porte["detail"].replace("\n", ", ")]
		ligne.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		ligne.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		ligne.tooltip_text = ligne.text
		ligne.mouse_filter = Control.MOUSE_FILTER_PASS
		ligne.add_theme_font_size_override("font_size", TAILLE_PORTE)
		ligne.add_theme_color_override("font_color", Color(porte.get("couleur", "#9a9a9a")))
		portes.add_child(ligne)
	return entete


func _bouton(cle: String) -> Button:
	var objet := Catalogue.obtenir_objet(cle)
	var apparence := _donnees.montrer_objet(cle)
	var bouton := Button.new()
	bouton.set_meta("cle", cle)
	bouton.text = "%s — %s" % [Butin.nom(cle), ", ".join(_donnees.effets_de(cle))]
	bouton.tooltip_text = "%s\n%s\n%s" % [apparence["rarete"], objet["description"], _donnees.comparaison(cle)]
	bouton.tooltip_text = bouton.tooltip_text.strip_edges()
	bouton.toggle_mode = true
	bouton.button_group = _groupe
	bouton.focus_mode = Control.FOCUS_NONE
	bouton.alignment = HORIZONTAL_ALIGNMENT_LEFT
	bouton.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	bouton.add_theme_font_size_override("font_size", TAILLE_OBJET)
	for etat in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
		bouton.add_theme_color_override(etat, Color(apparence["couleur"]))
	if apparence["icone"] != "" and ResourceLoader.exists(apparence["icone"]):
		bouton.icon = load(apparence["icone"])
		bouton.add_theme_constant_override("icon_max_width", TAILLE_ICONE)
	bouton.toggled.connect(func(_enfonce: bool) -> void: change.emit())
	boutons.append(bouton)
	return bouton
