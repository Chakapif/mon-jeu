extends CanvasLayer
## =============================================================================
## ecran_tisseombre.gd — Ce que l'écran dit du Tisseombre
## =============================================================================
## Posé par tisseombre.gd, qu'il ne fait que lire. La mort ne doit jamais surprendre :
##   - la barre du Vide, grande, au-dessus des sorts, avec ses deux seuils d'alerte ;
##   - les bords de l'écran, qui se referment quand elle baisse ;
##   - la part de vie que prendrait Dernier mot, hachurée sur la barre de vie, et sa case
##     cernée de rouge quand il tuerait ;
##   - la case de la forme, cernée et marquée « Couper » dès qu'un appui sauve ;
##   - l'explication de L'Abandon, la première fois ;
##   - sa malédiction sur la cible choisie, sous sa barre de vie, avec le temps qui reste.
## Aucune couleur d'attaque ennemie : ni or, ni braise, ni violet bleu.

const Tisseombre := preload("res://scripts/tisseombre.gd")
const VoileRecharge := preload("res://scripts/voile_recharge.gd")
const CASE_EFFET := 28.0       # la case d'un effet, sous la barre de la cible
const LARGEUR := 460.0
const HAUTEUR := 26.0
const AU_DESSUS := 210.0      # du bas de l'écran : au-dessus des sorts et des objets
const LISIBLE_S := 14.0       # l'explication reste ce temps
const ENTRE_DEUX := 0.1       # la barre de mana du HUD n'est pas refaite à chaque image
const MOTIF := "tisseombre"   # pourquoi une case brille (emplacement_sort.gd)
const BORDS := "
shader_type canvas_item;
uniform vec3 couleur : source_color;
uniform float force = 0.0;
uniform float battement = 0.0;
void fragment() {
	vec2 vers_le_bord = abs(UV - 0.5) * 2.0;
	float bord = pow(max(vers_le_bord.x, vers_le_bord.y), mix(7.0, 2.6, force));
	float coeur = mix(1.0, 0.6 + 0.4 * sin(TIME * TAU * 1.6), battement);
	COLOR = vec4(couleur, bord * force * coeur * 0.85);
}"

var _regles: Node          # tisseombre.gd
var _hud: Node
var _barre: Control
var _vie: Control          # les hachures, sur la barre de vie
var _bords: ColorRect
var _matiere := ShaderMaterial.new()
var _couper: Label
var _explication: PanelContainer
var _explication_s := 0.0
var _depuis := 0.0
var _mortel := false       # Dernier mot tuerait
var _coupe := false        # la case « Couper » est cernée
var _teinte := false       # la barre de mana du HUD a pris la couleur du Vide
var _remplissage := StyleBoxFlat.new()
var _coeur: Color
var _plein: Color
var _bord: Color
var _rouge: Color
var _maudite: Control      # la case de la malédiction, sous la barre de la cible
var _voile: VoileRecharge
var _remontee := ""           # ce qui vient de remonter la barre, « +29 % trait »
var _remontee_s := 0.0        # et pour combien de temps encore
var _charges: Label           # « ×2 », « ×3 » : ses charges, dans la case de la malédiction
var _cible_maudite: Node3D


func _init() -> void:
	name = "Ecran"
	layer = 0  # sous le HUD : barres et sorts restent lisibles


func _ready() -> void:
	_regles = get_parent()
	_hud = _regles._hud
	var couleurs: Dictionary = Tisseombre.reglages()["couleurs"]
	_coeur = Color(str(couleurs["coeur"]))
	_plein = Color(str(couleurs["plein"]))
	_bord = Color(str(couleurs["bord"]))
	_rouge = Color(str(couleurs["mortel"]))
	_remplissage.bg_color = _plein
	_poser_les_bords()
	_poser_la_barre()
	_vie = Control.new()
	_vie.name = "PrixDuDernierMot"
	_vie.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vie.draw.connect(_dessiner_le_prix)
	_hud.barre_pv.add_child(_vie)
	_vie.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_hud.barre_pv.value_changed.connect(_sur_vie.unbind(1))
	_sur_vie.call_deferred()  # la barre des sorts se refait à la fin de l'image
	_regles.etat_change.connect(_sur_etat)
	_regles.a_expliquer.connect(_expliquer)
	_regles.remontee.connect(_sur_remontee)
	_sur_etat(_regles.etat)


