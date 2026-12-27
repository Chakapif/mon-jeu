extends HBoxContainer
## =============================================================================
## barre_onglets.gd — La barre d'onglets du chat, comme dans un navigateur
## =============================================================================
## TabBar de Godot fait presque tout : défilement à la molette et aux flèches,
## croix, rangement à la souris. Ajoutés ici : « + », le nom au double-clic, et
## l'onglet 1 qui ne se ferme pas et ne bouge pas.

signal onglet_change

const Conversations := preload("res://scripts/conversations.gd")
const LARGEUR_MAX := 130

var conversations: Conversations
## Vrai pendant le commentaire d'une capture : on reste sur l'onglet 1.
var bloquee := false

var _barre: TabBar
var _nom: LineEdit      # par-dessus l'onglet qu'on renomme
var _renomme := -1
var _pastille: Texture2D
var _remplit := false   # la barre change sans que le joueur ait cliqué


func _init(donnees: Conversations) -> void:
	conversations = donnees


func _ready() -> void:
	_pastille = _creer_pastille()
	_barre = TabBar.new()
	_barre.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_barre.clip_tabs = true
	_barre.scrolling_enabled = true
	_barre.max_tab_width = LARGEUR_MAX
	_barre.drag_to_rearrange_enabled = true
	_barre.focus_mode = Control.FOCUS_NONE  # la frappe reste à la ligne de saisie
	add_child(_barre)
	var plus := Button.new()
	plus.name = "Plus"
	plus.text = "+"
	plus.tooltip_text = "Nouvel onglet"
	plus.focus_mode = Control.FOCUS_NONE
	plus.pressed.connect(creer)
	add_child(plus)
	_nom = LineEdit.new()
	_nom.max_length = Conversations.LONGUEUR_NOM
	_nom.context_menu_enabled = false
	_nom.visible = false
	_barre.add_child(_nom)
	_nom.focus_exited.connect(finir_nom.bind(true))
	remplir()
	_barre.tab_changed.connect(_sur_choix)
	_barre.tab_close_pressed.connect(fermer)
	_barre.active_tab_rearranged.connect(_sur_rangement)
	_barre.gui_input.connect(_sur_clic)


## Refait la barre d'après les données.
func remplir() -> void:
	_remplit = true
	_barre.tab_count = conversations.onglets.size()
	for i in conversations.onglets.size():
		_barre.set_tab_title(i, conversations.onglets[i]["nom"])
		_barre.set_tab_icon(i, _pastille if conversations.onglets[i]["non_lu"] else null)
	_barre.current_tab = conversations.courant
	# La croix, sur l'onglet affiché seulement, et jamais sur le premier.
	_barre.tab_close_display_policy = TabBar.CLOSE_BUTTON_SHOW_NEVER if conversations.courant == 0 \
		else TabBar.CLOSE_BUTTON_SHOW_ACTIVE_ONLY
	_remplit = false
	_barre.ensure_tab_visible(conversations.courant)


func creer() -> void:
	if not bloquee:
		choisir(conversations.creer())


func choisir(place: int) -> void:
	finir_nom(true)
	conversations.choisir(place)
	remplir()
	onglet_change.emit()


## L'onglet d'à côté, en faisant le tour.
func avancer(sens: int) -> void:
	if not bloquee:
		choisir(posmod(conversations.courant + sens, conversations.onglets.size()))


func fermer(place: int) -> void:
	if place <= 0 or bloquee:
		return
	finir_nom(false)
	conversations.fermer(place)
	choisir(conversations.courant)


func _sur_choix(place: int) -> void:
	if _remplit:
		return
	if bloquee:
		remplir()
	else:
		choisir(place)


func _sur_rangement(place: int) -> void:
	_remplit = true  # TabBar choisit encore un onglet juste après ce signal
	if not bloquee and conversations.deplacer(conversations.courant, place):
		conversations.courant = place
	remplir.call_deferred()  # l'onglet 1 reprend sa place


func _sur_clic(evenement: InputEvent) -> void:
	var clic := evenement as InputEventMouseButton
	if clic != null and clic.double_click and clic.button_index == MOUSE_BUTTON_LEFT:
		var place := _barre.get_tab_idx_at_point(clic.position)
		if place >= 0 and not bloquee:
			renommer(place)
			_barre.accept_event()


# --- Le nom d'un onglet -------------------------------------------------------

func renommer(place: int) -> void:
	_renomme = place
	var zone := _barre.get_tab_rect(place)
	_nom.position = zone.position
	_nom.size = Vector2(maxf(zone.size.x, 100.0), zone.size.y)
	_nom.text = conversations.onglets[place]["nom"]
	_nom.visible = true
	_nom.grab_focus()
	_nom.edit()
	_nom.select_all()


func est_renomme() -> bool:
	return _renomme >= 0


func finir_nom(garder: bool) -> void:
	if _renomme < 0:
		return
	var place := _renomme
	_renomme = -1  # d'abord : cacher le champ lui retire le focus
	if garder:
		conversations.renommer(place, _nom.text)
	_nom.visible = false
	remplir()


func _creer_pastille() -> Texture2D:
	var degrade := Gradient.new()
	degrade.offsets = [0.0, 0.8, 1.0]
	degrade.colors = [Color(1.0, 0.45, 0.2), Color(1.0, 0.45, 0.2), Color(1.0, 0.45, 0.2, 0.0)]
	var texture := GradientTexture2D.new()
	texture.gradient = degrade
	texture.width = 10
	texture.height = 10
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	return texture
