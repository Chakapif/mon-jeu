extends Button
## Bouton de thème, en haut à droite. Clic gauche : suivant, clic droit :
## précédent. Il se range sous la minimap quand elle existe ; sinon il reste à
## la place qu'elle lui laissera. Le nom du thème s'affiche deux secondes.

const DUREE_ANNONCE := 2.0
const TEXTE := "Thème"

@export var chemin_gestionnaire: NodePath = ^"../.."

@onready var gestionnaire: Node = get_node(chemin_gestionnaire)
@onready var minuterie: Timer = $Minuterie


func _ready() -> void:
	pressed.connect(gestionnaire.changer.bind(1))
	gui_input.connect(_sur_entree)
	gestionnaire.theme_change.connect(_sur_theme)
	minuterie.timeout.connect(func() -> void: text = TEXTE)
	text = TEXTE
	_rafraichir_bulle()
	_ranger_sous_la_minimap.call_deferred()


## La minimap prévoit qu'on ajoute des boutons sous son cadre.
func _ranger_sous_la_minimap() -> void:
	var zone := get_tree().root.find_child("ZoneMinimap", true, false)
	if zone == null:
		return
	reparent(zone, false)
	size_flags_horizontal = Control.SIZE_FILL


func _sur_entree(evenement: InputEvent) -> void:
	var clic := evenement as InputEventMouseButton
	if clic != null and clic.pressed and clic.button_index == MOUSE_BUTTON_RIGHT:
		gestionnaire.changer(-1)
		accept_event()


func _sur_theme(_identifiant: String) -> void:
	text = "%s (%d / %d)" % [
		gestionnaire.theme_actuel()["nom"], gestionnaire.index + 1, gestionnaire.themes.size()
	]
	minuterie.start(DUREE_ANNONCE)
	_rafraichir_bulle()


func _rafraichir_bulle() -> void:
	tooltip_text = "Thème : %s\nClic : suivant — clic droit : précédent" \
		% gestionnaire.theme_actuel()["nom"]
