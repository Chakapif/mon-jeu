extends RefCounted
## =============================================================================
## pilote_feux.gd — Un coureur appliqué, pour les tests et les images des feux d'alarme
## =============================================================================
## Il joue avec les vraies touches et suit la carte des chemins. Il prend la torche au
## brasero, la porte aux seuls bûchers qui ne répondent pas tout seuls, sort des coups
## annoncés, et abat en chemin ceux qui le poursuivent. Sa
## flamme morte devant des gardes, il s'en débarrasse avant d'aller en rechercher une.
##   var pilote := Pilote.new(heros, feux)
##   pilote.maladresse = 0.5     part des coups annoncés qu'il voit trop tard
##   pilote.jouer()              à chaque image physique

const Porteur := preload("res://scripts/lieux/porteur.gd")
const Navigation := preload("res://scripts/navigation_ennemis.gd")
const Calques := preload("res://scripts/calques.gd")
const MARGE_M := 0.7
const SUIT_M := 7.0
const EN_RETARD_S := 0.15
const ATTAQUES := ["coup_puissant", "lancer_poignards"]

var maladresse := 0.0
var tirage := RandomNumberGenerator.new()

var _heros: CharacterBody3D
var _combat: Node
var _lieu: Node3D
var _porteur: Node
var _navigation: Node
var _touches := {}
var _chemin := PackedVector3Array()
var _point := 0
var _but := Vector3.INF
var _ecart_s := 0.0  # le pas de côté qui reste à faire
var _cote := 1.0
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
	if not _combat.est_vivant() or _lieu.etape == "complete":
		lacher_tout()
		return
	if _esquiver():
		return
	var gene := _qui_le_suit()
	if gene != null:  # ceux du chemin : traînés jusqu'au bûcher, ils empêchent le bois de prendre
		if _courir_a(gene.global_position, 1.9):
			_frapper(gene)
		return
	if not _lieu.vive and _combattre():
		return
	if _porteur.porte() == null:
		_reprendre_du_feu()
		return
	if not _lieu.vive:
		_courir_a(_le_feu_le_plus_proche(), 3.6)
		return
	for rang: int in _lieu.buchers.size():
		var bucher: Node3D = _lieu.buchers[rang]
		if bucher.allume or not _lieu.fiche["buchers"][rang].get("a_la_torche", false):
			continue
		if _courir_a(bucher.global_position, 2.4):
			_tenir_bon(bucher)
		return
	tenir("avancer", false)


# Le bois prend : il reste contre lui et rend les coups.
func _tenir_bon(bucher: Node3D) -> void:
	for garde: Variant in bucher.gardes:
		if is_instance_valid(garde) and garde.est_vivant() and garde.global_position.distance_to(_heros.global_position) < 6.0:
			_frapper(garde)
			return


# L'ennemi le plus proche qui le poursuit, à moins de SUIT_M, gardes mis à part ; null : personne.
func _qui_le_suit() -> CharacterBody3D:
	var gardes := _gardes()
	var mieux: CharacterBody3D = null
	var pres := SUIT_M
	for ennemi: Node in _lieu.get_tree().get_nodes_in_group("ennemis"):
		if not ennemi is CharacterBody3D or ennemi in gardes or not ennemi.has_method("est_vivant") or not ennemi.est_vivant() \
				or ennemi.get("etat") == null or not ennemi.etat in [ennemi.Etat.POURSUITE, ennemi.Etat.ATTAQUE, ennemi.Etat.TOUCHE]:
			continue
		var loin: float = ennemi.global_position.distance_to(_heros.global_position)
		if loin < pres and _voit(ennemi):
			pres = loin
			mieux = ennemi
	return mieux


# Rien du décor entre eux : un poignard lancé à travers la colline ne touche personne.
func _voit(qui: Node3D) -> bool:
	var rayon := PhysicsRayQueryParameters3D.create(_heros.global_position + Vector3.UP * 1.2, qui.global_position + Vector3.UP * 1.2, Calques.DECOR)
	return _heros.get_world_3d().direct_space_state.intersect_ray(rayon).is_empty()


