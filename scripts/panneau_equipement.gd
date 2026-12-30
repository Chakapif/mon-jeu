extends HBoxContainer
## ======================================================================

## panneau_equipement.gd — Les 16 emplacements d'équipement, en deux colonnes
## ======================================================================

## Posé dans le profil par hud.gd quand le système "equipement_16" est allumé.
## Les emplacements, leur ordre et leur colonne viennent de
## data/emplacements.json. Au milieu : les textes que hud.gd range dans `textes`
## (nom, niveau, totaux), avec l'arme et le bouclier dessous.
## Clic droit sur une case occupée : enlever l'objet. Une case « verrou » (le bouclier,
## avec une arme à deux mains) est grisée, sous un cadenas, et ne répond pas.

signal retire(emplacement: String)
## Clic gauche sur un objet à part (la longue-vue) : s'en servir. Le clic droit aussi, par « retire ».
signal pris(cle: String)

const GrilleSac := preload("res://scripts/grille_sac.gd")
const LARGEUR_NOM := 148.0
const CADENAS := "res://assets/icones/interface/cadenas.svg"
const ENLEVER := "\nClic droit : enlever"
const GRIS := Color(0.72, 0.72, 0.76)  # le nom d'un emplacement vide

var textes := VBoxContainer.new()
var _colonnes := {}  # "gauche", "droite" ou "bas" -> VBoxContainer


func _init() -> void:
	name = "Equipement16"
	add_theme_constant_override("separation", 16)
	for colonne in ["gauche", "bas", "droite"]:
		_colonnes[colonne] = VBoxContainer.new()
		_colonnes[colonne].add_theme_constant_override("separation", 6)
	var milieu := VBoxContainer.new()
	milieu.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	textes.size_flags_vertical = Control.SIZE_EXPAND_FILL
	milieu.add_child(textes)
	milieu.add_child(_colonnes["bas"])
	add_child(_colonnes["gauche"])
	add_child(milieu)
	add_child(_colonnes["droite"])


## [param equipement] : emplacement -> {nom, icone, couleur, rarete, detail}. Un
## emplacement absent est vide : sa case montre son nom.
func afficher(equipement: Dictionary) -> void:
	for colonne in _colonnes.values():
		for ligne in colonne.get_children():
			colonne.remove_child(ligne)
			ligne.queue_free()
	for emplacement in Catalogue.lister_emplacements():
		_colonnes[emplacement["colonne"]].add_child(
			_ligne(emplacement, equipement.get(emplacement["id"], {})))
	for emplacement in Catalogue.lister_emplacements_a_part():
		_colonnes[emplacement["colonne"]].add_child(_ligne_a_part(emplacement, equipement.get(emplacement["id"], {})))


# L'icône encadrée et le nom à côté. À droite, l'icône est au bord, comme à gauche.
func _ligne(emplacement: Dictionary, objet: Dictionary) -> HBoxContainer:
	var ligne := HBoxContainer.new()
	ligne.name = String(emplacement["id"])
	ligne.add_theme_constant_override("separation", 8)
	var icone := GrilleSac.case_icone(objet)
	var nom := Label.new()
	nom.text = String(objet.get("nom", emplacement["nom"]))
	nom.custom_minimum_size.x = LARGEUR_NOM
	nom.size_flags_vertical = Control.SIZE_EXPAND_FILL
	nom.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	nom.add_theme_font_size_override("font_size", 14)
	# Un nom long tient sur deux lignes ; l'info-bulle le donne en entier.
	nom.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	nom.max_lines_visible = 2
	nom.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	if objet.is_empty():
		icone.tooltip_text = "%s : rien" % emplacement["nom"]
		nom.add_theme_color_override("font_color", GRIS)
	elif objet.get("verrou", false):
		icone.tooltip_text = "%s\n%s" % [objet["nom"], objet["detail"]]
		icone.self_modulate = Color(1.0, 1.0, 1.0, 0.3)
		icone.add_child(_cadenas())
		nom.add_theme_color_override("font_color", GRIS)
	else:
		icone.cle = String(objet.get("cle", ""))
		icone.tooltip_text = GrilleSac.infobulle("%s : %s" % [emplacement["nom"], objet["nom"]], objet) + ENLEVER
		icone.utilise.connect(retire.emit.bind(String(emplacement["id"])).unbind(1))
		nom.add_theme_color_override("font_color", icone.couleur)
		nom.add_theme_constant_override("outline_size", 4)
		nom.add_theme_color_override("font_outline_color", Color.BLACK)
	ligne.add_child(icone)
	ligne.add_child(nom)
	if emplacement["colonne"] == "droite":
		nom.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		ligne.move_child(icone, 1)
	return ligne


# La même ligne, et un clic gauche pour s'en servir.
func _ligne_a_part(emplacement: Dictionary, objet: Dictionary) -> HBoxContainer:
	var ligne := _ligne(emplacement, objet)
	var icone: Control = ligne.get_child(0)
	if objet.is_empty():
		icone.tooltip_text += "\nClic droit dessus dans le sac pour la mettre ici"
		return ligne
	icone.tooltip_text = icone.tooltip_text.trim_suffix(ENLEVER) + "\nClic : la prendre en main, ou la ranger"
	icone.gui_input.connect(func(evenement: InputEvent) -> void:
		var clic := evenement as InputEventMouseButton
		if clic != null and clic.button_index == MOUSE_BUTTON_LEFT and not clic.pressed and not icone.get_viewport().gui_is_dragging():
			pris.emit(String(objet.get("cle", ""))))
	return ligne


func _cadenas() -> TextureRect:
	var cadenas := TextureRect.new()
	cadenas.name = "Cadenas"
	cadenas.texture = load(CADENAS)
	cadenas.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	cadenas.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	cadenas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cadenas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 12)
	return cadenas
