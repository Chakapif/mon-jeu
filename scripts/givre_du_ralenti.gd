extends Node3D
## =============================================================================
## givre_du_ralenti.gd — Un ennemi ralenti : le givre lui prend le corps
## =============================================================================
## Posé par signes_controles.gd, à la place du disque bleu, là où le système
## « effets_heros » est allumé. Visible : le givre gagne le corps. Caché : il fond.
## Même matière que la fiole de givre (effets_lances/givre_corps.gd), et rien au sol :
## le signe suit l'ennemi, et ne ressemble à aucune zone. Ne change rien au jeu.

const GivreCorps := preload("res://scripts/effets_lances/givre_corps.gd")
const MATIERE := preload("res://scripts/effets_lances/givre_corps.gdshader")
const NUAGES := preload("res://assets/effets/objets_lances/nuages.tres")
const LOIN := 1000.0  # secondes : la fin n'est pas encore connue

var _matiere := ShaderMaterial.new()
var _age := 0.0
var _fond_dans := 0.0  # secondes avant de rendre au corps ses matières


func _init() -> void:
	name = "Givre"
	_matiere.shader = MATIERE
	_matiere.set_shader_parameter("nuages", NUAGES)
	_matiere.set_shader_parameter("fond_s", GivreCorps.FOND_S)


func _ready() -> void:
	visibility_changed.connect(_sur_changement)
	_sur_changement()


func _process(delta: float) -> void:
	_age += delta
	_matiere.set_shader_parameter("age", _age)
	if visible:
		return
	_fond_dans -= delta
	if _fond_dans <= 0.0:
		set_process(false)


func _sur_changement() -> void:
	var corps := get_parent().get_node_or_null(GivreCorps.NOM)
	if visible:
		if corps == null:
			corps = GivreCorps.new()
			get_parent().add_child(corps)
		if corps._matiere != null and corps._matiere != _matiere:
			return  # la fiole ou un autre sort l'a déjà givré
		if not is_processing() or _fond_dans <= 0.0:
			_age = 0.0
			_matiere.set_shader_parameter("age", 0.0)
		_matiere.set_shader_parameter("fin_a", LOIN)
		corps.prendre(_matiere, LOIN)
		_fond_dans = GivreCorps.FOND_S
		set_process(true)
	elif corps != null and corps._matiere == _matiere:
		_matiere.set_shader_parameter("fin_a", _age)
		corps.prendre(_matiere, 0.0)
