extends Node
## =========================================================================
## barre_combat.gd — Toutes les actions du combat dans la barre
## =========================================================================
## Créé par combat_action.gd. Les cases numérotées viennent de la classe
## (hud.gd) ; celles de la défense (bouclier, blocage, esquive) sont ajoutées à
## leur droite avec leur vraie touche. Chaque case se lit sans texte :
##   prête           icône claire, cadre doré, bref éclat quand elle le devient
##   en recharge     voile sombre qui se retire, compte à rebours
##   coup puissant   un cran par coup d'épée qui touche
##   contre possible la case du coup puissant clignote en jaune
## La barre bleue montre le souffle.

const LARGEUR_SEPARATION := 14.0
const VOILE := Color(0.02, 0.03, 0.08, 0.8)
const DORE := Color(1.0, 0.8, 0.3)
const TERNE := Color(0.25, 0.25, 0.3)
const ECLAIRE := Color(1.7, 1.4, 0.5)
const ACTIF := Color(0.6, 1.1, 1.8)
## En dessous, le compte à rebours clignoterait sans être lu (s).
const COMPTE_MINIMUM := 1.5
## Action -> [touche, précision, explication]
const DEFENSES := {
	"coup_bouclier": ["R", "bref", "Repousse, interrompt et étourdit"],
	"blocage": ["R", "tenu", "Arrête tout ce qui vient de devant, plus lent"],
	"esquive": ["Maj", "", "Invulnérable un instant, coûte du souffle"],
}

## Identifiant de l'action -> EmplacementSort.
var cases := {}

var _combat: Node
var _hud: CanvasLayer
var _habits := {}  # id -> {"voile", "compte", "cadre"}
var _contre := false
var _temps := 0.0


func configurer(combat: Node, hud: CanvasLayer) -> void:
	name = "BarreCombat"
	_combat = combat
	_hud = hud
	var barre: Array = get_node("/root/Joueur").personnage.sorts.obtenir_barre()
	for i in mini(barre.size(), hud.emplacements_sorts.size()):
		if barre[i] != "":
			cases[barre[i]] = hud.emplacements_sorts[i]
	var separation := Control.new()
	separation.name = "Separation"
	separation.custom_minimum_size.x = LARGEUR_SEPARATION
	hud.barre_sorts.add_child(separation)
	for id in DEFENSES:
		_ajouter_une_case(id)
	for id in cases:
		_habiller(id)
	hud.replacer_barre_sorts()

	combat.recharge_action_change.connect(_sur_recharge)
	combat.action_prete.connect(_sur_action_prete)
	combat.souffle_change.connect(_sur_souffle_change)
	combat.charge_change.connect(_sur_charge_change)
	combat.esquive_refusee.connect(_sur_esquive_refusee)
	combat.blocage_change.connect(func(actif: bool) -> void:
		cases["blocage"].modulate = ACTIF if actif else Color.WHITE)
	combat.contre_possible_change.connect(func(possible: bool) -> void:
		_contre = possible
		if not possible:
			cases["coup_puissant"].modulate = Color.WHITE)
	_sur_souffle_change(combat.souffle, combat.souffle, true)
	combat.annoncer_la_charge()


func _process(delta: float) -> void:
	_temps += delta
	if _contre:
		cases["coup_puissant"].modulate = Color.WHITE.lerp(ECLAIRE, 0.5 + 0.5 * sin(_temps * 22.0))


func _ajouter_une_case(id: String) -> void:
	var capacite := Catalogue.obtenir_capacite(id)
	var case: EmplacementSort = _hud.emplacements_sorts[0].duplicate()
	case.name = "Case_" + id
	_hud.barre_sorts.add_child(case)
	case.definir_sort({"nom": capacite["nom"], "icone": capacite["icone"]})
	case.tooltip_text = "%s\n%s" % [capacite["nom"], DEFENSES[id][2]]
	case.etiquette_numero.text = DEFENSES[id][0]
	case.etiquette_info.text = DEFENSES[id][1]
	match id:
		"blocage":
			case.button_down.connect(_combat.tenir_le_blocage.bind(true))
			case.button_up.connect(_combat.tenir_le_blocage.bind(false))
		"esquive":
			case.pressed.connect(_combat.esquiver)
		_:
			case.pressed.connect(_combat.lancer.bind(id))
	cases[id] = case