func _combattre() -> bool:
	for garde: Node3D in _gardes():
		if garde.global_position.distance_to(_heros.global_position) < 14.0:
			if _courir_a(garde.global_position, 1.9):
				_frapper(garde)
			return true
	return false


func _reprendre_du_feu() -> void:
	if _lieu.torche.visible and _lieu.torche.libre() and _lieu.vive:
		if _courir_a(_lieu.torche.global_position, 2.0):
			_lieu.torche.zone.clic_droit()
		return
	for feu: Node3D in [_lieu.source] + _lieu.buchers:
		if feu.global_position == _le_feu_le_plus_proche() and _courir_a(feu.global_position, 2.8):
			feu.get_node("ZoneACliquer").clic_droit()


func _le_feu_le_plus_proche() -> Vector3:
	var mieux: Vector3 = _lieu.source.global_position
	for bucher: Node3D in _lieu.buchers:
		if bucher.allume and absf(bucher.global_position.y - _heros.global_position.y) < 14.0 and bucher.global_position.distance_to(_heros.global_position) < mieux.distance_to(_heros.global_position):
			mieux = bucher.global_position
	return mieux


func _frapper(garde: CharacterBody3D) -> void:
	if not _voit(garde):
		_courir_a(garde.global_position, 0.5)  # derrière la pente : on y va, on ne tire pas dedans
		return
	_heros.get_node("Ciblage").choisir(garde)
	var vers := garde.global_position - _heros.global_position
	_heros.cap = atan2(vers.x, vers.z)
	for id: String in ATTAQUES:
		if _combat.recharge_restante(id) <= 0.0 and not _combat.en_action() and _combat.lancer(id):
			return


# --- Éviter --------------------------------------------------------------------------------

func _esquiver() -> bool:
	for garde: Node3D in _gardes():
		var coup: Node = garde.get_node("CoupDeGarde")
		var reste: float = coup.tombe_dans()
		if reste == INF:
			_vu.erase(garde)
			continue
		if not _vu.has(garde):
			_vu[garde] = tirage.randf() < maladresse
		if _vu[garde] and reste > EN_RETARD_S or not _dessous(coup, _heros.global_position):
			continue
		var sens := _sortie(coup)
		_heros.cap = atan2(sens.x, sens.z)
		tenir("avancer", true)
		if reste < 0.35:
			_combat.lancer("dash")
		_but = Vector3.INF  # il recalcule sa route
		return true
	return false


func _gardes() -> Array:
	var debout := []
	for bucher: Node3D in _lieu.buchers:
		debout.append_array(bucher.gardes.filter(func(g: Variant) -> bool: return is_instance_valid(g) and g.est_vivant()))
	return debout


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
	if _ecart_s > 0.0:
		_ecart_s -= 1.0 / 60.0
		_heros.cap += _cote * 1.4
	# Coincé contre un tronc ou un bûcher : un pas de côté, un saut, et une autre route.
	var allure: Vector3 = _heros.get_real_velocity()
	_bloque = _bloque + 1.0 / 60.0 if Vector2(allure.x, allure.z).length() < 1.5 else 0.0
	if _bloque > 0.4:
		_bloque = 0.0
		var contre: KinematicCollision3D = _heros.get_last_slide_collision()
		_lieu.noter("pilote coincé en %s, contre %s, vers %s" % [_heros.global_position.snappedf(0.1),
			contre.get_collider().get_path() if contre != null and contre.get_collider() is Node else "rien", vise.snappedf(0.1)])
		_but = Vector3.INF
		_cote = -_cote
		_ecart_s = 0.5
		_combat.lancer("dash")
	return false


func _a_plat(point: Vector3) -> float:
	return Vector2(point.x - _heros.global_position.x, point.z - _heros.global_position.z).length()
