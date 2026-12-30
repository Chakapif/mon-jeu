extends Button
## =============================================================================
## case_sort_libre.gd — Un sort appris qui n'a pas de case dans la barre
## =============================================================================
## Posée par panneau_talents.gd, dans « Sans case ». Les sorts de départ n'ont pas de talent :
## sans elle, un sort remplacé dans la barre ne pourrait plus y revenir. Mêmes gestes que
## case_talent.gd : glisser, survoler et presser 1 à 6, clic droit.

signal survol_change(id_sort: String, dessus: bool)
signal pose_demandee(id_sort: String)
signal glissement_rate(id_sort: String, raison: String)

const GrilleSac := preload("res://scripts/grille_sac.gd")
const COTE := 30.0

var id_sort: String
var _glisse := false


func _init(id: String, aide: String) -> void:
	id_sort = id
	name = "Libre_" + id
	custom_minimum_size = Vector2(COTE, COTE)
	focus_mode = Control.FOCUS_NONE
	expand_icon = true
	var fiche := Catalogue.obtenir_capacite(id)
	if fiche.get("icone", "") != "":
		icon = load(fiche["icone"])
	else:
		text = String(fiche.get("nom", id)).left(2)
	tooltip_text = "%s\n%s" % [fiche.get("nom", id), aide]
	pressed.connect(func() -> void: pose_demandee.emit(id_sort))
	mouse_entered.connect(func() -> void: survol_change.emit(id_sort, true))
	mouse_exited.connect(func() -> void: survol_change.emit(id_sort, false))


func _gui_input(evenement: InputEvent) -> void:
	if evenement is InputEventMouseButton and evenement.pressed and evenement.button_index == MOUSE_BUTTON_RIGHT:
		accept_event()
		pose_demandee.emit(id_sort)


func _get_drag_data(_position: Vector2) -> Variant:
	if not Catalogue.systeme_actif("deplacer_sorts"):
		return null
	set_drag_preview(GrilleSac.case_icone(Catalogue.obtenir_capacite(id_sort)))
	_glisse = true
	return {"sort": id_sort}


func _notification(quoi: int) -> void:
	if quoi == NOTIFICATION_DRAG_END:
		if _glisse and not is_drag_successful():
			glissement_rate.emit(id_sort, "lâché hors de la barre")
		_glisse = false
