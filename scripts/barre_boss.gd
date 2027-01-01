extends CanvasLayer
## Grande barre de vie du boss, sous le cadre de cible (qui finit à y = 90).
## Remplie par boss.gd et dragon_combat.gd ; visible seulement pendant le combat.
## À plusieurs, elles se rangent l'une sous l'autre dans l'ordre d'apparition. Un style
## d'interface aux lettres plus hautes les agrandit : la suivante descend d'autant.
##
## Système « petites_barres » (carte d'essai) : ceux que cite petites_barres.json n'ont plus
## cette grande barre, mais une petite, à droite du cadre de la cible, hors du combat. Son
## bord s'éclaire quand c'est lui la cible ; un clic dessus le prend pour cible.
##
## Système « barres_en_haut » (carte d'essai, grand siège, combat final ; il passe avant les
## petites barres) : une seule barre par boss, fine, collée en haut de l'écran au centre, le
## nom en petit dessus ; plusieurs boss : côte à côte sur la même ligne. Plus de barre au-dessus
## de son corps, ni dans le cadre de la cible quand c'est lui la cible (ses effets restent).
## Le cadre de la cible et les textes du groupe GROUPE_DESSOUS descendent sous la ligne.
## Tailles et place : barres_en_haut.json. Au journal : chaque barre montrée et retirée.
## Sous cette barre fine, ce qui agit sur le boss (étourdi, à découvert…) : une icône, son nom
## et les secondes qui restent. LigneEffets.montrer(barre, nom, icône, durée), voir ligne_effets.gd.

const GROUPE := &"barres_boss"
## Textes du haut de l'écran à garder sous les barres : les mettre dans ce groupe.
const GROUPE_DESSOUS := &"sous_les_barres_boss"
const HAUT := 96.0
const HAUTEUR := 48.0
const ECART := 4.0

const SYSTEME_PETITES := "petites_barres"
const REGLAGES_PETITES := "res://scripts/bdd/data/petites_barres.json"
const GROUPE_PETITES := &"petites_barres_boss"
const SYSTEME_HAUT := "barres_en_haut"
const REGLAGES_HAUT := "res://scripts/bdd/data/barres_en_haut.json"
## Sur le corps d'un boss dont la barre est en haut : barre_vie_ennemi.gd ne se montre plus.
const META_EN_HAUT := &"barre_en_haut"
const LigneEffets := preload("res://scripts/ligne_effets.gd")

static var _apparitions := 0
static var _reglages := {}
static var _reglages_haut := {}

var d_un_boss := true  ## faux pour la barre du château : ce n'est pas un combat de boss
var _rang := 0  # ordre d'apparition

var cadre: PanelContainer
var _nom: Label
var _barre: ProgressBar
var petite := false       ## une petite barre à droite de la cible
var _qui := Callable()    # () -> le nœud que l'on vise
var _part: Label          # « 78 % »
var _fond: StyleBoxFlat   # son bord s'éclaire
var en_haut := false      ## une barre fine sur la ligne du haut (barres_en_haut)
var _corps: Node3D        # le boss dont c'est la vie (en haut seulement)
var _effets: Control      # ce qui agit sur lui, sous la barre (en haut, dès le premier effet)


## Vrai si les barres de boss vont sur la ligne du haut, sur cette carte.
static func barres_en_haut() -> bool:
	return Catalogue.a_un_systeme(SYSTEME_HAUT) and Catalogue.systeme_actif(SYSTEME_HAUT)


static func reglages_haut() -> Dictionary:
	if _reglages_haut.is_empty():
		var lu: Variant = JSON.parse_string(FileAccess.get_file_as_string(REGLAGES_HAUT))
		_reglages_haut = lu if lu is Dictionary else {}
	return _reglages_haut


func _init() -> void:
	name = "BarreBoss"
	visible = false
	cadre = PanelContainer.new()
	cadre.set_anchors_preset(Control.PRESET_CENTER_TOP)
	cadre.offset_left = -320.0
	cadre.offset_right = 320.0
	cadre.offset_top = HAUT
	cadre.offset_bottom = HAUT + HAUTEUR
	cadre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var contenu := VBoxContainer.new()
	contenu.add_theme_constant_override("separation", 2)
	cadre.add_child(contenu)
	_nom = Label.new()
	_nom.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_nom.add_theme_font_size_override("font_size", 18)
	contenu.add_child(_nom)
	_barre = ProgressBar.new()
	_barre.custom_minimum_size = Vector2(0.0, 16.0)
	_barre.show_percentage = false
	_barre.theme_type_variation = &"BarreBoss"
	contenu.add_child(_barre)
	add_child(cadre)
	add_to_group(GROUPE)
	if barres_en_haut():
		_affiner()
	visibility_changed.connect(_sur_visibilite)
	cadre.minimum_size_changed.connect(func() -> void:
		if visible and is_inside_tree():
			_ranger())


