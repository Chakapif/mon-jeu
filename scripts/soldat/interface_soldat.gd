extends Control
## =============================================================================
## interface_soldat.gd — Le viseur du soldat, et ses cases à la place de celles des sorts
## =============================================================================
## Posée dans le HUD, sous les fenêtres. Elle ne fait que montrer soldat_du_futur.gd, et
## ne prend jamais la souris. Ses cases sont celles de la barre de sorts, copiées : même
## cadre, même voile de recharge. La barre du héros est cachée, pas changée.

const CLAIR := Color(0.93, 0.93, 0.88)
const TOUCHE_S := 0.14
const OR_S := 0.5
const ICONES := "res://assets/icones/capacites/"
const PALE := Color(1, 1, 1, 0.45)
## Touche, nom, icône.
const CASES := [["1", "Roulade", "dash.svg"], ["Clic", "Fusil", "fusil_soldat.svg"],
	["G", "Grenade", "grenade_soldat.svg"], ["3", "Avion", "avion_soldat.svg"]]

var _soldat: Node
var _hud: CanvasLayer
var _touche := 0.0   # la croix d'une balle qui a touché
var _tete := false
var _or := 0.0
var _barre: HBoxContainer
var _cases: Array[EmplacementSort] = []
var _montre: Array = []  # ce que chaque case dit déjà : [secondes, texte]


func _init(soldat: Node, hud: CanvasLayer) -> void:
	name = "InterfaceSoldat"
	_soldat = soldat
	_hud = hud
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = false


func _ready() -> void:
	_creer_les_cases()
	_soldat.leve.connect(_montrer.bind(true))
	_soldat.baisse.connect(_montrer.bind(false))
	_soldat.tire.connect(_sur_tir)
	_soldat.or_eclate.connect(func(_point: Vector3) -> void: _or = OR_S)
	set_process(false)


func _creer_les_cases() -> void:
	_barre = HBoxContainer.new()
	_barre.name = "BarreDuSoldat"
	_barre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_barre.add_theme_constant_override("separation", _hud.barre_sorts.get_theme_constant("separation"))
	add_child(_barre)
	for fiche: Array in CASES:
		var case := _hud.emplacements_sorts[0].duplicate() as EmplacementSort
		case.name = "Case" + fiche[1]
		case.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_barre.add_child(case)
		case.etiquette_numero.text = fiche[0]
		case.definir_sort({"nom": fiche[1], "icone": ICONES + fiche[2], "temps_recharge": 1.0, "temps_recharge_restant": 0.0})
		_cases.append(case)
		_montre.append([])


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
	_remplir_les_cases()
	_placer_la_barre()
	queue_redraw()


func _remplir_les_cases() -> void:
	var avion: Node = _soldat.avion
	if avion.en_vol:
		_dire(0, 0.0, 1.0, "", true)
		_dire(1, avion.avant_obus, avion.fiche["canon"]["entre_s"], "canon")
		_dire(2, 0.0, 1.0, "bombe" if avion.bombes > 0 else "larguée", avion.bombes == 0)
		_dire(3, 0.0, 1.0, "%d s" % ceili(avion.reste))
		return
	var fusil: Dictionary = _soldat.reglages["fusil"]
	var grenade: Dictionary = _soldat.reglages["grenade"]
	_dire(0, _soldat._combat.recharge_restante(_soldat.ROULADE), Catalogue.obtenir_capacite(_soldat.ROULADE)["delai_recharge"], "")
	_dire(1, _soldat.recharge, fusil["recharge_s"], "%d / %d" % [_soldat.balles, int(fusil["balles"])])
	# Le voile de la grenade ne tombe que s'il n'en reste aucune.
	_dire(2, _soldat.attente_de_grenade() * float(grenade["une_toutes_les_s"]) if _soldat.grenades == 0 else 0.0,
		grenade["une_toutes_les_s"], "× %d" % _soldat.grenades)
	_dire(3, avion.attente, avion.fiche["attente_s"], "" if avion.attente > 0.0 else "prêt")


# Une case n'est redite que si son texte ou son dixième de seconde a changé.
func _dire(rang: int, reste: float, duree: float, texte: String, pale := false) -> void:
	var dit := [snappedf(reste, 0.1), texte, pale]
	if _montre[rang] == dit:
		return
	_montre[rang] = dit
	var case := _cases[rang]
	case.sort_actuel["temps_recharge"] = duree
	case.definir_recharge(dit[0])
	case.etiquette_info.text = texte
	case.modulate = PALE if pale else Color.WHITE


# À la place de la barre de sorts ; comme elle, sans passer sur les boutons du bas.
func _placer_la_barre() -> void:
	var besoin := _barre.get_combined_minimum_size()
	var gauche := minf((size.x - besoin.x) / 2.0, _hud.barre_actions.position.x - _hud.MARGE_BARRE_SORTS - besoin.x)
	_barre.size = besoin
	_barre.position = Vector2(maxf(gauche, 0.0), _hud.barre_sorts.position.y + _hud.barre_sorts.size.y - besoin.y)


func _draw() -> void:
	var centre := size / 2.0
	if _soldat.avion.en_vol:
		draw_arc(centre, 34.0, 0.0, TAU, 64, Color(0, 0, 0, 0.6), 4.0, true)
		draw_arc(centre, 34.0, 0.0, TAU, 64, CLAIR, 1.6, true)
		for sens: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
			_trait(centre + sens * 34.0, centre + sens * 58.0, CLAIR, 1.6)
			_trait(centre + sens * 5.0, centre + sens * 12.0, CLAIR, 1.6)
		return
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
		draw_arc(centre, 24.0, -PI / 2.0, -PI / 2.0 + TAU * _soldat.part_de_recharge(), 48, CLAIR, 3.0, true)


# Cerné de noir : il se lit sur la neige comme dans la nuit.
func _trait(debut: Vector2, fin: Vector2, couleur: Color, large: float) -> void:
	draw_line(debut, fin, Color(0, 0, 0, 0.7), large + 2.0)
	draw_line(debut, fin, couleur, large)
