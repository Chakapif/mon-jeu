extends VBoxContainer
## =============================================================================
## barre_ameliorations.gd — Les cartes du joueur, en haut à gauche
## =============================================================================
## Deux lignes : ses cartes de personnage, puis celles de classe. Une petite case par
## carte différente, avec son nombre à partir de deux et un point de sa plus belle
## couleur. Celles de classe qui marchent d'abord, puis les endormies, pâles ; quand
## la ligne est pleine, elles tiennent dans une seule case. L'info-bulle dit tout.
## Créée par main.gd.

const POSITION := Vector2(16, 100)  # sous les barres de vie
const GRANDE := 38.0
const PETITE := 30.0
const PAR_LIGNE_GRANDES := 7
const PAR_LIGNE_PETITES := 10       # pas plus large : la barre des boss commence là
const ECART := 4
const ENDORMIE := Color(1.0, 1.0, 1.0, 0.3)
const FOND := Color(0.08, 0.07, 0.1, 0.75)

var _titres: Array[Label] = []
var _grilles: Array[GridContainer] = []
var _dessous: Control   # ce qui se place sous la barre

@onready var _joueur: Node = get_node("/root/Joueur")


func _ready() -> void:
	name = "BarreAmeliorations"
	position = POSITION
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 2)
	for titre: String in ["Personnage", "Classe"]:
		_ajouter_une_ligne(titre)
	_joueur.ameliorations.change.connect(_actualiser)
	_joueur.style_change.connect(_actualiser)
	_actualiser()


func _ajouter_une_ligne(titre: String) -> void:
	var etiquette := Label.new()
	etiquette.text = titre
	etiquette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	etiquette.add_theme_font_size_override("font_size", 12)
	etiquette.add_theme_constant_override("outline_size", 4)
	etiquette.add_theme_color_override("font_outline_color", Color.BLACK)
	add_child(etiquette)
	_titres.append(etiquette)
	var grille := GridContainer.new()
	grille.mouse_filter = Control.MOUSE_FILTER_IGNORE
	grille.add_theme_constant_override("h_separation", ECART)
	grille.add_theme_constant_override("v_separation", ECART)
	add_child(grille)
	_grilles.append(grille)


## [param panneau] reste juste sous la barre, quelle que soit sa hauteur.
func pousser(panneau: Control) -> void:
	_dessous = panneau
	_placer_dessous()


## Les cases d'une ligne : 0 pour le personnage, 1 pour la classe.
func cases(ligne: int) -> Array:
	return _grilles[ligne].get_children()


func toutes_les_cases() -> Array:
	return cases(0) + cases(1)


func _actualiser() -> void:
	var cartes: Ameliorations = _joueur.ameliorations
	var definitions := cartes.acquises().map(Catalogue.obtenir_amelioration)
	var de_classe := definitions.filter(func(a: Dictionary) -> bool: return a["style"] != "")
	var eveillees := de_classe.filter(cartes.eveillee)
	var endormies := de_classe.filter(func(a: Dictionary) -> bool: return not cartes.eveillee(a))
	_remplir(0, definitions.filter(func(a: Dictionary) -> bool: return a["style"] == ""), [])
	_remplir(1, eveillees, endormies)
	reset_size()
	_placer_dessous()


func _remplir(ligne: int, eveillees: Array, endormies: Array) -> void:
	var grille := _grilles[ligne]
	for ancienne in grille.get_children():
		grille.remove_child(ancienne)
		ancienne.queue_free()
	var total := eveillees.size() + endormies.size()
	_titres[ligne].visible = total > 0
	grille.visible = total > 0
	var cote := GRANDE if total <= PAR_LIGNE_GRANDES else PETITE
	grille.columns = PAR_LIGNE_GRANDES if total <= PAR_LIGNE_GRANDES else PAR_LIGNE_PETITES
	for definition: Dictionary in eveillees:
		grille.add_child(_creer_case(definition, cote))
	if total > PAR_LIGNE_PETITES and endormies.size() > 1:
		grille.add_child(_creer_case_des_endormies(endormies, cote))
		return
	for definition: Dictionary in endormies:
		var case := _creer_case(definition, cote)
		case.modulate = ENDORMIE
		grille.add_child(case)


