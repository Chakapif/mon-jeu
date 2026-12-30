extends Control
## =============================================================================
## interface_soldat.gd — Le viseur du soldat, et ses cases à la place de celles des sorts
## =============================================================================
## Posée dans le HUD, sous les fenêtres. Elle ne fait que montrer soldat_du_futur.gd, et
## ne prend jamais la souris. Ses cases sont celles de la barre de sorts, copiées : même
## cadre, même voile de recharge. La barre du héros est cachée, pas changée.

const CLAIR := Color(0.93, 0.93, 0.88)
const TOUCHE_S := 0.14
## La marque d'une balle à la tête reste plus longtemps, et plus grande.
const TETE_S := 0.45
## L'intérieur de la lunette : un rond clair, son ombre au bord, le noir du tube autour.
const LUNETTE := "shader_type canvas_item;
uniform float part = 0.0;
uniform float rayon = 0.46;
uniform float noir = 0.94;
uniform float large = 1.78;
void fragment() {
	float loin = length((UV - 0.5) * vec2(large, 1.0));
	float tube = smoothstep(rayon - 0.006, rayon + 0.002, loin) * noir;
	float ombre = smoothstep(rayon * 0.7, rayon, loin) * 0.6;
	COLOR = vec4(0.0, 0.0, 0.0, max(tube, ombre) * part);
}"
const OR_S := 0.5
const ICONES := "res://assets/icones/capacites/"
const PALE := Color(1, 1, 1, 0.45)
## Le viseur au-delà de la portée.
const GRIS_LOIN := Color(0.72, 0.72, 0.7, 0.9)
## Touche, nom, icône.
const CASES := [["1", "Roulade", "dash.svg"], ["Clic", "Fusil", "fusil_soldat.svg"],
	["G", "Grenade", "grenade_soldat.svg"], ["3", "Avion", "avion_soldat.svg"]]

var _soldat: Node
var _hud: CanvasLayer
var _touche := 0.0   # la croix d'une balle qui a touché
var _tete := false
var _or := 0.0
var _lunette: ColorRect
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
	_creer_la_lunette()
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


# Sous tout le reste du HUD : la vie et le chargeur se lisent sur le noir du tube.
func _creer_la_lunette() -> void:
	_lunette = ColorRect.new()
	_lunette.name = "LunetteDuSoldat"
	_lunette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lunette.set_anchors_preset(Control.PRESET_FULL_RECT)
	var matiere := ShaderMaterial.new()
	matiere.shader = Shader.new()
	matiere.shader.code = LUNETTE
	matiere.set_shader_parameter("rayon", _soldat.reglages["vue"]["lunette_rayon"])
	matiere.set_shader_parameter("noir", _soldat.reglages["vue"]["lunette_noir"])
	_lunette.material = matiere
	_lunette.visible = false
	var racine := get_parent()
	racine.add_child.call_deferred(_lunette)
	racine.move_child.call_deferred(_lunette, 0)


func _montrer(oui: bool) -> void:
	visible = oui
	if not oui:
		_lunette.visible = false
	set_process(oui)


func _sur_tir(_arrivee: Vector3, _normale: Vector3, touche: Node3D, tete: bool) -> void:
	if touche != null:
		if tete or not _tete or _touche <= 0.0:
			_touche = TETE_S if tete else TOUCHE_S
			_tete = tete


func _process(delta: float) -> void:
	_touche = maxf(_touche - delta, 0.0)
	_or = maxf(_or - delta, 0.0)
	_remplir_les_cases()
	_placer_la_barre()
	var part: float = smoothstep(0.6, 1.0, _soldat.part_visee) if not _soldat.avion.en_vol else 0.0
	_lunette.visible = part > 0.0
	if _lunette.visible:
		_lunette.material.set_shader_parameter("part", part)
		_lunette.material.set_shader_parameter("large", size.x / maxf(size.y, 1.0))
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


