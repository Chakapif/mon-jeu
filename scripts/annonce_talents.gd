extends PanelContainer
## =============================================================================
## annonce_talents.gd — « 23 points de talents à placer, touche N »
## =============================================================================
## Une partie d'avant l'arbre de talents perd les sorts qui s'y apprennent : sans
## un mot, le joueur les croirait disparus. Une seule ligne ; les détails sont dans la
## fenêtre, sur le sort à reprendre (case_talent.gd).
## Il revient à chaque ouverture de la carte, DUREE secondes, tant qu'ils ne sont
## pas repris et qu'il reste des points (Talents.perdus) ; puis plus jamais.
## Créé par hud.gd, au-dessus de la barre de sorts. Il ne prend jamais la souris.

const DUREE := 30.0
const MARGE_BAS := 180.0  # au-dessus de « Clic droit : parler » (dialogue.tscn)
const TAILLE_TEXTE := 18

var texte := Label.new()
var _talents: RefCounted  # talents.gd
var _fenetre: Control     # l'arbre ouvert dit déjà tout
var _reste := DUREE
var _note := false


func _init(talents: RefCounted, fenetre: Control) -> void:
	_talents = talents
	_fenetre = fenetre
	name = "AnnonceTalents"
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fond := StyleBoxFlat.new()
	fond.bg_color = Color(0.08, 0.08, 0.1, 0.9)
	fond.border_color = Color("#e8c987")
	fond.set_border_width_all(1)
	fond.set_corner_radius_all(6)
	fond.set_content_margin_all(12)
	add_theme_stylebox_override("panel", fond)
	texte.name = "Texte"
	texte.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	texte.mouse_filter = Control.MOUSE_FILTER_IGNORE
	texte.add_theme_font_size_override("font_size", TAILLE_TEXTE)
	add_child(texte)
	set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BEGIN
	offset_top = -MARGE_BAS
	offset_bottom = -MARGE_BAS


func _ready() -> void:
	_talents.change.connect(rafraichir)
	_fenetre.visibility_changed.connect(rafraichir)
	rafraichir()


# Le temps ne compte pas sous l'écran « Chargement… », ni en pause.
func _process(delta: float) -> void:
	if visible and get_tree().get_first_node_in_group("prechauffage") == null:
		_reste -= delta
		if _reste <= 0.0:
			visible = false


func rafraichir() -> void:
	var perdus: Array = _talents.talents_perdus()
	visible = not perdus.is_empty() and _reste > 0.0 and not _fenetre.visible
	if not visible:
		return
	var points: int = _talents.points_restants()
	texte.text = "%d point%s à placer, touche N" % [points, "s de talents" if points > 1 else " de talent"]
	# Il rétrécit avec le texte, en restant posé au même endroit.
	offset_left = 0.0
	offset_right = 0.0
	offset_top = -MARGE_BAS
	offset_bottom = -MARGE_BAS
	if not _note:
		_note = true
		get_node("/root/Debug").noter("talents", "sorts à reprendre dans l'arbre : %s, %d à placer" % [
			", ".join(perdus.map(func(t: Dictionary) -> String: return t["debloque"])), points])
