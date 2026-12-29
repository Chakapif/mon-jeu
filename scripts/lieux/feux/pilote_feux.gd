extends RefCounted
## =============================================================================
## pilote_feux.gd — Un coureur appliqué, pour les tests et les images des feux d'alarme
## =============================================================================
## Il joue avec les vraies touches et suit la carte des chemins. Il prend la torche au feu
## qui fume, allume les bûchers dans l'ordre donné, sort des coups annoncés, et retourne à
## un feu quand sa flamme est morte. Il ne tue que le garde qui l'empêche d'allumer.
##   var pilote := Pilote.new(heros, feux)
##   pilote.maladresse = 0.5     part des coups annoncés qu'il voit trop tard
##   pilote.jouer()              à chaque image physique

const Porteur := preload("res://scripts/lieux/porteur.gd")
const Navigation := preload("res://scripts/navigation_ennemis.gd")
const MARGE_M := 0.7
const EN_RETARD_S := 0.15
const ATTAQUES := ["coup_puissant", "lancer_poignards"]

var maladresse := 0.0
var tirage := RandomNumberGenerator.new()
## Les rangs des bûchers, dans l'ordre où il y va.
var ordre: Array = [0, 2, 3, 4, 5, 6]

var _heros: CharacterBody3D
var _combat: Node
var _lieu: Node3D
var _porteur: Node
var _navigation: Node
var _touches := {}
var _chemin := PackedVector3Array()
var _point := 0
var _but := Vector3.INF
var _bloque := 0.0
var _vu := {}            # garde -> [coup en cours jugé, en retard]


func _init(heros: CharacterBody3D, lieu: Node3D) -> void:
	_heros = heros
	_combat = heros.get_node("CombatJoueur")
	_lieu = lieu
	_porteur = Porteur.de(heros)
	_navigation = Navigation.pour(lieu)
	tirage.seed = 1


func jouer() -> void:
	if not _combat.est_vivant() or _lieu.etape == "allumes":
		lacher_tout()
		return
	if _esquiver():
		return
	if _porteur.porte() == null:
		_reprendre_du_feu()
		return
	if _lieu.reste <= 0.0:
		_courir_a(_le_feu_le_plus_proche(), 3.6)
		return
	for rang: int in ordre:
		var bucher: Node3D = _lieu.buchers[rang]
		if not bucher.allume:
			if _courir_a(bucher.global_position, 2.4):
				_tenir_bon(bucher)
			return


# Le bois prend : il reste contre lui et rend les coups.
func _tenir_bon(bucher: Node3D) -> void:
	if bucher.garde == null or not is_instance_valid(bucher.garde) or not bucher.garde.est_vivant():
		return
	if bucher.garde.global_position.distance_to(_heros.global_position) < 6.0:
		_frapper(bucher.garde)


func _reprendre_du_feu() -> void:
	if _lieu.torche.visible and _lieu.torche.libre() and _lieu.reste > 4.0:
		if _courir_a(_lieu.torche.global_position, 2.0):
			_lieu.torche.zone.clic_droit()
		return
	for bucher: Node3D in _lieu.buchers:
		if bucher.global_position == _le_feu_le_plus_proche() and _courir_a(bucher.global_position, 3.0):
			bucher.get_node("ZoneACliquer").clic_droit()


func _le_feu_le_plus_proche() -> Vector3:
	var mieux: Vector3 = _lieu.buchers[int(_lieu.fiche["premier"])].global_position
	for bucher: Node3D in _lieu.buchers:
		if bucher.allume and bucher.global_position.distance_to(_heros.global_position) < mieux.distance_to(_heros.global_position):
			mieux = bucher.global_position
	return mieux


func _frapper(garde: CharacterBody3D) -> void:
	_heros.get_node("Ciblage").choisir(garde)
	var vers := garde.global_position - _heros.global_position
	_heros.cap = atan2(vers.x, vers.z)
	for id: String in ATTAQUES:
		if _combat.recharge_restante(id) <= 0.0 and not _combat.en_action() and _combat.lancer(id):
			return


# --- Éviter --------------------------------------------------------------------------------

func _esquiver() -> bool:
	for bucher: Node3D in _lieu.buchers:
		if not is_instance_valid(bucher.garde) or not bucher.garde.est_vivant():
			continue
		var coup: Node = bucher.garde.get_node("CoupDeGarde")
		var reste: float = coup.tombe_dans()
		if reste == INF:
			_vu.erase(bucher)
			continue
		if not _vu.has(bucher):
			_vu[bucher] = tirage.randf() < maladresse
		if _vu[bucher] and reste > EN_RETARD_S or not _dessous(coup, _heros.global_position):
			continue
		var sens := _sortie(coup)
		_heros.cap = atan2(sens.x, sens.z)
		tenir("avancer", true)
		if reste < 0.35:
			_combat.lancer("dash")
		_but = Vector3.INF  # il recalcule sa route
		return true
	return false


func _dessous(coup: Node, point: Vector3) -> bool:
	for sens: Vector3 in [Vector3.ZERO, Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]:
		if coup.touche(point + sens * MARGE_M):
			return true
	return false


func _sortie(coup: Node) -> Vector3:
	var choix: Vector3 = _heros.devant()
	var mieux := INF
	for i in 16:
		var sens := Vector3.BACK.rotated(Vector3.UP, i * TAU / 16.0)
		for pas in range(1, 14):
			if not _dessous(coup, _heros.global_position + sens * (pas * 0.5)):
				if pas < mieux:
					mieux = pas
					choix = sens
				break
	return choix


# --- Courir --------------------------------------------------------------------------------

func tenir(action: String, tenue: bool) -> void:
	if _touches.get(action, false) == tenue:
		return
	_touches[action] = tenue
	if tenue:
		Input.action_press(action)
	else:
		Input.action_release(action)


func lacher_tout() -> void:
	for action: String in _touches:
		tenir(action, false)


## Vrai quand il est à [param pres] mètres de [param point].
func _courir_a(point: Vector3, pres: float) -> bool:
	if _a_plat(point) <= pres:
		tenir("avancer", false)
		return true
	if _but.distance_to(point) > 1.0:
		_but = point
		_chemin = _navigation.chemin(_heros.global_position, point)
		_point = 0
	while _point < _chemin.size() - 1 and _a_plat(_chemin[_point]) < 1.2:
		_point += 1
	var vise := _chemin[_point] if _point < _chemin.size() and _a_plat(point) > 5.0 else point
	var vers := vise - _heros.global_position
	_heros.cap = atan2(vers.x, vers.z)
	tenir("avancer", true)
	# Coincé contre un tronc : un saut, et une autre route.
	var allure: Vector3 = _heros.get_real_velocity()
	_bloque = _bloque + 1.0 / 60.0 if Vector2(allure.x, allure.z).length() < 1.5 else 0.0
	if _bloque > 0.4:
		_bloque = 0.0
		_but = Vector3.INF
		_combat.lancer("dash")
	return false


func _a_plat(point: Vector3) -> float:
	return Vector2(point.x - _heros.global_position.x, point.z - _heros.global_position.z).length()
