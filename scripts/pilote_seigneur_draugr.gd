extends RefCounted
## =============================================================================
## pilote_seigneur_draugr.gd — Un duel appliqué contre le seigneur draugr, pour les tests
## =============================================================================
## Il se bat comme le pilote du grand siège (grand_siege/pilote.gd), à la même vitesse et avec
## les mêmes sorts : il voit venir les coups levés (« esquive » : la part qu'il voit à temps,
## après « reaction_s »), fait un pas hors de leur portée, et frappe au contact entre deux.
## Contre la charge (charge_parable.gd) : il la pare (« pare_la_charge ») en levant son
## bouclier juste avant qu'elle arrive, sinon il fait un pas de côté.
##   var pilote := Pilote.new(heros, seigneur)
##   pilote.jouer(delta)         à chaque image physique

const VITESSE := 10.0
const CONTACT := 2.6         # m : à portée d'épée
const DE_PRES := ["coup_puissant", "lancer_poignards"]
const PARER_A_M := 3.2       # m : il lève son bouclier quand la charge est à cette distance
const COTE_M := 3.6          # m : son pas de côté devant une charge

var reaction_s := 0.22
var esquive := 0.9
var pause_s := 0.12
var pare_la_charge := 0.5
var partis := {}

var _heros: CharacterBody3D
var _combat: Node
var _chef: CharacterBody3D
var _hasard := RandomNumberGenerator.new()
var _vu := -1.0           # secondes avant de réagir au coup levé en cours ; -2 : vu trop tard
var _charge := {}         # ce qu'il a décidé pour la charge en cours
var _attend := 0.0


func _init(heros: CharacterBody3D, chef: CharacterBody3D, graine := 1) -> void:
	_heros = heros
	_combat = heros.get_node("CombatJoueur")
	_chef = chef
	_hasard.seed = graine


func jouer(delta: float) -> void:
	if not is_instance_valid(_combat) or not _combat.est_vivant() or not is_instance_valid(_chef) or not _chef.est_vivant():
		return
	_attend = maxf(_attend - delta, 0.0)
	var vers := _regarder()
	var charge := _chef.get_node_or_null("ChargeParable")
	if charge != null and charge.menace():
		_contre_la_charge(charge, delta)
		return
	_charge = {}
	if _coup_leve():
		if _vu == -1.0:
			_vu = reaction_s if _hasard.randf() < esquive else -2.0
		if _vu >= 0.0:
			_vu = maxf(_vu - delta, 0.0)
			if _vu == 0.0:
				_s_eloigner(delta)
			return
	else:
		_vu = -1.0
	if vers.length() > CONTACT:
		_heros.global_position += vers.normalized() * minf(VITESSE * delta, vers.length() - 1.4)
	elif _attend <= 0.0 and not _combat.en_action():
		_lancer(DE_PRES)


# Un coup levé : le cercle du gros coup, ou l'élan d'un coup simple.
func _coup_leve() -> bool:
	var geste := _chef.get_node_or_null("CoupAnnonce")
	return _chef._impact_dans >= 0.0 or geste != null and geste.annonce > 0.0


func _s_eloigner(delta: float) -> void:
	var geste := _chef.get_node_or_null("CoupAnnonce")
	var portee := CONTACT + 0.6
	if geste != null and geste.annonce > 0.0:
		portee = float(geste.fiche["devant_m"]) + float(geste.fiche["rayon_m"]) + 0.4
	var loin := (_heros.global_position - _chef.global_position) * Vector3(1, 0, 1)
	if loin.length() < portee:
		_heros.global_position += loin.normalized() * VITESSE * delta


func _contre_la_charge(charge: Node, delta: float) -> void:
	if _charge.is_empty():
		_charge = {"pare": _hasard.randf() < pare_la_charge, "cote": 1.0 if _hasard.randf() < 0.5 else -1.0, "fait": 0.0}
	if not charge.fonce():
		return  # il gronde : on attend de voir où il part
	var ecart := (_heros.global_position - _chef.global_position) * Vector3(1, 0, 1)
	if _charge["pare"]:
		if ecart.length() < PARER_A_M and not _combat.bouclier_leve():
			_lancer(["blocage"])
		return
	if _charge["fait"] < COTE_M:
		var cote: Vector3 = charge.sens.cross(Vector3.UP) * float(_charge["cote"])
		var pas := minf(VITESSE * delta, COTE_M - float(_charge["fait"]))
		_heros.global_position += cote * pas
		_charge["fait"] = float(_charge["fait"]) + pas


func _regarder() -> Vector3:
	_heros.get_node("Ciblage").choisir(_chef)
	var vers := (_chef.global_position - _heros.global_position) * Vector3(1, 0, 1)
	_combat.regarder(vers.normalized() if vers.length() > 0.05 else Vector3.FORWARD)
	return vers


func _lancer(sorts: Array) -> bool:
	for sort: String in sorts:
		if _combat.recharge_restante(sort) == 0.0 and _combat.lancer(sort):
			partis[sort] = partis.get(sort, 0) + 1
			_attend = pause_s
			return true
	return false
