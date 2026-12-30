extends Control
## =============================================================================
## interface_soldat.gd — Le viseur du soldat, et sa barre à la place de celle des sorts
## =============================================================================
## Posée dans le HUD, sous les fenêtres. Elle ne fait que montrer soldat_du_futur.gd, et
## ne prend jamais la souris. La barre du héros est cachée, pas changée.

const CASE := Vector2(96.0, 60.0)
const ESPACE := 6.0
const CLAIR := Color(0.93, 0.93, 0.88)
const SOURD := Color(0.62, 0.62, 0.57)
const TOUCHE_S := 0.14
const OR_S := 0.5

var _soldat: Node
var _hud: CanvasLayer
var _touche := 0.0   # la croix d'une balle qui a touché
var _tete := false
var _or := 0.0
var _duree_recharge := 2.0
var _fond := StyleBoxFlat.new()


func _init(soldat: Node, hud: CanvasLayer) -> void:
	name = "InterfaceSoldat"
	_soldat = soldat
	_hud = hud
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = false
	_fond.bg_color = Color(0.06, 0.065, 0.055, 0.82)
	_fond.border_color = Color(0.38, 0.4, 0.31)
	_fond.set_border_width_all(1)
	_fond.set_corner_radius_all(3)


func _ready() -> void:
	_soldat.leve.connect(_montrer.bind(true))
	_soldat.baisse.connect(_montrer.bind(false))
	_soldat.tire.connect(_sur_tir)
	_soldat.or_eclate.connect(func(_point: Vector3) -> void: _or = OR_S)
	_soldat.recharge_commencee.connect(func(duree: float) -> void: _duree_recharge = duree)
	set_process(false)


func _montrer(oui: bool) -> void:
	visible = oui
	set_process(oui)


func _sur_tir(_arrivee: Vector3, _normale: Vector3, touche: Node3D, tete: bool) -> void:
	if touche != null:
		_touche = TOUCHE_S
		_tete = tete


func _process(delta: float) -> void:
	_touche = maxf(_touche - delta, 0.0)
	_or = maxf(_or - delta, 0.0)
	queue_redraw()


func _draw() -> void:
	_dessiner_le_viseur(size / 2.0)
	_dessiner_la_barre()


func _dessiner_le_viseur(centre: Vector2) -> void:
	var a_l_oeil: float = _soldat.part_visee
	if a_l_oeil > 0.9:
		draw_circle(centre, 2.6, Color(1.0, 0.12, 0.08), true, -1.0, true)
	elif not _soldat.court():
		# L'ouverture dit où les balles peuvent aller.
		var champ: float = deg_to_rad(_soldat.vue.fov) / 2.0
		var ouvert: float = 4.0 + tan(deg_to_rad(_soldat.ecart_total())) / tan(champ) * size.y / 2.0
		for sens: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
			_trait(centre + sens * ouvert, centre + sens * (ouvert + 9.0), CLAIR, 2.0)
	if _touche > 0.0:
		var couleur := Color(1.0, 0.25, 0.15) if _tete else Color.WHITE
		for sens: Vector2 in [Vector2(1, 1), Vector2(1, -1), Vector2(-1, 1), Vector2(-1, -1)]:
			_trait(centre + sens * 7.0, centre + sens * 13.0, couleur, 2.0)
	if _or > 0.0:
		var couleur := Color(str(Catalogue.reglages_controles()["annonces"]["parable"]))
		draw_arc(centre, lerpf(46.0, 20.0, _or / OR_S), 0.0, TAU, 48, Color(couleur, _or / OR_S), 3.0, true)
	if _soldat.recharge > 0.0:
		draw_arc(centre, 24.0, -PI / 2.0, -PI / 2.0 + TAU * (1.0 - _soldat.recharge / _duree_recharge), 48, CLAIR, 3.0, true)


# Cerné de noir : il se lit sur la neige comme dans la nuit.
func _trait(debut: Vector2, fin: Vector2, couleur: Color, large: float) -> void:
	draw_line(debut, fin, Color(0, 0, 0, 0.7), large + 2.0)
	draw_line(debut, fin, couleur, large)


func _dessiner_la_barre() -> void:
	var roulade: float = _soldat._combat.recharge_restante(_soldat.ROULADE)
	var attente: float = Catalogue.obtenir_capacite(_soldat.ROULADE).get("delai_recharge", 1.0)
	var fusil := "recharge" if _soldat.recharge > 0.0 else "%d / %d" % [_soldat.balles, int(_soldat.reglages["fusil"]["balles"])]
	var cases := [
		["1", "Roulade", "%.1f s" % roulade if roulade > 0.0 else "prête", roulade / attente],
		["Clic", "Fusil", fusil, _soldat.recharge / _duree_recharge],
		["G", "Grenade", "× %d" % _soldat.grenades, _soldat.attente_de_grenade()],
		["3", "Avion", "à venir", 1.0],
	]
	var large: float = cases.size() * CASE.x + (cases.size() - 1) * ESPACE
	var barre: Rect2 = _hud.barre_sorts.get_rect()
	# Au milieu, sauf si les boutons du bas (Journal, Sac…) sont trop près : comme la barre de sorts.
	var gauche := minf((size.x - large) / 2.0, _hud.barre_actions.position.x - _hud.MARGE_BARRE_SORTS - large)
	var coin := Vector2(maxf(gauche, 0.0), barre.end.y - CASE.y)
	var police := get_theme_default_font()
	for i in cases.size():
		var cadre := Rect2(coin + Vector2(i * (CASE.x + ESPACE), 0.0), CASE)
		draw_style_box(_fond, cadre)
		var part := clampf(cases[i][3], 0.0, 1.0)
		if part > 0.0:
			draw_rect(Rect2(cadre.position + Vector2(1.0, 1.0), Vector2(cadre.size.x - 2.0, (cadre.size.y - 2.0) * part)), Color(0, 0, 0, 0.45))
		var a_venir: bool = cases[i][1] == "Avion"
		_ecrire(police, cases[i][0], cadre.position + Vector2(6.0, 15.0), 12, SOURD)
		_ecrire(police, cases[i][1], cadre.position + Vector2(6.0, 33.0), 15, SOURD if a_venir else CLAIR)
		_ecrire(police, cases[i][2], cadre.position + Vector2(6.0, 51.0), 14, SOURD if a_venir else CLAIR)


func _ecrire(police: Font, texte: String, ou: Vector2, taille: int, couleur: Color) -> void:
	draw_string_outline(police, ou, texte, HORIZONTAL_ALIGNMENT_LEFT, CASE.x - 10.0, taille, 4, Color.BLACK)
	draw_string(police, ou, texte, HORIZONTAL_ALIGNMENT_LEFT, CASE.x - 10.0, taille, couleur)
