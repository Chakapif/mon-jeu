extends Node3D
## =============================================================================
## fantomes.gd — Les fantômes des minibosses vaincus, aux côtés du Sorcier
## =============================================================================
## Un de plus à chaque retour. Chacun attaque une fois toutes les 20 s, à tour de
## rôle : à cinq, une attaque toutes les 4 s. La scène du module est chargée si elle
## existe (scenes/boss_final/<élément>/fantome.tscn), sinon fantome_simple.gd.

const Simple := preload("res://scripts/boss_final/ossature/fantome_simple.gd")
const OutilsJoueur := preload("res://scripts/boss_final/ossature/outils_joueur.gd")
const CHEMIN := "res://scenes/boss_final/%s/fantome.tscn"

var joueurs: Array = []
var actifs := false
## Vrai : jamais les vrais fantômes (tests). Voir combat_final.gd.
var mannequins := false
## (élément) -> bool : peut-il attaquer maintenant ? Sinon il attend. Vide : toujours.
var permis := Callable()

var _presents := {}  # élément -> Fantome, dans l'ordre d'arrivée
var _attente := 0.0
var _rang := 0


func ajouter(element: String, lieu: Vector3) -> void:
	if _presents.has(element):
		return
	var fantome: Fantome
	if not mannequins and ResourceLoader.exists(CHEMIN % element):
		fantome = (load(CHEMIN % element) as PackedScene).instantiate()
	else:
		fantome = Simple.new()
	fantome.element = element
	add_child(fantome)
	fantome.global_position = lieu
	_presents[element] = fantome


func retirer(element: String) -> void:
	if not _presents.has(element):
		return
	var fantome: Fantome = _presents[element]
	_presents.erase(element)
	fantome.arreter()
	fantome.queue_free()


func tout_retirer() -> void:
	actifs = false
	for element in elements():
		retirer(element)


func elements() -> Array:
	return _presents.keys()


func de(element: String) -> Fantome:
	return _presents.get(element)


## Ils se remettent à attaquer (oui) ou s'arrêtent net.
func activer(oui: bool) -> void:
	actifs = oui
	_attente = intervalle()
	if not oui:
		for fantome: Fantome in _presents.values():
			fantome.arreter()


## Secondes avant que ce fantôme attaque de nouveau ; INF s'il n'est pas là.
func avant_son_tour(element: String) -> float:
	var ordre := elements()
	if not actifs or not ordre.has(element):
		return INF
	return maxf(_attente, 0.0) + posmod(ordre.find(element) - _rang, ordre.size()) * intervalle()


## Secondes entre deux attaques, tous fantômes confondus.
func intervalle() -> float:
	return float(ReglagesBossFinal.lire("ossature")["combat"]["fantome_cycle_s"]) / maxi(_presents.size(), 1)


func _physics_process(delta: float) -> void:
	if not actifs or _presents.is_empty():
		return
	_attente -= delta
	if _attente > 0.0:
		return
	var ordre := elements()
	var element: String = ordre[_rang % ordre.size()]
	if permis.is_valid() and not permis.call(element):
		_attente = 0.0
		return
	_attente += intervalle()
	var vise := OutilsJoueur.plus_proche(joueurs, global_position)
	if vise == null:
		return
	_presents[element].attaquer(vise)
	_rang += 1