# Au milieu de la barre de sorts, plus large qu'elle : le HUD la tient loin des boutons.
func _placer_la_barre() -> void:
	var besoin := _barre.get_combined_minimum_size()
	var sorts: Rect2 = _hud.barre_sorts.get_rect()
	_barre.size = besoin
	_barre.position = Vector2(maxf(sorts.get_center().x - besoin.x / 2.0, 0.0), sorts.end.y - besoin.y)


func _draw() -> void:
	var centre := size / 2.0
	if _soldat.avion.en_vol:
		_dessiner_l_ecran_de_visee(centre)
		return
	var a_l_oeil: float = _soldat.part_visee
	# Hors de portée, tout pâlit ; vers le ciel, rien à mesurer.
	var loin: float = _soldat.au_viseur
	var trop_loin: bool = loin > _soldat.portee_du_tir()
	if a_l_oeil > 0.6:
		_dessiner_le_reticule(centre, trop_loin, loin)
	elif a_l_oeil == 0.0 and not _soldat.court():
		# L'ouverture dit où les balles peuvent aller.
		var champ: float = deg_to_rad(_soldat.vue.fov) / 2.0
		var ouvert: float = 4.0 + tan(deg_to_rad(_soldat.ecart_total())) / tan(champ) * size.y / 2.0
		var teinte := Color(CLAIR, PALE.a) if trop_loin else CLAIR
		for sens: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
			_trait(centre + sens * ouvert, centre + sens * (ouvert + 9.0), teinte, 2.0)
		if trop_loin and loin < INF:
			draw_arc(centre, 3.2, 0.0, TAU, 20, GRIS_LOIN, 1.5, true)
			_ecrire_la_distance(centre, loin)
	if _touche > 0.0:
		_dessiner_la_touche(centre)
	if _or > 0.0:
		var couleur := Color(str(Catalogue.reglages_controles()["annonces"]["parable"]))
		draw_arc(centre, lerpf(46.0, 20.0, _or / OR_S), 0.0, TAU, 48, Color(couleur, _or / OR_S), 3.0, true)
	if _soldat.recharge > 0.0:
		draw_arc(centre, 24.0, -PI / 2.0, -PI / 2.0 + TAU * _soldat.part_de_recharge(), 48, CLAIR, 3.0, true)


# Une croix blanche au corps ; à la tête, rouge, plus grande, et le mot dessous.
func _dessiner_la_touche(centre: Vector2) -> void:
	var fin := 21.0 if _tete else 13.0
	var couleur := Color(1.0, 0.22, 0.12) if _tete else Color.WHITE
	for sens: Vector2 in [Vector2(1, 1), Vector2(1, -1), Vector2(-1, 1), Vector2(-1, -1)]:
		_trait(centre + sens * 7.0, centre + sens * fin, couleur, 3.0 if _tete else 2.0)
	if _tete:
		var police := get_theme_default_font()
		var place := centre + Vector2(-60.0, 46.0)
		draw_string_outline(police, place, "Tête", HORIZONTAL_ALIGNMENT_CENTER, 120.0, 20, 6, Color(0, 0, 0, 0.85))
		draw_string(police, place, "Tête", HORIZONTAL_ALIGNMENT_CENTER, 120.0, 20, couleur)


# Le réticule de la lunette, au milieu exact de l'image : c'est là que part la balle.
# Trop loin, la croix pâlit et le point rouge devient un petit rond gris.
func _dessiner_le_reticule(centre: Vector2, trop_loin: bool, loin: float) -> void:
	var rayon: float = float(_soldat.reglages["vue"]["lunette_rayon"]) * size.y
	var encre := Color(0.02, 0.02, 0.02, 0.4 if trop_loin else 0.9)
	for sens: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		draw_line(centre + sens * 7.0, centre + sens * rayon * 0.5, encre, 1.4)
		draw_line(centre + sens * rayon * 0.5, centre + sens * rayon, encre, 4.0)
	if not trop_loin:
		draw_circle(centre, 2.2, Color(1.0, 0.12, 0.08), true, -1.0, true)
	elif loin < INF:
		draw_arc(centre, 3.2, 0.0, TAU, 20, GRIS_LOIN, 1.5, true)
		_ecrire_la_distance(centre, loin)


