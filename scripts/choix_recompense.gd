extends "res://scripts/liste_par_emplacement.gd"
## =============================================================================
## choix_recompense.gd — Les objets au choix d'une quête, par emplacement
## =============================================================================
## Dans scenes/dialogue.tscn. Un clic choisit un objet, ou la somme d'argent
## proposée à la place ; la fenêtre de dialogue le donne avec « Prendre ».

## Un autre objet vient d'être choisi.
signal change

const Caracteristiques := preload("res://scripts/caracteristiques.gd")
const CHOISI := Color("#3d3522")
const BORD_CHOISI := Color("#e8c987")

var _groupe: ButtonGroup
var _argent := 0


## [param argent] : la somme proposée à la place d'un objet, 0 pour aucune. Elle se
## choisit comme un objet, avec la clé Butin.MONNAIE.
func proposer(cles: Array[String], argent: int) -> void:
	_groupe = ButtonGroup.new()
	_argent = argent
	titre_autres = "Ou de l'argent"
	_montres.clear()  # la même liste revient sans rien de choisi
	montrer(cles + [Butin.MONNAIE] if argent > 0 else cles)
	scroll_vertical = 0


## La clé de l'objet choisi, "" tant qu'il n'y en a pas.
func choisi() -> String:
	var bouton := _groupe.get_pressed_button() if _groupe != null else null
	return "" if bouton == null else str(bouton.get_meta("cle"))


func _texte(cle: String) -> String:
	if cle == Butin.MONNAIE:
		return "%s, à la place d'un objet" % Butin.texte_monnaie(_argent)
	# Tous sont au niveau du joueur : c'est l'info-bulle qui le dit, avec tous les effets.
	var effets: Array = _donnees.effets_courts(cle)
	var texte := _assembler(cle, effets)
	while effets.size() > 1 and _largeur(texte) > largeur_colonne:
		effets.pop_back()
		texte = _assembler(cle, effets)
	return texte


func _assembler(cle: String, effets: Array) -> String:
	return "%s — %s" % [Catalogue.obtenir_objet(cle)["nom"], ", ".join(effets)]


# Celle d'un bouton qui porterait ce texte, son icône comprise (voir ligne()).
func _largeur(texte: String) -> float:
	return get_theme_font("font", "Button").get_string_size(texte, HORIZONTAL_ALIGNMENT_LEFT, -1, TAILLE_OBJET).x \
		+ get_theme_stylebox("normal", "Button").get_minimum_size().x \
		+ get_theme_constant("h_separation", "Button") + TAILLE_ICONE


func _adapter(bouton: Button, cle: String) -> void:
	var bulle: Array = [bouton.tooltip_text]
	if Caracteristiques.actif() and cle != Butin.MONNAIE:
		bulle.append(Butin.nom(cle))
		bulle.append_array(_donnees.effets_de(cle))
	bouton.tooltip_text = "\n".join(bulle + [_donnees.comparaison(cle)]).strip_edges()
	bouton.toggle_mode = true
	bouton.button_group = _groupe
	# Le fond d'un bouton enfoncé est presque noir : il ne se voit pas sur la fenêtre.
	var style := bouton.get_theme_stylebox("pressed").duplicate() as StyleBoxFlat
	if style != null:
		style.bg_color = CHOISI
		style.border_color = BORD_CHOISI
		style.set_border_width_all(1)
		for etat in ["pressed", "hover_pressed"]:
			bouton.add_theme_stylebox_override(etat, style)
	bouton.toggled.connect(func(_enfonce: bool) -> void: change.emit())