func _exit_tree() -> void:
	for reste in [_vie, _couper, _maudite]:
		if is_instance_valid(reste):
			reste.queue_free()
	if is_instance_valid(_hud):
		for case in _hud.emplacements_sorts.size():
			_hud.faire_briller(case, false, MOTIF)


func _poser_les_bords() -> void:
	_bords = ColorRect.new()
	_bords.set_anchors_preset(Control.PRESET_FULL_RECT)
	_bords.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_matiere.shader = Shader.new()
	_matiere.shader.code = BORDS
	_matiere.set_shader_parameter("couleur", _coeur)
	_bords.material = _matiere
	add_child(_bords)


func _poser_la_barre() -> void:
	_barre = Control.new()
	_barre.name = "BarreDuVide"
	_barre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_barre.draw.connect(_dessiner_la_barre)
	add_child(_barre)
	_barre.anchor_left = 0.5
	_barre.anchor_right = 0.5
	_barre.anchor_top = 1.0
	_barre.anchor_bottom = 1.0
	_barre.offset_left = -LARGEUR / 2.0
	_barre.offset_right = LARGEUR / 2.0
	_barre.offset_top = -AU_DESSUS - HAUTEUR
	_barre.offset_bottom = -AU_DESSUS


func _case_de(id: String) -> int:
	return _regles._combat._barre().find(id)


func _en_abandon() -> bool:
	return _regles.etat == Tisseombre.Etat.ABANDON


func _seuils() -> Array:
	return Tisseombre.reglages()["abandon"]["alertes"]


# --- Sous la barre de la cible -----------------------------------------------------------

# La cible choisie, celle du cadre : sa malédiction, une case qui se vide en tournant.
func _montrer_la_malediction() -> void:
	var ciblage: Node = _regles._joueur.get_node_or_null("Ciblage")
	var cadre: Node = ciblage.get_node_or_null("CadreCible") if ciblage != null else null
	if cadre == null:
		return
	var cible: Node3D = ciblage.cible_actuelle()
	var reste: float = _regles.reste_de_malediction(cible) if cible != null else 0.0
	if reste <= 0.0 or cible != _cible_maudite:
		if is_instance_valid(_maudite):
			_maudite.queue_free()
			_regles._noter("cadre de la cible : malédiction retirée")
		_maudite = null
		_cible_maudite = null
	if reste <= 0.0:
		return
	if _maudite == null:
		_cible_maudite = cible
		_maudite = _case_d_effet(str(Catalogue.obtenir_capacite(Tisseombre.MALEDICTION)["icone"]))
		cadre.effets.add_child(_maudite)
		_regles._noter("cadre de la cible : malédiction montrée, %.1f s" % reste)
	var charges: int = _regles.charges_de_malediction(cible)
	var durees: Array = Tisseombre.reglages()["malediction"]["empile"]["durees_s"]
	_voile.definir(reste, float(durees[charges - 1]))
	var texte := "×%d" % charges if charges > 1 else ""
	if _charges.text != texte:
		_charges.text = texte
		_regles._noter("cadre de la cible : %d charge%s de malédiction" % [charges, "s" if charges > 1 else ""])


func _case_d_effet(icone: String) -> Control:
	var fond := ColorRect.new()
	fond.name = "Malediction"
	fond.color = Color(0.0, 0.0, 0.0, 0.5)
	fond.custom_minimum_size = Vector2(CASE_EFFET, CASE_EFFET)
	fond.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var image := TextureRect.new()
	image.texture = load(icone)
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 2)
	image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fond.add_child(image)
	_voile = VoileRecharge.new(12)
	fond.add_child(_voile)
	_charges = Label.new()
	_charges.name = "Charges"
	_charges.add_theme_font_size_override("font_size", 12)
	_charges.add_theme_color_override("font_outline_color", Color.BLACK)
	_charges.add_theme_constant_override("outline_size", 4)
	_charges.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_charges.position = Vector2(CASE_EFFET - 4.0, -6.0)
	_charges.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fond.add_child(_charges)
	return fond


# --- La barre du Vide -----------------------------------------------------------------

