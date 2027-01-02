extends RefCounted
## =============================================================================
## route_ennemi.gd — La route d'un ennemi vers son but (système "chemins_ennemis")
## =============================================================================
## Sans ce système, ennemi.gd garde sa conduite d'origine. Avec lui :
## - la route n'est refaite que si le but a vraiment bougé, et pas plus de
##   PAR_IMAGE à la fois pour tous les ennemis : c'est ce qui coûte le plus ;
## - il coupe devant quelqu'un qui court, au lieu de suivre ses pas ;
## - un but où aucune route ne mène (tour, toit, île) est "inaccessible" : il
##   renonce, au lieu de courir contre le mur.
##
## Les cartes de navigation viennent de navigation_ennemis.gd.
##
## Un rôle peut demander une autre place que le contact : demander_place().

const Calques := preload("res://scripts/calques.gd")

enum Place { CONTACT, DERRIERE, A_DISTANCE }

const PAR_IMAGE := 2             # assez pour 24 ennemis qui en changent sans cesse
const REPOS_ENTRE_DEUX := 0.2   # secondes au moins entre deux routes
const AGE_MAX := 2.0            # secondes : le décor a pu changer
## Le but a « vraiment bougé » : de 1 m, ou de ce quart de la distance.
const PART_BOUGE := 0.25
const ATTEINT := 0.3
## Dernier mètre hors de la carte des chemins (contre un mur) : tout droit.
const HORS_CARTE := 1.5
## Plus loin que ça de la carte des chemins, il commence par y revenir.
const HORS_MAILLE := 0.8
## Plus haut que ça au-dessus du bout de la route, ses coups ne portent plus.
const HAUTEUR_COUP := 2.0
## Secondes : un saut ou un passage sur un rocher ne le fait pas renoncer.
const DELAI_INACCESSIBLE := 1.0
const ENTRE_DEUX_EXAMENS := 0.75

static var _image := -1
static var _faites := 0

var _ennemi: CharacterBody3D
var _but_de_la_route := Vector3.INF
var _age := INF
var _ici := Vector3.INF
var _deplace := false           # ramené d'un coup ailleurs, par une vague
var _place := Place.CONTACT
var _allie: Node3D
var _ecart := 2.0
var _anticipation: float        # secondes ; chacun la sienne : ils arrivent de partout
var _sans_acces := 0.0          # secondes
var _examen_dans := 0.0


func _init(ennemi: CharacterBody3D) -> void:
	_ennemi = ennemi
	_anticipation = Catalogue.reglage("anticipation_ennemis_s") * float(ennemi.get_index() % 3) / 2.0


## CONTACT : va frapper. DERRIERE : [param ecart] mètres derrière [param allie],
## qui le protège de la cible. A_DISTANCE : [param ecart] mètres de la cible.
func demander_place(place: Place, ecart := 2.0, allie: Node3D = null) -> void:
	_place = place
	_ecart = ecart
	_allie = allie


## Faux tant qu'il tient une autre place : ni bond ni tour, il la garderait mal.
func va_au_contact() -> bool:
	return _place == Place.CONTACT or _place == Place.DERRIERE and not _allie_debout()


func _allie_debout() -> bool:
	return is_instance_valid(_allie) and _allie.est_vivant()


## Le point où aller pour s'en prendre à [param cible].
func but(cible: Node3D) -> Vector3:
	var la := cible.global_position
	if _place == Place.DERRIERE and _allie_debout():
		return _allie.global_position + _a_plat(_allie.global_position - la).normalized() * _ecart
	var vers := _a_plat(la - _ennemi.global_position)
	if _place == Place.A_DISTANCE:
		return la - vers.normalized() * _ecart
	if _anticipation == 0.0 or not cible is CharacterBody3D:
		return la
	return la + _a_plat(cible.velocity) * minf(vers.length() / _ennemi.vitesse, _anticipation)


## La direction à suivre ; nulle : il est aussi près que possible.
func direction(delta: float, vers: Vector3) -> Vector3:
	_age += delta
	var ici := _ennemi.global_position
	_deplace = _deplace or ici.distance_squared_to(_ici) > 9.0
	_ici = ici
	if _a_refaire(vers) and _mon_tour():
		_ennemi._chemin = _ennemi._navigation.chemin(ici, vers)
		_ennemi._point = _premier_point(_ennemi._chemin, ici)
		_but_de_la_route = vers
		_age = 0.0
		_deplace = false
	return _a_plat(prochain_point(vers) - _ennemi.global_position).normalized()


