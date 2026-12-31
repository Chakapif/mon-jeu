extends Button
## Une case de la barre d'objets : un objet du sac, gardé même quand il n'y en a
## plus. Même bouton que les cases de sorts (emplacement_sort.gd), en plus
## petit ; le glisser-déposer est celui de Godot.

const GrilleSac := preload("res://scripts/grille_sac.gd")
const LancerObjets := preload("res://scripts/lancer_objets.gd")
## Côté d'une case de sorts : 56. Le tiers de sa surface : 32.
const TAILLE := Vector2(32, 32)
const GRIS := Color(0.4, 0.4, 0.4)

signal pose(cle: String)
signal echange(depuis: int)
signal retire

const NomsDeTouches := preload("res://scripts/noms_de_touches.gd")
var index := 0
var objet: Dictionary = {}  # voir FournisseurDonneesPersonnage.obtenir_barre_objets()
var _image: TextureRect
var _nombre: Label
var _tiree := false  # c'est d'ici que part le glissement en cours


func _init(numero: int = 0) -> void:
	index = numero
	name = "CaseObjet%d" % (numero + 1)
	custom_minimum_size = TAILLE
	focus_mode = Control.FOCUS_NONE


func _ready() -> void:
	_nombre = _etiquette(HORIZONTAL_ALIGNMENT_RIGHT, VERTICAL_ALIGNMENT_BOTTOM, Color.WHITE)
	var touche := _etiquette(HORIZONTAL_ALIGNMENT_LEFT, VERTICAL_ALIGNMENT_TOP, Color(1, 0.85, 0.4))
	# Celle du joueur (Options, Touches), en court : Alt 1 s'écrit A1.
	var ecrire := func(_action: String) -> void:
		touche.text = NomsDeTouches.des_actions(["objet_%d" % (index + 1)]).replace("Ctrl ", "C").replace("Alt ", "A")
	ecrire.call("")
	var touches := get_node_or_null("/root/Touches")
	if touches != null:
		touches.changees.connect(ecrire)
	definir(objet)


func definir(donnees: Dictionary) -> void:
	objet = donnees
	if _nombre == null:
		return
	if _image != null:
		_image.free()
		_image = null
	disabled = objet.is_empty()
	_nombre.text = ""
	tooltip_text = ""
	if objet.is_empty():
		return
	_image = GrilleSac.case_icone(objet)
	_image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_image.custom_minimum_size = Vector2.ZERO
	add_child(_image)
	move_child(_image, 0)
	_image.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var quantite := int(objet.get("quantite", 0))
	_nombre.text = str(quantite)
	# Grisée et non retirée : elle se rallume quand on en retrouve.
	_image.modulate = GRIS if quantite == 0 else Color.WHITE
	tooltip_text = GrilleSac.infobulle(String(objet.get("nom", "?")), objet) \
		+ "\nTouche : %s" % LancerObjets.touche(index)
	if not LancerObjets.fiche(String(objet.get("cle", ""))).is_empty():
		tooltip_text += "\n" + LancerObjets.comment_viser(index)


func _etiquette(horizontal: HorizontalAlignment, vertical: VerticalAlignment, couleur: Color) -> Label:
	var etiquette := Label.new()
	etiquette.horizontal_alignment = horizontal
	etiquette.vertical_alignment = vertical
	etiquette.add_theme_font_size_override("font_size", 10)
	etiquette.add_theme_constant_override("outline_size", 4)
	etiquette.add_theme_color_override("font_color", couleur)
	etiquette.add_theme_color_override("font_outline_color", Color.BLACK)
	add_child(etiquette)
	etiquette.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 2)
	return etiquette


func _get_drag_data(_position: Vector2) -> Variant:
	if objet.is_empty():
		return null
	_tiree = true
	set_drag_preview(GrilleSac.case_icone(objet))
	return {"objet": objet["cle"], "case": index}


func _can_drop_data(_position: Vector2, donnees: Variant) -> bool:
	return donnees is Dictionary and donnees.has("objet")


func _drop_data(_position: Vector2, donnees: Variant) -> void:
	if donnees.has("case"):
		echange.emit(int(donnees["case"]))
	else:
		pose.emit(String(donnees["objet"]))


# Lâchée ailleurs que sur une case : on l'enlève de la barre.
func _notification(quoi: int) -> void:
	if quoi == NOTIFICATION_DRAG_END and _tiree:
		_tiree = false
		if not get_viewport().gui_is_drag_successful():
			retire.emit()