# Sous le viseur : combien de mètres jusqu'à ce qu'il montre.
func _ecrire_la_distance(centre: Vector2, loin: float) -> void:
	var police := get_theme_default_font()
	var place := centre + Vector2(-60.0, 34.0)
	var texte := "%d m" % roundi(loin)
	draw_string_outline(police, place, texte, HORIZONTAL_ALIGNMENT_CENTER, 120.0, 16, 5, Color(0, 0, 0, 0.8))
	draw_string(police, place, texte, HORIZONTAL_ALIGNMENT_CENTER, 120.0, 16, GRIS_LOIN)


# À bord : un écran de visée. Un cadre fin, des coins, un réticule, et deux nombres.
func _dessiner_l_ecran_de_visee(centre: Vector2) -> void:
	var avion: Node = _soldat.avion
	# Les bords s'assombrissent, comme sur un écran ; le milieu reste intact.
	var ombre := Color(0.0, 0.02, 0.01, 0.5)
	var rien := Color(0.0, 0.02, 0.01, 0.0)
	var large := size.y * 0.3
	for bord: Array in [[Vector2.ZERO, Vector2(size.x, 0), Vector2(size.x, large), Vector2(0, large)],
			[Vector2(0, size.y), size, size - Vector2(0, large), Vector2(0, size.y - large)],
			[Vector2.ZERO, Vector2(0, size.y), Vector2(large, size.y), Vector2(large, 0)],
			[Vector2(size.x, 0), size, size - Vector2(large, 0), Vector2(size.x - large, 0)]]:
		draw_polygon(PackedVector2Array(bord), PackedColorArray([ombre, ombre, rien, rien]))
	var cadre := Rect2(centre - Vector2(size.y * 0.52, size.y * 0.33), Vector2(size.y * 1.04, size.y * 0.66))
	for coin: Array in [[cadre.position, 1, 1], [Vector2(cadre.end.x, cadre.position.y), -1, 1],
			[Vector2(cadre.position.x, cadre.end.y), 1, -1], [cadre.end, -1, -1]]:
		_trait(coin[0], coin[0] + Vector2(34.0 * coin[1], 0), CLAIR, 1.4)
		_trait(coin[0], coin[0] + Vector2(0, 34.0 * coin[2]), CLAIR, 1.4)
	for sens: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		_trait(centre + sens * 16.0, centre + sens * 74.0, CLAIR, 1.4)
		var travers := sens.orthogonal() * 5.0
		for i in [32.0, 48.0]:
			_trait(centre + sens * i - travers, centre + sens * i + travers, CLAIR, 1.0)
	draw_circle(centre, 1.8, CLAIR, true, -1.0, true)
	var police := get_theme_default_font()
	var loin: float = _soldat.vue.global_position.distance_to(avion.point_vise())
	for texte: Array in [["%d m" % roundi(loin), cadre.position + Vector2(8.0, -8.0)],
			["× %s" % String.num(tan(deg_to_rad(avion.fiche["vue"]["champ"]) / 2.0) / tan(deg_to_rad(_soldat.vue.fov) / 2.0), 1).replace(".", ","),
				Vector2(cadre.end.x - 46.0, cadre.position.y - 8.0)]]:
		draw_string_outline(police, texte[1], texte[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 15, 4, Color(0, 0, 0, 0.8))
		draw_string(police, texte[1], texte[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 15, CLAIR)


# Cerné de noir : il se lit sur la neige comme dans la nuit.
func _trait(debut: Vector2, fin: Vector2, couleur: Color, large: float) -> void:
	draw_line(debut, fin, Color(0, 0, 0, 0.7), large + 2.0)
	draw_line(debut, fin, couleur, large)
