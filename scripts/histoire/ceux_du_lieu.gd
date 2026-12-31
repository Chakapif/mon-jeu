extends RefCounted
## =============================================================================
## ceux_du_lieu.gd — Ceux qui ont leur poste près d'un lieu : tombés, ou encore debout
## =============================================================================
## Pour une étape de l'histoire qui envoie abattre des ennemis déjà sur la carte (bulle_ennemis.gd,
## groupe « postes_ennemis ») : elle n'en crée aucun et ne change rien à leur combat. Réglages :
##   "ceux"     [x, z] : le milieu de leur groupe ; "rayon_m" (14) : leurs postes sont là ;
##   "pres_m"   (25) : le héros à cette distance du « lieu » de l'étape est venu.
## Fini quand le héros est venu ET qu'ils sont tous tombés. Jamais bloqué :
##   - tombé avant l'étape, ou tombé puis revenu à son poste : il compte, une fois pour toutes ;
##   - plus personne à ces postes : être venu suffit ;
##   - ceux qui restent sont introuvables (partis, passés sous le sol) SANS_EUX_S de suite, le héros
##     sur place : pareil. Le journal dit lequel des trois.
## Ce qui est fait est dans la mémoire du monde : une partie rouverte reprend le compte.

const GROUPE := "postes_ennemis"
const TOUTES_LES_S := 0.5
const PERSONNE_S := 5.0
const SANS_EUX_S := 20.0
const SOUS_LE_SOL_M := 30.0

var _memoire
var _noter: Callable
var _cle := ""            # <quête>/<étape>
var _lieu := Vector2.ZERO
var _ceux := Vector2.ZERO
var _rayon := 14.0
var _pres := 25.0
var _tombes := {}         # nom du poste -> vrai
var _debout := {}         # nom du poste -> sa hauteur, la première fois
var _attente := 0.0
var _sans_eux := 0.0


func _init(memoire, cle: String, lieu: Array, reglages: Dictionary, noter: Callable) -> void:
	_memoire = memoire
	_cle = cle
	_noter = noter
	_lieu = Vector2(lieu[0], lieu[2])
	var ceux: Array = reglages.get("ceux", [lieu[0], lieu[2]])
	_ceux = Vector2(ceux[0], ceux[1])
	_rayon = float(reglages.get("rayon_m", _rayon))
	_pres = float(reglages.get("pres_m", _pres))
	for nom: String in str(_memoire.valeur("tombes:" + _cle, "")).split(",", false):
		_tombes[nom] = true


func est_venu() -> bool:
	return _memoire.sait("vu:" + _cle)


## Là où ils sont, une fois le héros venu : le repère de l'étape. null avant.
func ou_ils_sont(arbre: SceneTree) -> Variant:
	if not est_venu():
		return null
	for poste: Dictionary in _postes(arbre):
		if poste["vivant"] and _debout.has(str(poste["nom"])):
			return Vector3(_ceux.x, poste["position"].y, _ceux.y)
	return null


## À appeler à chaque image. Vrai quand l'étape est faite.
func fini(delta: float, arbre: SceneTree, heros: Node3D) -> bool:
	_attente -= delta
	if _attente > 0.0 or heros == null:
		return false
	var passe := TOUTES_LES_S - _attente
	_attente = TOUTES_LES_S
	var loin := Vector2(heros.global_position.x, heros.global_position.z).distance_to(_lieu)
	if not est_venu() and loin <= _pres:
		_memoire.noter("vu:" + _cle)
		_noter.call("étape %s : le héros est venu, à %.0f m" % [_cle.get_file(), loin])
	var ici := _compter(arbre)
	if not est_venu():
		return false
	if _debout.is_empty() and not _tombes.is_empty():
		_noter.call("étape %s : tous abattus (%d)" % [_cle.get_file(), _tombes.size()])
		return true
	_sans_eux = _sans_eux + passe if ici == 0 and loin <= _pres + _rayon + _lieu.distance_to(_ceux) else 0.0
	if _sans_eux >= (PERSONNE_S if _debout.is_empty() else SANS_EUX_S):
		_noter.call("étape %s : %s, être venu suffit" % [_cle.get_file(),
			"personne à ces postes" if _debout.is_empty() else "introuvables : %s" % ", ".join(_debout.keys())])
		return true
	return false


# Met à jour qui est tombé. Renvoie combien sont là, debout, à portée du héros.
func _compter(arbre: SceneTree) -> int:
	var la := 0
	for poste: Dictionary in _postes(arbre):
		var nom := str(poste["nom"])
		var ou: Vector3 = poste["position"]
		if not _tombes.has(nom) and not _debout.has(nom):
			if Vector2(ou.x, ou.z).distance_to(_ceux) > _rayon:
				continue
			_debout[nom] = ou.y
		if poste["vivant"]:
			la += int(_debout.has(nom) and poste["charge"] and ou.y > float(_debout[nom]) - SOUS_LE_SOL_M)
		elif _debout.has(nom):
			_debout.erase(nom)
			_tombes[nom] = true
			_memoire.noter("tombes:" + _cle, ",".join(_tombes.keys()))
			_noter.call("étape %s : %d sur %d abattus" % [_cle.get_file(), _tombes.size(), _tombes.size() + _debout.size()])
	return la


func _postes(arbre: SceneTree) -> Array:
	var bulle := arbre.get_first_node_in_group(GROUPE)
	return bulle.obtenir_postes() if bulle != null else []