func _habiller(id: String) -> void:
	var case: EmplacementSort = cases[id]
	if not DEFENSES.has(id):
		case.etiquette_info.visible = false  # le compte à rebours suffit
	var voile := ColorRect.new()
	voile.name = "Voile"
	voile.color = VOILE
	voile.mouse_filter = Control.MOUSE_FILTER_IGNORE
	voile.set_anchors_preset(Control.PRESET_FULL_RECT)
	voile.anchor_bottom = 0.0
	case.add_child(voile)
	var compte := Label.new()
	compte.name = "Compte"
	compte.add_theme_font_size_override("font_size", 26)
	compte.add_theme_constant_override("outline_size", 7)
	compte.add_theme_color_override("font_outline_color", Color.BLACK)
	compte.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	compte.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	compte.mouse_filter = Control.MOUSE_FILTER_IGNORE
	case.add_child(compte)
	compte.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var cadre := Panel.new()
	cadre.name = "Cadre"
	cadre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.draw_center = false
	style.set_border_width_all(3)
	style.set_corner_radius_all(4)
	style.border_color = DORE
	cadre.add_theme_stylebox_override("panel", style)
	case.add_child(cadre)
	cadre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_habits[id] = {"voile": voile, "compte": compte, "style": style}


func _sur_recharge(id: String, restant: float, totale: float) -> void:
	if not _habits.has(id) or id == "coup_puissant":
		return  # le coup puissant se charge en frappant, pas avec le temps
	var habit: Dictionary = _habits[id]
	habit["voile"].anchor_bottom = clampf(restant / maxf(totale, 0.01), 0.0, 1.0)
	habit["compte"].text = str(ceili(restant)) if restant > 0.0 and totale >= COMPTE_MINIMUM else ""
	_montrer_prete(id, restant <= 0.0)


# Des crans en bas de la case, que chaque coup d'épée allume.
func _sur_charge_change(charge: int, totale: int) -> void:
	var case: EmplacementSort = cases["coup_puissant"]
	var crans := case.get_node_or_null("Crans") as HBoxContainer
	if crans == null:
		crans = HBoxContainer.new()
		crans.name = "Crans"
		crans.mouse_filter = Control.MOUSE_FILTER_IGNORE
		crans.add_theme_constant_override("separation", 3)
		case.add_child(crans)
		crans.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
		crans.offset_left = 7.0
		crans.offset_right = -7.0
		crans.offset_top = -13.0
		crans.offset_bottom = -6.0
	while crans.get_child_count() < totale:
		var cran := ColorRect.new()
		cran.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cran.mouse_filter = Control.MOUSE_FILTER_IGNORE
		crans.add_child(cran)
	for i in crans.get_child_count():
		crans.get_child(i).visible = i < totale
		crans.get_child(i).color = DORE if i < charge else Color(0.1, 0.1, 0.14, 0.9)
	_montrer_prete("coup_puissant", charge >= totale)


func _montrer_prete(id: String, prete: bool) -> void:
	_habits[id]["style"].border_color = DORE if prete else TERNE
	cases[id].image_icone.modulate = Color.WHITE if prete else Color(1, 1, 1, 0.35)


## La case jaillit quand l'action revient. Le coup puissant s'entend aussi : c'est
## lui qu'on guette.
func _sur_action_prete(id: String) -> void:
	if not cases.has(id):
		return
	var important := id == "coup_puissant"
	var case: EmplacementSort = cases[id]
	case.pivot_offset = case.size / 2.0
	case.scale = Vector2.ONE * (1.35 if important else 1.12)
	case.self_modulate = Color(3.0, 2.6, 1.4) if important else Color(1.8, 1.7, 1.4)
	var fondu := case.create_tween().set_parallel()
	fondu.tween_property(case, "scale", Vector2.ONE, 0.3).set_ease(Tween.EASE_OUT)
	fondu.tween_property(case, "self_modulate", Color.WHITE, 0.5)
	if important:
		get_node("/root/Sons").jouer("capacite_prete")


func _sur_souffle_change(souffle: float, maximum: float, assez: bool) -> void:
	_hud.montrer_souffle(souffle, maximum, assez)
	_montrer_prete("esquive", assez)


func _sur_esquive_refusee() -> void:
	var barre: ProgressBar = _hud.barre_mana
	barre.self_modulate = Color(2.5, 0.5, 0.4)
	barre.create_tween().tween_property(barre, "self_modulate", Color.WHITE, 0.4)