func _sur_etat(etat: int) -> void:
	var en_forme: bool = _regles.en_forme()
	_barre.visible = en_forme  # hors de la forme, rien : la mana ordinaire
	_bords.visible = en_forme
	_barre.queue_redraw()
	if not en_forme:
		_hud.rendre_la_mana()
		_teinte = false
	if _coupe:
		_montrer_la_coupe(false)


func _process(delta: float) -> void:
	if _explication_s > 0.0:
		_explication_s -= delta
		if _explication_s <= 0.0 or _en_abandon():
			_explication_s = 0.0
			_explication.queue_free()
	_montrer_la_malediction()
	if not _regles.en_forme():
		return
	_remontee_s = maxf(_remontee_s - delta, 0.0)
	_barre.queue_redraw()
	# Légers dans la forme, ils se referment pendant L'Abandon.
	_matiere.set_shader_parameter("force",
		lerpf(1.0, 0.45, _regles.reste) if _en_abandon() else lerpf(0.4, 0.2, _regles.reste))
	_matiere.set_shader_parameter("battement", 1.0 if _en_abandon() and _regles.reste <= _seuils()[0] else 0.0)
	if not _coupe and _regles.coupe_prete():
		_montrer_la_coupe(true)
	_depuis += delta
	if _depuis >= ENTRE_DEUX:
		_depuis = 0.0
		_hud.montrer_ressource(_regles.reste * 100.0, 100.0, "Vide : %d %%" % ceili(_regles.reste * 100.0), _plein)
		if not _teinte:  # l'image bleue du thème, teintée, resterait bleue : une couleur unie
			_teinte = true
			_hud.barre_mana.add_theme_stylebox_override("fill", _remplissage)


