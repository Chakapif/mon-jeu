extends PanelContainer
## =============================================================================
## carte_equipement.gd — Un emplacement de la fenêtre d'équipement
## =============================================================================
## L'image de l'objet à la couleur de sa rareté, sa place, son nom et ce qu'il donne,
## tout écrit : rien à survoler. Vide, la case est en pointillés et c'est écrit.
## Sa hauteur suit son texte.

const LARGEUR := 264.0
const MARGE := 12
const CASE := 62.0
const ECART := 10
const TAILLE_NOM := 23
const TAILLE_NOM_LONG := 19  # un nom trop long passe sur deux lignes
const TAILLE_EFFETS := 17
const GRIS := Color(0.62, 0.58, 0.5)

var couleur := GRIS
var vide := true
var _image: Texture2D
var _case := Control.new()
var _nom := Label.new()
var _effets := Label.new()


func _init(titre: String) -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	custom_minimum_size.x = LARGEUR
	var marges := MarginContainer.new()
	for cote in ["left", "top", "right", "bottom"]:
		marges.add_theme_constant_override("margin_" + cote, MARGE - 6)  # le cadre en a déjà 6
	var lignes := VBoxContainer.new()
	lignes.add_theme_constant_override("separation", 5)
	var tete := HBoxContainer.new()
	tete.add_theme_constant_override("separation", ECART)
	var noms := VBoxContainer.new()
	noms.add_theme_constant_override("separation", -2)
	noms.alignment = BoxContainer.ALIGNMENT_CENTER
	noms.size_flags_horizontal = SIZE_EXPAND_FILL

	_case.custom_minimum_size = Vector2(CASE, CASE)
	_case.size_flags_vertical = SIZE_SHRINK_BEGIN
	_case.texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_case.draw.connect(_dessiner_la_case)
	var place := Label.new()
	place.text = titre
	place.theme_type_variation = &"Titre"
	place.add_theme_font_size_override("font_size", 16)
	place.add_theme_color_override("font_color", Color(0.851, 0.722, 0.467))
	_nom.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_nom.add_theme_constant_override("line_spacing", -5)
	_effets.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_effets.add_theme_font_size_override("font_size", TAILLE_EFFETS)
	_effets.add_theme_constant_override("line_spacing", -4)
	_effets.custom_minimum_size.x = LARGEUR - 2.0 * MARGE
	for noeud: Control in [marges, lignes, tete, noms, _case, place, _nom, _effets]:
		noeud.mouse_filter = MOUSE_FILTER_IGNORE

	add_child(marges)
	marges.add_child(lignes)
	lignes.add_child(tete)
	tete.add_child(_case)
	tete.add_child(noms)
	noms.add_child(place)
	noms.add_child(_nom)
	lignes.add_child(_effets)


## [param objet] : comme dans le profil (nom, icone, couleur), {} si l'emplacement est vide.
func afficher(objet: Dictionary, effets: Array) -> void:
	vide = not objet.has("couleur")  # une main prise par l'arme n'en a pas non plus
	couleur = GRIS if vide else Color(str(objet["couleur"]))
	var chemin := str(objet.get("icone", ""))
	_image = load(chemin) as Texture2D if chemin != "" and ResourceLoader.exists(chemin) else null
	_nom.text = str(objet.get("nom", "Vide"))
	var police := _nom.get_theme_font("font")
	var place := LARGEUR - 2.0 * MARGE - CASE - ECART
	var tient := police.get_string_size(_nom.text, HORIZONTAL_ALIGNMENT_LEFT, -1, TAILLE_NOM).x <= place
	_nom.add_theme_font_size_override("font_size", TAILLE_NOM if tient else TAILLE_NOM_LONG)
	_nom.add_theme_color_override("font_color", couleur)
	_effets.text = "\n".join(PackedStringArray(effets))
	_effets.modulate.a = 0.7 if vide else 1.0
	_case.queue_redraw()


func _dessiner_la_case() -> void:
	var cadre := Rect2(Vector2.ZERO, _case.size)
	_case.draw_style_box(get_theme_stylebox("panel", "CaseObjet"), cadre)
	if _image != null:
		_case.draw_texture_rect(_image, cadre.grow(-5.0), false, Color(couleur, 0.28) if vide else couleur)
	if not vide:
		_case.draw_rect(cadre.grow(-1.5), couleur, false, 3.0)
		return
	var coins := [cadre.position, Vector2(cadre.end.x, cadre.position.y), cadre.end, Vector2(cadre.position.x, cadre.end.y)]
	for i in 4:
		_case.draw_dashed_line(coins[i], coins[(i + 1) % 4], Color(couleur, 0.8), 2.0, 6.0)