## Sa route est-elle faite pour aller en [param vers], et y arrive-t-elle à [param marge]
## mètres près ? Le but a pu bouger un peu depuis (voir _tolerance()).
func mene_a(vers: Vector3, marge: float) -> bool:
	var route: PackedVector3Array = _ennemi._chemin
	return not route.is_empty() and vers.distance_to(_but_de_la_route) <= _tolerance(vers) \
		and _a_plat(route[-1] - _but_de_la_route).length() < marge


## Il s'en prend à quelqu'un d'autre : ce qu'il savait de l'accès à l'ancien ne vaut plus.
func changer_de_but() -> void:
	_age = INF
	_sans_acces = 0.0
	_examen_dans = ENTRE_DEUX_EXAMENS


## Le décor vient de changer (une brèche) : sa route se refait dès son prochain pas.
func refaire() -> void:
	_age = INF


## Là où il va maintenant : le prochain tournant, ou le but.
func prochain_point(vers: Vector3) -> Vector3:
	var route: PackedVector3Array = _ennemi._chemin
	var ici := _ennemi.global_position
	while _ennemi._point < route.size() - 1:
		if _a_plat(route[_ennemi._point] - ici).length() > ATTEINT:
			return route[_ennemi._point]
		_ennemi._point += 1
	if route.is_empty() or _a_plat(route[-1] - vers).length() <= maxf(HORS_CARTE, _tolerance(vers)):
		return vers
	return route[-1] if _a_plat(route[-1] - ici).length() > ATTEINT else ici


## Aucune route ne mène assez près de [param cible] pour la frapper.
func inaccessible(delta: float, cible: Node3D) -> bool:
	_examen_dans -= delta
	if _examen_dans > 0.0:
		return renonce()
	if not renonce() and not _douteuse(cible.global_position):
		_sans_acces = 0.0
		_examen_dans = ENTRE_DEUX_EXAMENS
	elif _ennemi._navigation.est_prete() and _mon_tour():
		_sans_acces = 0.0 if _peut_frapper(cible.global_position) else _sans_acces + ENTRE_DEUX_EXAMENS
		_examen_dans = ENTRE_DEUX_EXAMENS
	return renonce()


func renonce() -> bool:
	return _sans_acces > DELAI_INACCESSIBLE


# Sa route s'arrête loin de la cible, ou bien plus bas : à vérifier.
func _douteuse(la: Vector3) -> bool:
	var route: PackedVector3Array = _ennemi._chemin
	return not route.is_empty() and (_a_plat(route[-1] - _but_de_la_route).length() > _ennemi.portee_attaque
		or la.y - route[-1].y > HAUTEUR_COUP * 0.5)


func _peut_frapper(la: Vector3) -> bool:
	var route: PackedVector3Array = _ennemi._navigation.chemin(_ennemi.global_position, la)
	if route.is_empty():
		return true
	if _a_plat(route[-1] - la).length() > _ennemi.portee_attaque:
		return false
	# La carte des chemins est à un mètre près en hauteur : on cherche le vrai sol.
	var rayon := PhysicsRayQueryParameters3D.create(route[-1] + Vector3.UP * 0.5,
		route[-1] + Vector3.DOWN * 5.0, Calques.OBSTACLES)
	var sol := _ennemi.get_world_3d().direct_space_state.intersect_ray(rayon)
	return sol.is_empty() or la.y - sol["position"].y < HAUTEUR_COUP


# Le premier point est sa propre position, ramenée sur la carte des chemins : en
# pente, il tombe un peu derrière lui. S'il en est vraiment sorti (sur les
# marches, contre un mur), il y revient d'abord.
static func _premier_point(route: PackedVector3Array, ici: Vector3) -> int:
	return 1 if route.is_empty() or _a_plat(route[0] - ici).length() < HORS_MAILLE else 0


func _a_refaire(vers: Vector3) -> bool:
	if _age < REPOS_ENTRE_DEUX:
		return false
	return _age > AGE_MAX or _deplace or vers.distance_to(_but_de_la_route) > _tolerance(vers)


func _tolerance(vers: Vector3) -> float:
	return maxf(1.0, _ennemi.global_position.distance_to(vers) * PART_BOUGE)


# Une recherche de route coûte plus que tout le reste : jamais toutes à la fois.
static func _mon_tour() -> bool:
	if _image != Engine.get_physics_frames():
		_image = Engine.get_physics_frames()
		_faites = 0
	_faites += 1
	return _faites <= PAR_IMAGE


static func _a_plat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)
