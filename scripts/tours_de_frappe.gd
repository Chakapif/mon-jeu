extends RefCounted
## =============================================================================
## tours_de_frappe.gd — Chacun son tour : peu d'ennemis frappent à la fois
## =============================================================================
## Un ennemi prêt à frapper demande() son tour, à chaque image où il l'est. Il y a
## autant de tours que d'attaquants permis ; un tour pris se rend libre après sa
## durée. Un gros coup annoncé passe avant les autres, mais jamais juste après un autre
## gros coup ; sinon, c'est à celui qui a frappé il y a le plus longtemps.
##
## Celui qui le partage entre ses ennemis (vagues.gd) appelle avancer() une fois par
## image et leur donne le même : ennemi.tours. Sans tours (null), on frappe dès
## qu'on peut.

var _durees: Array = []            # secondes, une par tour
var _attentes: Array[float] = []   # secondes avant que chaque tour soit libre
var _demandes: Array[Node] = []    # depuis la dernière image
var _presses := {}                 # parmi eux, ceux qui passent avant les autres
var _elus := {}                    # ennemi -> son tour, pour cette image
var _derniere_frappe := {}         # numéro d'instance -> rang de sa dernière frappe
var _rang := 0
var _entre_gros_coups := 0.0
var _entre_parades := 0.0
var _avant_un_gros_coup := 0.0    # secondes
var _avant_une_parade := 0.0


## [param entre_gros_coups] : secondes au moins entre deux gros coups annoncés, pour que
## chacun se lise et s'évite. [param entre_parades] : entre deux qui se parent, le temps
## que le bouclier revienne.
func _init(durees: Array, entre_gros_coups := 0.0, entre_parades := 0.0) -> void:
	_durees = durees
	_entre_gros_coups = entre_gros_coups
	_entre_parades = entre_parades
	_attentes.resize(durees.size())
	_attentes.fill(0.0)


func avancer(delta: float) -> void:
	_elus.clear()
	_avant_un_gros_coup = maxf(_avant_un_gros_coup - delta, 0.0)
	_avant_une_parade = maxf(_avant_une_parade - delta, 0.0)
	_demandes = _demandes.filter(func(e: Variant) -> bool: return is_instance_valid(e) and e.est_vivant())
	_demandes.sort_custom(func(a: Node, b: Node) -> bool:
		if _presses.has(a) != _presses.has(b):
			return _presses.has(a)
		return _derniere_frappe.get(a.get_instance_id(), 0) < _derniere_frappe.get(b.get_instance_id(), 0))
	for i in _attentes.size():
		_attentes[i] = maxf(_attentes[i] - delta, 0.0)
		if _attentes[i] <= 0.0 and not _demandes.is_empty():
			_elus[_demandes.pop_front()] = i
	_demandes.clear()
	_presses.clear()


## Vrai : c'est à [param ennemi], et son tour est pris. Sinon, il redemande à
## l'image suivante. [param gros_coup] : annoncé au sol, il passe avant les coups simples.
## [param parable] : celui-là se pare au bouclier.
func demander(ennemi: Node, gros_coup := false, parable := false) -> bool:
	if gros_coup and (_avant_un_gros_coup > 0.0 or parable and _avant_une_parade > 0.0):
		return false
	if not _elus.has(ennemi):
		if not ennemi in _demandes:
			_demandes.append(ennemi)
		if gros_coup:
			_presses[ennemi] = true
		return false
	_attentes[_elus[ennemi]] = _durees[_elus[ennemi]]
	_elus.erase(ennemi)
	if gros_coup:
		_avant_un_gros_coup = _entre_gros_coups
		if parable:
			_avant_une_parade = _entre_parades
	_rang += 1
	_derniere_frappe[ennemi.get_instance_id()] = _rang
	return true
