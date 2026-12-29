extends Node
## =============================================================================
## signes_ultimes.gd — Géant, pluie de flèches et pluie de météores, en réaliste
## =============================================================================
## À la place de signes_ultimes.gd (dossier scripts) quand « beaux_sorts » est allumé. Suit
## les signaux d'ultimes_talents.gd ; les recettes sont dans effets_sorts_heros.gd. Les flèches
## de la pluie se plantent comme les autres : signes_frapper.gd.

const Effets := preload("res://scripts/sorts_heros/effets_sorts_heros.gd")
const Etourdissement := preload("res://scripts/etourdissement.gd")
## Les pas du géant : un tous les tant de mètres.
const PAS_M := 2.6

var _ultimes: Node
var _joueur: CharacterBody3D
var _effets: Node:
	get:
		if not is_instance_valid(_effets):
			_effets = Effets.de(self)
		return _effets
var _dernier_pas := Vector3.ZERO
var _volee_dans := 0.0  # secondes avant la prochaine volée de la pluie de flèches


func _ready() -> void:
	name = "Signes"
	_ultimes = get_parent()
	_joueur = _ultimes.get_parent().get_parent().get_parent()
	_ultimes.commence.connect(_sur_changement.bind(true))
	_ultimes.fini.connect(_sur_changement.bind(false))


func _process(delta: float) -> void:
	# L'éventail suit la caméra ; étourdi, il ne tire plus.
	if _ultimes.en_cours() == _ultimes.FLECHES and _joueur.is_on_floor() and not Etourdissement.est_etourdi(_joueur):
		_volee_dans -= delta
		if _volee_dans <= 0.0:
			_volee_dans = float(_effets.sorts["pluie_fleches"]["toutes_les_s"])
			var fiche: Dictionary = _ultimes._capacite
			_effets.pleuvoir(_joueur.get_parent(), _joueur.global_position, _ultimes._pouvoirs.direction_de_coup(),
				float(fiche["portee"]), deg_to_rad(float(fiche["demi_angle"])), fiche["modele"])
	if _ultimes.en_cours() == _ultimes.GEANT and _joueur.is_on_floor() \
			and _joueur.global_position.distance_to(_dernier_pas) > PAS_M:
		_dernier_pas = _joueur.global_position
		_effets.marcher(_joueur.get_parent(), _dernier_pas)


func _sur_changement(effet: String, commence: bool) -> void:
	if effet != _ultimes.GEANT:
		return
	_dernier_pas = _joueur.global_position
	if commence:
		_effets.peser(_joueur.get_parent(), _dernier_pas)
	else:
		_effets.marcher(_joueur.get_parent(), _dernier_pas, 1.5)
