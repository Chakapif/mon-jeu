extends CanvasLayer
## =============================================================================
## interface_en_image.gd — L'interface gardée en image tant qu'elle ne change pas
## =============================================================================
## Créé par main.gd avec les styles de l'interface. Les barres, les sorts, les boutons
## et la minicarte demandent une centaine de dessins, refaits à chaque image du jeu même
## quand rien ne bouge. Ici, ils se dessinent dans un écran à part (custom_viewport, de
## Godot), et le jeu n'en pose plus que l'image. Leur place, la souris et les
## info-bulles restent celles de la fenêtre.
##
## Godot prévient quand un élément se redessine, bouge, apparaît ou disparaît : l'image
## suit aussitôt. Une couleur (modulate) ou une échelle changent sans prévenir : elles
## attendent au plus A_COUP_SUR_S.

const ENTRE_DEUX_S := 0.03   # pendant une recharge, 30 fois par seconde
const A_COUP_SUR_S := 0.15   # et au moins à ce rythme, quand personne ne prévient

## Combien de fois l'image a été refaite.
var refaites := 0

var _hud: CanvasLayer
var _calques: Array[CanvasLayer] = []
var _atelier := SubViewport.new()
var _image := TextureRect.new()
var _a_refaire := true
var _depuis := 0.0
var _taille_notee := Vector2i.ZERO


## [param minicarte] : le calque qui passe en image avec le HUD.
func _init(hud: CanvasLayer, minicarte: CanvasLayer) -> void:
	name = "InterfaceEnImage"
	process_mode = Node.PROCESS_MODE_ALWAYS  # le style se choisit en pause
	_hud = hud
	_calques = [hud, minicarte]
	layer = hud.layer
	_atelier.transparent_bg = true
	_atelier.disable_3d = true
	_atelier.gui_disable_input = true
	_atelier.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_atelier)
	# Dessinées sur du vide, les couleurs sont déjà multipliées par leur transparence.
	_image.material = CanvasItemMaterial.new()
	_image.material.blend_mode = CanvasItemMaterial.BLEND_MODE_PREMULT_ALPHA
	_image.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_image.hide()
	add_child(_image)


func _ready() -> void:
	var ecran := get_viewport()
	_atelier.msaa_2d = ecran.msaa_2d
	_atelier.snap_2d_transforms_to_pixel = ecran.snap_2d_transforms_to_pixel
	_atelier.snap_2d_vertices_to_pixel = ecran.snap_2d_vertices_to_pixel
	_atelier.canvas_item_default_texture_filter = ecran.canvas_item_default_texture_filter
	_atelier.canvas_item_default_texture_repeat = ecran.canvas_item_default_texture_repeat
	_image.texture = _atelier.get_texture()
	ecran.size_changed.connect(_ajuster)
	_ajuster()
	for calque in _calques:
		calque.visibility_changed.connect(_signaler)
		_suivre(calque)
	regarder()


func _exit_tree() -> void:
	_sortir()


func _process(delta: float) -> void:
	_depuis += delta
	regarder()
	if _depuis >= A_COUP_SUR_S or (_a_refaire and _depuis >= ENTRE_DEUX_S):
		_refaire()
	# Étirée à la souris, la fenêtre change de taille à chaque image : une ligne par seconde.
	if en_image() and _atelier.size != _taille_notee and get_node("/root/Debug").une_par_seconde("interface"):
		_taille_notee = _atelier.size
		_noter("la fenêtre change, image de %s points" % _atelier.size)


## L'interface passe-t-elle par l'image, en ce moment ?
func en_image() -> bool:
	return _image.visible


## Une fenêtre ouverte se dessine en direct : la souris y déplace des objets.
func regarder() -> void:
	if _hud.panneau_ouvert != null:
		_sortir()
	elif not en_image():
		_image.show()
		for calque in _calques:
			calque.custom_viewport = _atelier
		_refaire()
		_taille_notee = _atelier.size
		_noter("gardée en image, %s points" % _atelier.size)


# Godot refuse « null » ici : on rend la fenêtre elle-même.
func _sortir() -> void:
	if not en_image():
		return
	_image.hide()
	for calque in _calques:
		if is_instance_valid(calque):
			calque.custom_viewport = get_viewport()
	_noter("dessinée en direct")


# Au journal de partie : sans ça, un flou ou un retard signalé ne s'expliquerait pas.
func _noter(etat: String) -> void:
	get_node("/root/Debug").noter("interface", etat)


## Au pixel près : la même taille et la même échelle que la fenêtre.
func _ajuster() -> void:
	var ecran := get_viewport()
	var echelle := ecran.get_final_transform()
	# Pas la taille de sa texture : Godot la donne déjà multipliée par l'échelle.
	_atelier.size = Vector2i((ecran.get_visible_rect().size * echelle.get_scale()).round())
	_atelier.global_canvas_transform = echelle
	_image.size = Vector2(_atelier.size) / echelle.get_scale()
	_refaire()


# Ce qui s'ajoute plus tard est suivi aussi.
func _suivre(noeud: Node) -> void:
	if noeud.child_entered_tree.is_connected(_suivre):
		return
	noeud.child_entered_tree.connect(_suivre)
	noeud.child_exiting_tree.connect(_signaler.unbind(1))
	if noeud is CanvasItem:
		noeud.draw.connect(_signaler)
		noeud.item_rect_changed.connect(_signaler)
		noeud.visibility_changed.connect(_signaler)
	for enfant in noeud.get_children(true):
		_suivre(enfant)
	_signaler()


func _signaler() -> void:
	_a_refaire = true
	if _depuis >= ENTRE_DEUX_S:
		_refaire()


func _refaire() -> void:
	_a_refaire = false
	_depuis = 0.0
	if en_image():
		refaites += 1
		_atelier.render_target_update_mode = SubViewport.UPDATE_ONCE
