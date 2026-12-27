extends ProgressBar
## =============================================================================
## barre_reputation.gd — La réputation, sous la barre d'expérience
## =============================================================================
## Un cran par quête rendue ; le nom du palier et le nombre par-dessus. La valeur
## vient de GestionnaireQuetes, comme le profil : aucun compteur ici.

@onready var etiquette: Label = $Etiquette
# Par son chemin : écrit "Joueur.", ce script échouerait au contrôle de syntaxe.
@onready var _quetes: GestionnaireQuetes = get_node("/root/Joueur").quetes


func _ready() -> void:
	step = 1.0
	# "change" suit aussi bien une quête rendue qu'un chargement.
	_quetes.change.connect(_actualiser)
	_actualiser()


func _actualiser() -> void:
	var paliers := Catalogue.paliers_reputation()
	max_value = maxi(paliers.size() - 1, 1)
	value = _quetes.reputation()
	etiquette.text = "%s %d/%d" % [paliers[int(value)], value, max_value]
	queue_redraw()


# Les séparations des crans, de la couleur du fond de la barre.
func _draw() -> void:
	var fond := get_theme_stylebox("background") as StyleBoxFlat
	var couleur := Color(fond.bg_color if fond != null else Color.BLACK, 1.0)
	for cran in range(1, int(max_value)):
		var x := size.x * cran / max_value
		draw_line(Vector2(x, 0.0), Vector2(x, size.y), couleur, 1.0)