## Une autre couleur que le rouge des boss : la barre du château.
func colorer(couleur: Color) -> void:
	var plein := StyleBoxFlat.new()
	plein.bg_color = couleur
	_barre.add_theme_stylebox_override("fill", plein)


# La barre fine du haut : le nom en petit au-dessus, sans cadre, un peu transparente.
func _affiner() -> void:
	en_haut = true
	process_mode = Node.PROCESS_MODE_ALWAYS  # son boss peut être mis en sommeil (loin du héros) : elle, non
	var r := reglages_haut()
	cadre.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	cadre.modulate.a = float(r.get("opacite", 0.8))
	(_nom.get_parent() as VBoxContainer).add_theme_constant_override("separation", 0)
	_nom.add_theme_font_size_override("font_size", int(r.get("texte_px", 11)))
	_nom.add_theme_constant_override("outline_size", 3)
	_nom.add_theme_color_override("font_outline_color", Color.BLACK)
	_nom.clip_text = true
	_barre.custom_minimum_size.y = float(r.get("hauteur_px", 10.0))


## La ligne d'effets sous la barre fine, pour LigneEffets.montrer ; null sans barre en haut.
## Créée au premier effet : une barre qui n'en reçoit jamais reste telle qu'elle était.
func ligne_effets() -> Control:
	if not en_haut or not LigneEffets.actif():
		return null
	if _effets == null:
		_effets = LigneEffets.new("boss")
		_nom.get_parent().add_child(_effets)
	_effets.porteur = _nom.text
	return _effets


