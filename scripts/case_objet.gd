extends TextureRect
## Une case du sac, vide ou occupée : fond et bord toujours visibles (bord de la
## couleur de rareté si occupée), info-bulle au nom coloré, clic droit. Elle se
## glisse vers la barre d'objets ou vers une autre case (grille_sac.gd).

signal utilise(cle: String)
## Maj + clic droit, dans une grille qui protège (grille_sac.gd).
signal protection_demandee(cle: String)

const ThemeInterface := preload("res://scripts/theme_interface.gd")
const VoileRecharge := preload("res://scripts/voile_recharge.gd")
const ASPECT := &"CaseObjet"  # dans le thème de l'interface
const PALE := 0.35  # la case dont l'objet est au bout de la souris

var cle := ""
var couleur := Color.WHITE  # teinte l'icône et le bord (self_modulate)
var photo := false  # une vraie photo de l'objet : seul le bord prend la couleur
var dore := ""  # la couleur d'un second cadre, autour du premier (objet divin)
var grille: GridContainer  # grille_sac.gd, null pour une icône seule (profil)
var rang := -1             # sa place dans la grille
## Renvoie (secondes restantes, durée) avant de resservir ; vide : toujours prêt.
var recharge := Callable()
var _voile: VoileRecharge


func _ready() -> void:
	set_process(recharge.is_valid())
	if ThemeInterface.actif():
		_poser_le_fond()
	if dore != "":
		_poser_le_cadre()


# À part et non dans _draw : la couleur de rareté teinterait aussi le fond. Enfant
# interne : get_child() ne le voit pas.
func _poser_le_fond() -> void:
	var fond := Panel.new()
	fond.theme_type_variation = ASPECT
	fond.show_behind_parent = true
	fond.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(fond, false, Node.INTERNAL_MODE_FRONT)
	fond.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


# Un liseré et sa lueur, hors de la case : l'icône n'est pas recouverte. À part aussi, pour
# garder sa vraie couleur.
func _poser_le_cadre() -> void:
	var aspect := StyleBoxFlat.new()
	aspect.draw_center = false
	aspect.border_color = Color(dore)
	aspect.set_border_width_all(2)
	aspect.set_corner_radius_all(3)
	aspect.set_expand_margin_all(2.0)
	aspect.shadow_color = Color(Color(dore), 0.45)
	aspect.shadow_size = 5
	var cadre := Panel.new()
	cadre.name = "CadreDivin"
	cadre.add_theme_stylebox_override("panel", aspect)
	cadre.show_behind_parent = true
	cadre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(cadre, false, Node.INTERNAL_MODE_FRONT)
	cadre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


# Lue ici : la case suit son objet, même refaite pendant l'attente.
func _process(_delta: float) -> void:
	var attente: Vector2 = recharge.call()
	if _voile == null:
		if attente.x <= 0.0:
			return
		_voile = VoileRecharge.new(int(size.y * 0.36))
		add_child(_voile)
		move_child(_voile, 0)  # sous la quantité
	_voile.definir(attente.x, attente.y)


func _draw() -> void:
	var cadre := Rect2(Vector2.ZERO, size)
	draw_rect(cadre, get_theme_color(&"fond", ASPECT))
	draw_rect(cadre.grow(-1.0), get_theme_color(&"bord_vide", ASPECT) if texture == null else couleur if photo else Color.WHITE, false, 2.0)


func _gui_input(evenement: InputEvent) -> void:
	var clic := evenement as InputEventMouseButton
	if clic != null and clic.button_index == MOUSE_BUTTON_RIGHT and clic.pressed and cle != "":
		accept_event()
		if clic.shift_pressed and grille != null and grille.protege_avec_maj:
			protection_demandee.emit(cle)
		else:
			utilise.emit(cle)


func _get_drag_data(_position: Vector2) -> Variant:
	if cle == "":
		return null
	var apercu := TextureRect.new()
	apercu.texture = texture
	apercu.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	apercu.size = size
	apercu.modulate = Color.WHITE if photo else couleur
	set_drag_preview(apercu)
	modulate.a = PALE
	return grille.prise(rang, cle) if grille != null else {"objet": cle}


func _can_drop_data(_position: Vector2, donnees: Variant) -> bool:
	return grille != null and grille.peut_poser(donnees)


func _drop_data(_position: Vector2, donnees: Variant) -> void:
	grille.poser(donnees, rang)


func _notification(quoi: int) -> void:
	if quoi == NOTIFICATION_DRAG_END:
		modulate.a = 1.0


func _make_custom_tooltip(texte: String) -> Object:
	var etiquette := Label.new()
	etiquette.text = texte
	etiquette.add_theme_color_override("font_color", couleur)
	return etiquette
