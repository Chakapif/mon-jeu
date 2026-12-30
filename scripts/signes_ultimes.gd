extends "res://scripts/signes_talents.gd"
## =============================================================================
## signes_ultimes.gd — Ce qu'on voit des coups ultimes de l'arbre de talents
## =============================================================================
## Posé par ultimes_talents.gd. Mêmes matières et mêmes outils que signes_talents.gd :
## pierre, terre et poussière. Rien ici ne touche au jeu. Le cône et le cercle au sol
## viennent d'ultimes.gd, les météores de meteorite_vue.gd.

const BRAISE := Color(1.0, 0.56, 0.24, 0.85)
## Les pas du géant lèvent la poussière : un tous les tant de mètres.
const PAS_M := 2.6

var _ultimes: Node
var _braises: CPUParticles3D  # autour du magicien pendant l'incantation
var _dernier_pas := Vector3.ZERO


func _ready() -> void:
	name = "Signes"
	_ultimes = get_parent()
	_sorts = _ultimes.get_parent()
	_combat = _sorts.get_parent()
	_joueur = _combat.get_parent()
	_ultimes.commence.connect(_sur_changement.bind(true))
	_ultimes.fini.connect(_sur_changement.bind(false))
	_poser_les_braises.call_deferred()


func _process(_delta: float) -> void:
	if _braises != null:
		_braises.emitting = _combat.incante() and _combat._incantation["effet"] == _ultimes.METEORES
	if _ultimes.en_cours() == _ultimes.GEANT and _joueur.is_on_floor() \
			and _joueur.global_position.distance_to(_dernier_pas) > PAS_M:
		_dernier_pas = _joueur.global_position
		_jaillir(_dernier_pas + Vector3.UP * 0.15, POUSSIERE, 1.5, 8)


func _poser_les_braises() -> void:
	_braises = _lueurs(40, 1.2)
	_braises.one_shot = false
	_braises.explosiveness = 0.0
	_braises.color = BRAISE
	_joueur.add_child(_braises)


# Le sol craque sous le géant quand il grandit ; il en retombe un peu quand il rétrécit.
func _sur_changement(effet: String, commence: bool) -> void:
	if effet != _ultimes.GEANT:
		return
	_dernier_pas = _joueur.global_position
	_jaillir(_dernier_pas + Vector3.UP * 0.3, POUSSIERE, 2.6, 24 if commence else 12)
	if commence:
		_poser(_eclats("pierre", 26, 1.0), _dernier_pas + Vector3.UP * 0.2).initial_velocity_max = 7.0
		_poser(_eclats("terre", 30, 1.0), _dernier_pas + Vector3.UP * 0.2)
