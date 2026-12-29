extends RefCounted
## =============================================================================
## pilote_etoile.gd — Un joueur appliqué face au gardien de l'étoile, pour les tests
## =============================================================================
## Il joue avec les vraies touches et les vraies capacités, un temps de réaction humain, et
## ne lit que ce qu'un joueur voit : la zone au sol, sa couleur, les étoiles qui tombent.
##     var pilote := Pilote.new(heros, gardien)
##     pilote.jouer(delta)        à chaque image physique
##     pilote.lacher_tout()       à la fin
## « style » : "applique", ou "fonce" (il frappe sans regarder : il doit perdre).

const REACTION := 0.35
const PARE_AVANT := 0.4    # il lève son bouclier quand le coup arrive dans ce temps
const COURSE := 9.0        # m/s : ce qu'il compte pour sortir d'une zone
const MARGE := 0.6         # m : au-delà du bord
const CONTACT := 2.0       # m : d'où il frappe
const DASH_M := 6.0

var style := "applique"
## Part des coups où il se trompe.
var rate := 0.0
var hasard := RandomNumberGenerator.new()
var pares := 0
var sorties := 0

var _heros: CharacterBody3D
var _combat: Node
var _lui: CharacterBody3D
var _coup := {}
var _depuis := 0.0     # secondes depuis qu'il voit ce coup
var _se_trompe := false
var _leve := false
var _sortie := Vector3.INF


func _init(heros: CharacterBody3D, gardien: CharacterBody3D, comment := "applique") -> void:
	_heros = heros
	_combat = heros.get_node("CombatJoueur")
	_lui = gardien
	style = comment


func lacher_tout() -> void:
	Input.action_release("avancer")


func jouer(delta: float) -> void:
	lacher_tout()
	if not is_instance_valid(_lui) or not _combat.est_vivant() or not _lui.est_vivant():
		return
	var ciblage := _heros.get_node("Ciblage")
	if ciblage.cible_actuelle() != _lui:
		ciblage.attaquer(_lui)
	if not is_same(_coup, _lui.coup):
		_coup = _lui.coup
		_depuis = 0.0
		_leve = false
		_se_trompe = hasard.randf() < rate
	_depuis += delta
	if style == "applique" and _se_garder():
		return
	_frapper()


# Vrai s'il est occupé à éviter ou à parer.
func _se_garder() -> bool:
	var vu: bool = not _coup.is_empty() and _depuis >= REACTION and not _se_trompe
	if vu and _coup["parable"] and _coup["forme"] != "etoiles":
		if not _leve and _lui._annonce <= PARE_AVANT and _lui.touche(_heros.global_position):
			_regarder(_lui.global_position)
			_leve = _combat.lancer("blocage")
			if _leve:
				pares += 1
		if _leve:
			_regarder(_lui.global_position)
			return true
		if _combat.recharge_restante("blocage") <= 0.0:
			return false
	var zones := _zones(vu)
	if not _touche(zones, _heros.global_position):
		_sortie = Vector3.INF
		return false
	if _sortie == Vector3.INF or _touche(zones, _sortie):
		_sortie = _point_sur(zones)
		sorties += 1
	if _sortie == Vector3.INF:
		return false
	_regarder(_sortie)
	Input.action_press("avancer")
	var loin := _a_plat(_sortie - _heros.global_position).length()
	if loin / COURSE > _reste(zones) - 0.1 and _combat.recharge_restante("dash") <= 0.0:
		_combat.lancer("dash")
	return true


# Ce qui va tomber : [ce qui dit si un point est touché, secondes avant].
func _zones(vu: bool) -> Array:
	var zones := []
	if vu and _coup["forme"] != "etoiles":
		zones.append([_lui.touche, _lui._annonce])
	for noeud: Node in _lui.get_parent().get_children():
		if noeud.has_method("dans_la_zone") and "reglages" in noeud and noeud.etape == noeud.Etape.ANNONCE \
				and noeud.temps >= REACTION:
			zones.append([noeud.dans_la_zone, float(noeud.reglages["annonce_s"]) - noeud.temps])
	return zones


static func _touche(zones: Array, point: Vector3) -> bool:
	return zones.any(func(zone: Array) -> bool: return zone[0].call(point))


static func _reste(zones: Array) -> float:
	return zones.reduce(func(court: float, zone: Array) -> float: return minf(court, zone[1]), INF)


# Le plus proche point hors de toutes les zones, un peu au-delà du bord.
func _point_sur(zones: Array) -> Vector3:
	var ici := _heros.global_position
	for loin: float in [1.0, 2.0, 3.0, 4.0, 5.0, 6.0, 7.5, 9.0]:
		for i in 16:
			var vers := Vector3.FORWARD.rotated(Vector3.UP, i * TAU / 16.0)
			if not _touche(zones, ici + vers * loin) and not _touche(zones, ici + vers * (loin + MARGE)):
				return ici + vers * (loin + MARGE)
	return Vector3.INF


func _frapper() -> void:
	var loin: float = _a_plat(_lui.global_position - _heros.global_position).length() - _lui.rayon_corps
	_regarder(_lui.global_position)
	if loin > CONTACT:
		Input.action_press("avancer")
		if loin > 7.0:
			for sort: String in ["foudre", "boule_de_feu"]:
				if _combat.recharge_restante(sort) <= 0.0 and not _combat.incante():
					_combat.lancer(sort)
		return
	for coup: String in ["coup_puissant", "coup_rapide"]:
		if _combat.recharge_restante(coup) <= 0.0 and _combat.lancer(coup):
			return


func _regarder(point: Vector3) -> void:
	var vers := _a_plat(point - _heros.global_position)
	if vers.length() > 0.1:
		_heros.cap = atan2(vers.x, vers.z)


static func _a_plat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)