func _dessiner_la_barre() -> void:
	var taille := _barre.size
	_barre.draw_rect(Rect2(Vector2(-3.0, -3.0), taille + Vector2(6.0, 6.0)), Color(0.02, 0.01, 0.02, 0.85))
	if _regles.etat == Tisseombre.Etat.EPUISE:
		_ecrire("Épuisé", taille.y * 0.73, 16, _bord)
		return
	var reste: float = _regles.reste
	var teinte := _plein
	if _en_abandon() and reste <= _seuils()[0]:  # elle bat, deux fois plus vite sous le dernier seuil
		var allure := 0.02 if reste <= _seuils()[1] else 0.01
		teinte = _plein.lerp(_rouge, 0.55 + 0.45 * sin(Time.get_ticks_msec() * allure))
	_barre.draw_rect(Rect2(Vector2.ZERO, Vector2(taille.x * reste, taille.y)), teinte)
	_barre.draw_rect(Rect2(Vector2(taille.x * reste - 2.0, 0.0), Vector2(3.0, taille.y)), _bord)
	if _en_abandon():
		for part: float in _seuils():
			_barre.draw_line(Vector2(taille.x * part, 0.0), Vector2(taille.x * part, taille.y), Color(_bord, 0.6), 1.0)
	_ecrire("Barre figée" if _regles.figee else "Puissance +%d %%" % roundi((_regles.puissance() - 1.0) * 100.0),
		taille.y * 0.73, 16, Color.WHITE)
	# Forme d'une minute : à quelle vitesse elle fond, et ce qui vient de la remonter.
	if _regles.minute and not _regles.figee:
		var fond := "fond de %d %%/s" % roundi(_regles.fonte() * 100.0)
		_barre.draw_string(_police_barre(), Vector2(taille.x - 6.0 - _police_barre().get_string_size(fond, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x,
			taille.y * 0.73), fond, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(1.0, 1.0, 1.0, 0.85))
	if _regles.minute and _remontee_s > 0.0:
		_barre.draw_string(_police_barre(), Vector2(taille.x * minf(reste, 0.92) + 6.0, -6.0), _remontee,
			HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(_bord, minf(_remontee_s / 0.3, 1.0)))
	var tenue: float = _regles.part_tenue()
	if tenue > 0.0:
		_barre.draw_rect(Rect2(Vector2(0.0, -10.0), Vector2(taille.x * tenue, 4.0)), _rouge)
		_ecrire("Tiens pour t'abandonner", -16.0, 16, _bord)
	elif _regles.coupe_prete():
		_ecrire("Touche %d : couper, et garder au plus %d %% de ta vie" % [_case_de(Tisseombre.FORME) + 1, floori(reste * 100.0)],
			-14.0, 18, Color.WHITE)
	elif _en_abandon():
		_ecrire("L'Abandon", -14.0, 18, _bord)


func _police_barre() -> Font:
	return _barre.get_theme_default_font()


# Montré un instant au bout de la barre : ce qui l'a remontée, et de combien.
func _sur_remontee(quoi: String, part: float) -> void:
	var noms := {Tisseombre.TRAIT: "trait", Tisseombre.MALEDICTION: "malédiction", "morsure": "morsure", Tisseombre.DERNIER_MOT: "Dernier mot"}
	_remontee = "+%d %% %s" % [maxi(roundi(part * 100.0), 1), noms.get(quoi, quoi)]
	_remontee_s = 0.8


func _ecrire(texte: String, y: float, corps: int, couleur: Color) -> void:
	var police := _barre.get_theme_default_font()
	_barre.draw_string_outline(police, Vector2(0.0, y), texte, HORIZONTAL_ALIGNMENT_CENTER, LARGEUR, corps, 5, Color.BLACK)
	_barre.draw_string(police, Vector2(0.0, y), texte, HORIZONTAL_ALIGNMENT_CENTER, LARGEUR, corps, couleur)


# La case de la forme sauve : elle le dit.
func _montrer_la_coupe(oui: bool) -> void:
	_coupe = oui
	if is_instance_valid(_couper):
		_couper.queue_free()
	var case := _case_de(Tisseombre.FORME)
	if case < 0 or case >= _hud.emplacements_sorts.size():
		return
	_hud.faire_briller(case, oui, MOTIF, _bord)
	if not oui:
		return
	_couper = Label.new()
	_couper.text = "Couper"
	_couper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_couper.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_couper.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_couper.add_theme_font_size_override("font_size", 14)
	_couper.add_theme_constant_override("outline_size", 6)
	_couper.add_theme_color_override("font_outline_color", Color.BLACK)
	_hud.emplacements_sorts[case].add_child(_couper)
	_couper.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


# --- Le prix de Dernier mot ---------------------------------------------------------------

func _sur_vie() -> void:
	_vie.queue_redraw()
	var p: Personnage = _regles._donnees.personnage
	var mortel: bool = p.est_vivant() and p.obtenir_pv() <= _regles.prix_du_dernier_mot()
	if mortel != _mortel:
		_mortel = mortel
		_hud.faire_briller(_case_de(Tisseombre.DERNIER_MOT), mortel, MOTIF, _rouge)


func _dessiner_le_prix() -> void:
	var p: Personnage = _regles._donnees.personnage
	var par_point := _vie.size.x / maxi(p.obtenir_pv_max(), 1)
	var fin := p.obtenir_pv() * par_point
	var debut := maxf(fin - _regles.prix_du_dernier_mot() * par_point, 0.0)
	var teinte := _rouge if _mortel else _bord
	var x := debut + 3.0
	while x < fin:
		_vie.draw_line(Vector2(x, _vie.size.y - 1.0), Vector2(minf(x + 6.0, fin), 1.0), Color(teinte, 0.75), 2.0)
		x += 7.0
	_vie.draw_line(Vector2(debut, 0.0), Vector2(debut, _vie.size.y), teinte, 2.0)


# --- La première fois ------------------------------------------------------------------------

func _expliquer() -> void:
	var lignes: Array = Tisseombre.reglages()["explication"]
	var touche := str(_case_de(Tisseombre.FORME) + 1)
	_explication = PanelContainer.new()
	_explication.name = "Explication"
	_explication.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var cadre := StyleBoxFlat.new()
	cadre.bg_color = Color(_coeur, 0.94)
	cadre.border_color = _bord
	cadre.set_border_width_all(2)
	cadre.set_content_margin_all(18.0)
	_explication.add_theme_stylebox_override("panel", cadre)
	var colonne := VBoxContainer.new()
	_explication.add_child(colonne)
	for i in lignes.size():
		var ligne := Label.new()
		ligne.text = str(lignes[i]).replace("{touche}", touche)
		ligne.add_theme_font_size_override("font_size", 26 if i == 0 else 18)
		ligne.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		ligne.custom_minimum_size.x = 560.0
		colonne.add_child(ligne)
	add_child(_explication)
	_explication.anchor_left = 0.5
	_explication.anchor_right = 0.5
	_explication.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_explication.offset_top = 90.0
	_explication_s = LISIBLE_S
