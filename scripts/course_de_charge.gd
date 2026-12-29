extends RefCounted
## =============================================================================
## course_de_charge.gd — La course d'une charge : où il va, qui il heurte, où il s'arrête
## =============================================================================
## Commun aux styles de Jeanzantest (pouvoirs.gd) et à l'arbre de talents de la carte
## d'essai (sorts_talents.gd). Le déplacement passe par le dash de CombatJoueur ; ce
## que subit l'ennemi heurté est décidé par l'appelant.
##     _course.partir(capacite, direction)
##     if not _course.avancer(delta, ennemis, heurter):   # à chaque image
##         ...                                            # elle est finie

const HAUTEUR := 2.5

## La capacité en cours (« distance », « duree », « rayon »), {} sinon.
var fiche := {}
var direction := Vector3.ZERO

var _combat: Node
var _joueur: CharacterBody3D
var _ici := Vector3.ZERO  # où il était à l'image d'avant
var _fait := 0.0          # mètres parcourus, à plat
var _touches := {}


func _init(combat: Node) -> void:
	_combat = combat
	_joueur = combat.get_parent()


func en_cours() -> bool:
	return not fiche.is_empty()


func partir(capacite: Dictionary, vers: Vector3) -> void:
	fiche = capacite
	direction = vers
	_ici = _joueur.global_position
	_fait = 0.0
	_touches = {}
	_combat._dash_restant = float(capacite["duree"])
	_combat._dash_vitesse = direction * float(capacite["distance"]) / float(capacite["duree"])
	_combat.regarder(direction)


## [param heurter] (ennemi, sens) est appelé une fois par ennemi de [param ennemis] qu'il
## rencontre. Ce que rien n'ébranle (dragon, gardien) l'arrête, sauf si [param bute]
## (ennemi) en décide autrement. Faux : elle est finie.
func avancer(delta: float, ennemis: Array, heurter: Callable, bute := inebranlable) -> bool:
	var ici := _joueur.global_position
	var pas := Vector2(ici.x - _ici.x, ici.z - _ici.z).length()
	_ici = ici
	_fait += pas
	var arretee := false
	for ennemi: Node3D in ennemis:
		if _touches.has(ennemi.get_instance_id()) or not _combat._a_portee(ennemi, fiche["rayon"], HAUTEUR):
			continue
		_touches[ennemi.get_instance_id()] = true
		heurter.call(ennemi, (_vers(ennemi) + direction).normalized())
		if bute.call(ennemi):
			_combat._dash_restant = 0.0
			arretee = true
	# Une montée ralentit le héros : la charge dure alors un peu plus, pour faire sa
	# distance. Un mur, lui, l'arrête : il n'avance presque plus.
	var vitesse := float(fiche["distance"]) / float(fiche["duree"])
	var manque := float(fiche["distance"]) - _fait
	if _combat._dash_restant <= 0.0 and not arretee and manque > 0.05 and pas > 0.5 * vitesse * delta:
		_combat._dash_restant = minf(manque / vitesse, delta)
	return _combat._dash_restant > 0.0


static func inebranlable(ennemi: Node3D) -> bool:
	return not (ennemi.has_method("repoussable") and ennemi.repoussable())


func finir() -> void:
	if en_cours():
		fiche = {}
		_combat._dash_restant = 0.0


# Du héros vers lui, à plat ; tout contre lui, droit devant.
func _vers(ennemi: Node3D) -> Vector3:
	var vers := ennemi.global_position - _joueur.global_position
	vers.y = 0.0
	return vers.normalized() if vers.length() > 0.2 else direction