func _placer_dessous() -> void:
	if _dessous != null:
		_dessous.position.y = POSITION.y + (size.y + 8.0 if _titres[0].visible or _titres[1].visible else 0.0)


func _creer_case(definition: Dictionary, cote: float) -> Panel:
	var cartes: Ameliorations = _joueur.ameliorations
	var id: String = definition["id"]
	var case := _creer_cadre(id, cote, Ameliorations.couleur_de_la_sorte(definition), cartes.est_pleine(definition))
	case.tooltip_text = cartes.resume(id)
	var icone := TextureRect.new()
	icone.texture = load(definition["icone"])
	icone.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icone.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icone.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 5 if cote == GRANDE else 3)
	icone.mouse_filter = Control.MOUSE_FILTER_IGNORE
	case.add_child(icone)
	case.add_child(_creer_point(_plus_belle(cartes.couleurs_de(id)), cote))
	if cartes.nombre(id) > 1:
		_ecrire(case, "×%d" % cartes.nombre(id) if cote == GRANDE else str(cartes.nombre(id)), 15 if cote == GRANDE else 11)
	return case


func _creer_case_des_endormies(definitions: Array, cote: float) -> Panel:
	var case := _creer_cadre("endormies", cote, Color(0.6, 0.6, 0.6), false)
	case.modulate.a = 0.6
	case.tooltip_text = "Endormies :\n" + "\n".join(PackedStringArray(definitions.map(func(a: Dictionary) -> String:
		return "%s (%s)" % [a["nom"], Ameliorations.texte_style(a)])))
	_ecrire(case, "+%d" % definitions.size(), 14)
	return case


func _creer_cadre(nom: String, cote: float, bordure: Color, pleine: bool) -> Panel:
	var case := Panel.new()
	case.name = nom
	case.custom_minimum_size = Vector2.ONE * cote
	# "Pass" : l'info-bulle s'affiche, et un clic tourne quand même la caméra.
	case.mouse_filter = Control.MOUSE_FILTER_PASS
	var cadre := StyleBoxFlat.new()
	cadre.bg_color = FOND
	cadre.border_color = bordure.lightened(0.45) if pleine else bordure
	cadre.set_border_width_all(3 if pleine else 1)
	cadre.set_corner_radius_all(5)
	case.add_theme_stylebox_override("panel", cadre)
	return case


# La couleur de sa meilleure prise, en haut à gauche.
func _creer_point(couleur: Color, cote: float) -> Panel:
	var point := Panel.new()
	point.mouse_filter = Control.MOUSE_FILTER_IGNORE
	point.position = Vector2(3, 3)
	point.size = Vector2.ONE * (8.0 if cote == GRANDE else 6.0)
	var rond := StyleBoxFlat.new()
	rond.bg_color = couleur
	rond.set_corner_radius_all(4)
	point.add_theme_stylebox_override("panel", rond)
	return point


func _plus_belle(couleurs: Array) -> Color:
	var rang := 0
	for couleur: String in couleurs:
		rang = maxi(rang, Ameliorations.COULEURS.find(couleur))
	return Color(Catalogue.obtenir_rarete(Ameliorations.COULEURS[rang])["couleur"])


func _ecrire(case: Panel, texte: String, taille: int) -> void:
	var compte := Label.new()
	compte.text = texte
	compte.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	compte.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	compte.grow_vertical = Control.GROW_DIRECTION_BEGIN
	compte.mouse_filter = Control.MOUSE_FILTER_IGNORE
	compte.add_theme_font_size_override("font_size", taille)
	compte.add_theme_constant_override("outline_size", 5 if taille > 11 else 4)
	compte.add_theme_color_override("font_outline_color", Color.BLACK)
	case.add_child(compte)
