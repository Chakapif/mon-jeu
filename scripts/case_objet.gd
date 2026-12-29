extends TextureRect
## Une case du sac, vide ou occupée : fond et bord toujours visibles (bord de la
## couleur de rareté si occupée), info-bulle au nom coloré, clic droit. Elle se
## glisse vers la barre d'objets ou vers une autre case (grille_sac.gd).

signal utilise(cle: String)
## Maj + clic droit, dans une grille qui protège (grille_sac.gd).
signal protection_demandee(cle: String)

const VoileRecharge := preload("res://scripts/voile_recharge.gd")
const FOND := Color(1.0, 1.0, 1.0, 0.07)
const BORD_VIDE := Color(0.62, 0.62, 0.66)
const PALE := 0.35  # la case dont l'objet est au bout de la souris

var cle := ""
var couleur := Color.WHITE  # teinte l'icône et le bord (self_modulate)
var grille: GridContainer  # grille_sac.gd, null pour une icône seule (profil)
var rang := -1             # sa place dans la grille
## Renvoie (secondes restantes, durée) avant de resservir ; vide : toujours prêt.
var recharge := Callable()
var _voile: VoileRecharge


func _ready() -> void:
	set_process(recharge.is_valid())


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
	draw_rect(cadre, FOND)
	draw_rect(cadre.grow(-1.0), BORD_VIDE if texture == null else Color.WHITE, false, 2.0)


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
	apercu.modulate = couleur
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
