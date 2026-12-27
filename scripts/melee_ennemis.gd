extends Node
## =========================================================================
## melee_ennemis.gd — Qui se bat contre le joueur, où, et à qui le tour
## =========================================================================
## Les squelettes se répartissent autour du joueur au lieu de faire la queue, et
## ne frappent pas tous à la même image : sinon on ne pourrait rien lire. Créé
## par combat_action.gd ; trouvé par son groupe "melee_ennemis".
## Nombres : data/reglages.json (cercle_*, attaquants_max, ecart_attaques).

const INTERVALLE := 0.2
## Au-delà, un ennemi qui poursuit encore ne compte plus comme un combat (m).
const DISTANCE_COMBAT := 25.0
const DISTANCE_CERCLE := 8.0
const ECART_CERCLES := 1.7

## Les ennemis vivants qui poursuivent le joueur, du plus proche au plus loin.
var engages: Array = []

var _joueur: Node3D
var _avant_releve := 0.0
var _depuis_attaque := 0.0


func _init() -> void:
	name = "MeleeEnnemis"
	add_to_group("melee_ennemis")


func _physics_process(delta: float) -> void:
	_depuis_attaque += delta
	engages = engages.filter(func(ennemi): return is_instance_valid(ennemi) and ennemi.poursuit())
	_avant_releve -= delta
	if _avant_releve > 0.0:
		return
	_avant_releve = INTERVALLE
	if not is_instance_valid(_joueur):
		_joueur = get_tree().get_first_node_in_group("joueur")
	if _joueur == null:
		return
	engages = get_tree().get_nodes_in_group("ennemis").filter(func(ennemi):
		return ennemi.has_method("poursuit") and ennemi.poursuit() and _distance(ennemi) <= DISTANCE_COMBAT)
	engages.sort_custom(func(a, b): return _distance(a) < _distance(b))
	_repartir(engages.filter(func(ennemi):
		return ennemi.attaque.is_empty() and _distance(ennemi) <= DISTANCE_CERCLE))


func en_combat() -> bool:
	return not engages.is_empty()


## Ceux qui préparent un coup à cet instant.
func en_preparation() -> Array:
	return engages.filter(func(ennemi): return is_instance_valid(ennemi) and ennemi.prepare_un_coup())


## Un squelette de mêlée demande s'il peut commencer un coup.
func peut_attaquer() -> bool:
	return _depuis_attaque >= Catalogue.reglage("ecart_attaques") \
		and en_preparation().filter(func(ennemi): return ennemi.attaque.is_empty()).size() \
			< int(Catalogue.reglage("attaquants_max"))


func noter_attaque() -> void:
	_depuis_attaque = 0.0


func _distance(ennemi: Node3D) -> float:
	return ennemi.global_position.distance_to(_joueur.global_position)


func _angle(ennemi: Node3D) -> float:
	var vers := ennemi.global_position - _joueur.global_position
	return atan2(vers.x, vers.z)


# Chacun reçoit une place autour du joueur, au plus près de là où il est déjà ;
# ceux qui sont de trop attendent derrière.
func _repartir(proches: Array) -> void:
	var places := int(Catalogue.reglage("cercle_places"))
	var rayon := Catalogue.reglage("cercle_rayon")
	while not proches.is_empty():
		var cercle := proches.slice(0, places)
		proches = proches.slice(places)
		cercle.sort_custom(func(a, b): return _angle(a) < _angle(b))
		var ecart := TAU / maxi(cercle.size(), 3)
		var somme := Vector2.ZERO
		for i in cercle.size():
			somme += Vector2.from_angle(_angle(cercle[i]) - i * ecart)
		for i in cercle.size():
			cercle[i].place_angle = somme.angle() + i * ecart
			cercle[i].place_rayon = rayon
		rayon += ECART_CERCLES