## À appeler juste après la création. [param id] : celui de pnjs.json, ou « dragon_volant » ;
## [param qui] : () -> le nœud que le joueur peut viser. Sans effet si le système est éteint ou
## si ce boss garde sa grande barre.
func rapetisser(id: String, qui: Callable) -> void:
	if en_haut:
		_qui = qui  # sa barre est déjà fine, en haut : on garde seulement à qui elle est
		return
	if not Catalogue.systeme_actif(SYSTEME_PETITES):
		return
	if _reglages.is_empty():
		_reglages = JSON.parse_string(FileAccess.get_file_as_string(REGLAGES_PETITES))
	if not id in _reglages["qui"]:
		return
	petite = true
	_qui = qui
	add_to_group(GROUPE_PETITES)  # et toujours dans GROUPE : c'est un combat de boss (combats_dynamiques.gd)
	_fond = StyleBoxFlat.new()
	_fond.bg_color = Color(0.05, 0.04, 0.04, 0.7)
	_fond.set_border_width_all(1)
	_fond.border_color = Color(str(_reglages["bord"]))
	_fond.set_content_margin_all(2)
	cadre.add_theme_stylebox_override("panel", _fond)
	cadre.mouse_filter = Control.MOUSE_FILTER_STOP
	cadre.gui_input.connect(_sur_souris)
	# Le nom et la part de vie se lisent sur la barre elle-même.
	_nom.get_parent().remove_child(_nom)
	_barre.custom_minimum_size.y = float(_reglages["hauteur_px"]) - 4.0
	_barre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	(_barre.get_parent() as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	_part = Label.new()
	for texte: Label in [_nom, _part]:
		_barre.add_child(texte)
		texte.set_anchors_preset(Control.PRESET_FULL_RECT)
		texte.offset_left = 6.0
		texte.offset_right = -6.0
		texte.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		texte.add_theme_font_size_override("font_size", int(_reglages["texte_px"]))
		texte.add_theme_constant_override("outline_size", 4)
		texte.add_theme_color_override("font_outline_color", Color.BLACK)
		texte.clip_text = true
	_nom.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_nom.offset_right = -46.0
	_part.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT


# À droite du cadre de la cible, l'une sous l'autre, dans l'ordre d'apparition.
func _process(_delta: float) -> void:
	if en_haut and visible:
		_tenir_le_corps()
		_tenir_le_cadre_de_la_cible()
		return
	if not petite or not visible:
		return
	var ciblage := get_tree().get_first_node_in_group("ciblage")
	var demi := 130.0  # la demi-largeur du cadre de la cible, même caché
	if ciblage != null and ciblage._cadre.cadre.visible:
		demi = maxf(demi, ciblage._cadre.cadre.size.x / 2.0)
	var rang := 0
	for autre: CanvasLayer in get_tree().get_nodes_in_group(GROUPE_PETITES):
		rang += int(autre != self and autre.visible and autre._rang < _rang)
	var hauteur: float = _reglages["hauteur_px"]
	cadre.offset_left = demi + float(_reglages["a_droite_px"])
	cadre.offset_right = cadre.offset_left + float(_reglages["largeur_px"])
	cadre.offset_top = float(_reglages["haut_px"]) + rang * (hauteur + float(_reglages["ecart_px"]))
	cadre.offset_bottom = cadre.offset_top + hauteur
	var visee: bool = ciblage != null and _qui.is_valid() and ciblage.cible_actuelle() != null \
			and ciblage.cible_actuelle() == _qui.call()
	_fond.border_color = Color(str(_reglages["bord_vise" if visee else "bord"]))
	_fond.set_border_width_all(2 if visee else 1)
	_part.text = "%d %%" % ceili(100.0 * _barre.value / maxf(_barre.max_value, 1.0))


func _sur_souris(evenement: InputEvent) -> void:
	if not (evenement is InputEventMouseButton and evenement.pressed and evenement.button_index == MOUSE_BUTTON_LEFT):
		return
	cadre.accept_event()
	var ciblage := get_tree().get_first_node_in_group("ciblage")
	var lui: Variant = _qui.call() if _qui.is_valid() else null
	if ciblage != null and is_instance_valid(lui) and lui.est_vivant():
		ciblage.choisir(lui)
		get_node("/root/Debug").noter("cible", "%s, par sa petite barre" % _nom.text)


func _enter_tree() -> void:
	if en_haut and not get_viewport().size_changed.is_connected(_ranger):
		get_viewport().size_changed.connect(_ranger)
	_ranger()


func _exit_tree() -> void:
	if en_haut and visible:
		_lacher_le_corps("partie avec sa carte ou son combat")
	_ranger(self)


func _sur_visibilite() -> void:
	_apparitions += 1
	_rang = _apparitions
	if en_haut and is_inside_tree():
		if visible:
			_tenir_le_corps()
			get_node("/root/Debug").noter("barre", "barre de boss montrée en haut : %s (%d PV sur %d)" % [
				_nom.text, int(_barre.value), int(_barre.max_value)])
		else:
			if _effets != null:
				_effets.vider("sa barre se cache")
			_lacher_le_corps("son combat est fini")
	if is_inside_tree():
		_ranger()


# --- En haut : le corps du boss et le cadre de la cible -------------------------------

# Le boss dont c'est la vie : celui que donne rapetisser(), le parent (boss.gd), ou l'ennemi
# qui porte ce nom et cette vie. Sa barre au-dessus du corps se cache.
func _tenir_le_corps() -> void:
	if not is_instance_valid(_corps):
		_corps = _trouver_le_corps()
		if _corps == null:
			return
		get_node("/root/Debug").noter("barre", "barre au-dessus de %s cachée : sa vie est en haut" % _corps.name)
	_corps.set_meta(META_EN_HAUT, true)
	var vie := _corps.get_node_or_null("BarreVie") as Node3D
	if vie != null and vie.visible:
		vie.visible = false


func _trouver_le_corps() -> Node3D:
	var lui: Variant = _qui.call() if _qui.is_valid() else null
	if is_instance_valid(lui) and lui is Node3D:
		return lui
	if get_parent() is Node3D and get_parent().get("personnage") != null:
		return get_parent()
	for groupe: String in ["boss", "ennemis"]:
		for ennemi: Node in get_tree().get_nodes_in_group(groupe):
			var perso = ennemi.get("personnage")
			if ennemi is Node3D and perso != null and perso.obtenir_nom() == _nom.text:
				return ennemi
	return null


func _lacher_le_corps(pourquoi: String) -> void:
	get_node("/root/Debug").noter("barre", "barre de boss retirée du haut : %s, %s" % [_nom.text, pourquoi])
	if not is_instance_valid(_corps):
		return
	_corps.remove_meta(META_EN_HAUT)
	var vie := _corps.get_node_or_null("BarreVie") as Node3D
	var perso = _corps.get("personnage")
	if vie != null and perso != null:
		# Pas à combattre maintenant (ennemi.gd, epargner()) : sans barre rouge.
		vie.visible = perso.obtenir_pv() > 0 and str(_corps.get("epargne") if "epargne" in _corps else "") == ""
	_corps = null


# Visé, le boss n'a pas une seconde barre dans le cadre de la cible : son nom et sa vie s'y
# effacent, ses effets (malédiction…) restent.
func _tenir_le_cadre_de_la_cible() -> void:
	var cadre_cible := _cadre_cible()
	if cadre_cible == null:
		return
	var ciblage := get_tree().get_first_node_in_group("ciblage")
	var cible: Variant = ciblage.cible_actuelle() if ciblage != null else null
	var en_haut_aussi: bool = is_instance_valid(cible) and cible is Node and (cible as Node).has_meta(META_EN_HAUT)
	_effacer_dans_le_cadre(cadre_cible, en_haut_aussi)


static func _effacer_dans_le_cadre(cadre_cible: Node, effacer: bool) -> void:
	if cadre_cible.nom.visible == not effacer:
		return
	cadre_cible.nom.visible = not effacer
	cadre_cible.barre.visible = not effacer
	cadre_cible.cadre.self_modulate.a = 0.0 if effacer else 1.0


func _cadre_cible() -> Node:
	var ciblage := get_tree().get_first_node_in_group("ciblage")
	var cadre_cible: Variant = ciblage.get("_cadre") if ciblage != null else null
	return cadre_cible if is_instance_valid(cadre_cible) and cadre_cible is CanvasLayer and cadre_cible.is_node_ready() else null


# La ligne du haut : côte à côte, au centre, chacune un quart de la largeur au plus, toutes
# dans « ligne_part » ; puis le cadre de la cible et les textes du dessous, décalés d'autant.
func _ranger_en_haut(barres: Array) -> void:
	var r := reglages_haut()
	var largeur_ecran := get_viewport().get_visible_rect().size.x
	var ecart := float(r.get("ecart_px", 8.0))
	var n := barres.size()
	var largeur := minf(largeur_ecran * float(r.get("largeur_part", 0.25)),
		(largeur_ecran * float(r.get("ligne_part", 0.5)) - ecart * (n - 1)) / maxf(n, 1))
	var gauche := -(largeur * n + ecart * (n - 1)) / 2.0
	var haut := float(r.get("haut_px", 3.0))
	var bas := haut
	for i in n:
		var barre: CanvasLayer = barres[i]
		barre.cadre.offset_left = gauche + i * (largeur + ecart)
		barre.cadre.offset_right = barre.cadre.offset_left + largeur
		barre.cadre.offset_top = haut
		barre.cadre.offset_bottom = haut + barre.cadre.get_combined_minimum_size().y
		bas = maxf(bas, barre.cadre.offset_bottom)
	var dessous: Array = get_tree().get_nodes_in_group(GROUPE_DESSOUS)
	var cadre_cible := _cadre_cible()
	if cadre_cible != null:
		dessous.append(cadre_cible.get_node("Haut"))
		if n == 0:
			_effacer_dans_le_cadre(cadre_cible, false)
	# Tout ce qui est dessous descend du même pas : la ligne et sa marge, moins le haut du cadre.
	var descente := 0.0
	if n > 0:
		descente = maxf(0.0, bas + float(r.get("marge_px", 4.0)) - float(r.get("haut_du_cadre_px", 12.0)))
	for texte: Control in dessous:
		if not texte.has_meta("place_sans_ligne"):
			texte.set_meta("place_sans_ligne", Vector2(texte.offset_top, texte.offset_bottom))
		var place: Vector2 = texte.get_meta("place_sans_ligne")
		texte.offset_top = place.x + descente
		texte.offset_bottom = place.y + descente


# Range toutes les barres visibles, sauf "partie" qui quitte la carte, puis les
# textes qui se tiennent dessous.
func _ranger(partie: CanvasLayer = null) -> void:
	var barres := get_tree().get_nodes_in_group(GROUPE).filter(
		func(barre: CanvasLayer) -> bool: return barre.visible and barre != partie and not barre.petite)
	barres.sort_custom(func(a: CanvasLayer, b: CanvasLayer) -> bool: return a._rang < b._rang)
	if barres_en_haut():
		_ranger_en_haut(barres.filter(func(barre: CanvasLayer) -> bool: return barre.en_haut))
		return
	var haut := HAUT
	for barre: CanvasLayer in barres:
		var hauteur := maxf(HAUTEUR, barre.cadre.get_combined_minimum_size().y)
		barre.cadre.offset_top = haut
		barre.cadre.offset_bottom = haut + hauteur
		haut += hauteur + ECART
	for texte: Control in get_tree().get_nodes_in_group(GROUPE_DESSOUS):
		if not texte.has_meta("place_sans_barre"):
			texte.set_meta("place_sans_barre", texte.offset_top)
		var place: float = texte.get_meta("place_sans_barre")
		if not barres.is_empty():
			place = maxf(place, haut - texte.anchor_top * texte.get_parent_area_size().y)
		texte.offset_top = place


func definir(nom: String, pv_max: int) -> void:
	_nom.text = nom
	_nom.modulate = Color.WHITE
	_barre.max_value = pv_max
	_barre.value = pv_max


func actualiser(pv: int) -> void:
	_barre.value = pv


## Un texte de plus sur la ligne du nom, à droite : la barre garde sa taille.
func a_cote_du_nom(texte: Label) -> void:
	texte.add_theme_font_size_override("font_size", 18)
	texte.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	texte.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_nom.add_child(texte)
	texte.set_anchors_preset(Control.PRESET_FULL_RECT)


func enerver() -> void:
	if not petite:  # en petit, la couleur le dit
		_nom.text += " (furieux)"
	_nom.modulate = Color(1.0, 0.5, 0.3)


func valeur() -> int:
	return int(_barre.value)
