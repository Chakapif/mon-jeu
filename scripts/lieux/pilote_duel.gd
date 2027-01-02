extends RefCounted
## =============================================================================
## pilote_duel.gd — Un joueur appliqué face au chevalier du pont, pour les tests
## =============================================================================
## Il joue avec les vraies touches et les vraies capacités, un temps de réaction humain,
## et ne lit que ce qu'un joueur voit : la couleur de la lame, la zone au sol, la posture.
##     var pilote := Pilote.new(heros, lieu)
##     pilote.jouer(delta)        à chaque image physique
## « style » : "epee", "arc" (l'arc en main, à sa distance, il pare et s'écarte comme à l'épée),
## "sorts" (ne s'approche que pour finir), "hasard" (frappe sans regarder),
## "fuite" (recule toujours). Les deux derniers doivent perdre.

const REACTION := 0.35
const TOUCHES := ["avancer", "reculer", "pas_gauche", "pas_droite"]
const PARE_AVANT := 0.42   # il lève son bouclier quand le coup arrive dans ce temps
const DASH_M := 4.5        # ce que son dash parcourt : jamais vers un trou
const MARGE := 0.7         # m : jusqu'où il s'écarte du bord d'une zone
const ARC_M := [5.0, 9.0]  # à l'arc : ni trop près, ni hors de portée de ses tirs

var reaction := REACTION
## Sa main tremble : écart-type, en secondes, de sa réaction et de son bouclier.
var tremble := 0.09
## Part des coups où il se trompe.
var rate := 0.0
var style := "epee"
var hasard := RandomNumberGenerator.new()

var _heros: CharacterBody3D
var _combat: Node
var _lieu: Node3D
var _temps := 0.0
var _vu := 0             # combien de coups il a vus commencer
var _vu_a := 0.0
var _reagit := REACTION  # pour le coup en cours
var _pare_a := PARE_AVANT
var _se_trompe := false
var _sortie := Vector3.INF
var _sens := 1.0
var _pas := 0.0


func _init(heros: CharacterBody3D, lieu: Node3D, comment := "epee") -> void:
	_heros = heros
	_combat = heros.get_node("CombatJoueur")
	_lieu = lieu
	style = comment


static func tout_relacher() -> void:
	for touche: String in TOUCHES:
		Input.action_release(touche)


func jouer(delta: float) -> void:
	_temps += delta
	tout_relacher()
	var lui: Node3D = _lieu.chevalier
	if lui == null or not _combat.est_vivant():
		return
	if not lui.en_duel():
		if _lieu.etape == "garde":
			_marcher_vers(_lieu.to_global(Vector3.UP * 2.0))
		return
	if _descendre_de_la_dalle():
		return
	if lui.historique.size() != _vu:
		_vu = lui.historique.size()
		_vu_a = _temps
		_sortie = Vector3.INF
		_se_trompe = hasard.randf() < rate
		_reagit = maxf(hasard.randfn(reaction, tremble), 0.2)
		_pare_a = hasard.randfn(PARE_AVANT, tremble)
	var ciblage := _heros.get_node("Ciblage")
	if ciblage.cible_actuelle() != lui:
		ciblage.attaquer(lui)
	match style:
		"fuite":
			_fuir(lui)
		"hasard":
			_frapper(lui)
		_:
			_se_battre(delta, lui)


# Elle tremble sous lui : il file sur la plus proche qui tient.
func _descendre_de_la_dalle() -> bool:
	var ici := _heros.global_position
	if not _lieu.pont.est_un_trou(ici, 0.2):
		return false
	_faire_face(_lieu.pont.solide_pres_de(ici))
	Input.action_press("avancer")
	return true


func _se_battre(delta: float, lui: Node3D) -> void:
	var leve: bool = lui.duel == lui.Duel.LEVE and _temps - _vu_a >= _reagit and not _se_trompe
	if leve and lui._se_pare():
		_faire_face(lui.global_position)
		if lui._annonce - lui._depuis <= _pare_a:
			_combat.lancer("blocage")
			return
	elif leve and _sortir_de_la_zone(lui):
		return
	if lui.duel == lui.Duel.OUVERT:
		_frapper(lui)
	elif lui.duel == lui.Duel.GARDE:
		_tourner_autour(delta, lui)  # frapper sa garde ne sert à rien
	elif style == "epee" and not (leve and not lui._se_pare() and lui._est_dans_la_zone(_heros)):
		_frapper(lui, leve)
	else:
		_faire_face(lui.global_position)


# Il choisit une fois le point sûr le plus proche et y court ; au dash s'il est pressé.
func _sortir_de_la_zone(lui: Node3D) -> bool:
	if not lui._est_dans_la_zone(_heros):
		return _sortie != Vector3.INF and _a_plat(_sortie - _heros.global_position).length() > 0.5 and _courir_a(_sortie)
	if _sortie == Vector3.INF:
		_sortie = _point_sur(lui)
	_marcher_vers(_sortie)
	var reste: float = lui._annonce - lui._depuis
	var chemin := _a_plat(_sortie - _heros.global_position).length()
	var bout := _heros.global_position + _a_plat(_sortie - _heros.global_position).normalized() * DASH_M
	if chemin / 10.0 > reste - 0.12 and _lieu.pont.libre(_heros.global_position, bout) and _combat.recharge_restante("dash") == 0.0:
		_combat.lancer("dash")
	return true


func _courir_a(point: Vector3) -> bool:
	_marcher_vers(point)
	return true


func _point_sur(lui: Node3D) -> Vector3:
	var meilleur := _heros.global_position
	var court := INF
	var avant := _heros.global_position
	for i in 24:
		for loin: float in [1.0, 2.0, 3.0, 4.0, 5.0]:
			var vers := Vector3.FORWARD.rotated(Vector3.UP, i * TAU / 24.0)
			var point := avant + vers * loin
			var ici := _lieu.to_local(point)
			if absf(ici.z) > 2.9 or absf(ici.x) > 13.5 or loin >= court or not _lieu.pont.libre(avant, point):
				continue
			_heros.global_position = point
			var sur: bool = not lui._est_dans_la_zone(_heros)
			_heros.global_position = point + vers * MARGE
			sur = sur and not lui._est_dans_la_zone(_heros)
			if sur:
				court = loin
				meilleur = point + vers * MARGE * 0.5
	_heros.global_position = avant
	return meilleur


static func _dure(sort: String, loin: float) -> float:
	var fiche := Catalogue.obtenir_capacite(sort)
	return float(fiche.get("incantation_s", 0.0)) + float(fiche.get("delai_impact", 0.0)) \
		+ loin / float(fiche.get("vitesse_projectile", 1000.0)) + 0.1


func _frapper(lui: Node3D, prudent := false) -> void:
	var loin := _a_plat(lui.global_position - _heros.global_position).length()
	if style == "arc":
		_tirer(lui, loin)
		return
	if style == "sorts":
		_faire_face(lui.global_position)
		if _combat.incante():
			return
		for sort: String in ["foudre", "boule_de_feu", "lancer_poignards"]:
			# Il sait ce que durent ses sorts : arrivé après l'ouverture, il serait dévié.
			if _dure(sort, loin) > lui._reste:
				continue
			if _combat.recharge_restante(sort) == 0.0 and _combat.lancer(sort):
				return
	if loin > 1.9 and not prudent:
		_marcher_vers(lui.global_position)
	else:
		_faire_face(lui.global_position)
	if loin <= 2.4:
		for coup: String in ["coup_puissant", "coup_rapide"]:
			if _combat.recharge_restante(coup) == 0.0 and _combat.lancer(coup):
				return


# À l'arc : à sa distance, il tire ce qui arrive avant que la garde se referme.
func _tirer(lui: Node3D, loin: float) -> void:
	if loin > ARC_M[1]:
		_marcher_vers(lui.global_position)
		return
	_faire_face(lui.global_position)
	if _combat.incante():
		return
	for tir: String in ["tir_puissant", "fleche_explosive", "tir_rapide"]:
		if _dure(tir, loin) <= lui._reste and _combat.recharge_restante(tir) == 0.0 and _combat.lancer(tir):
			return


# Il reste à sa distance et se décale, sans quitter le milieu du pont.
func _tourner_autour(delta: float, lui: Node3D) -> void:
	_faire_face(lui.global_position)
	var ecart := _a_plat(lui.global_position - _heros.global_position).length()
	_pas -= delta
	if _pas <= 0.0:
		_pas = 0.8
		_sens = -signf(_lieu.to_local(_heros.global_position).z)
	if ecart > (ARC_M[0] + 1.0 if style == "arc" else 4.0):
		_marcher_vers(lui.global_position)
	elif absf(_lieu.to_local(_heros.global_position).z) > 1.5:
		_marcher_vers(_lieu.to_global(_lieu.to_local(_heros.global_position) * Vector3(1.0, 1.0, 0.0)))


func _fuir(lui: Node3D) -> void:
	var ici := _lieu.to_local(_heros.global_position)
	var cote := signf(ici.x - _lieu.to_local(lui.global_position).x)
	if absf(ici.x) < 13.0 or signf(ici.x) != cote:
		_marcher_vers(_lieu.to_global(Vector3((cote if cote != 0.0 else 1.0) * 13.5, ici.y, 0.0)))


static func _a_plat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)


func _faire_face(point: Vector3) -> void:
	var vers := _a_plat(point - _heros.global_position)
	if vers.length() > 0.1:
		_heros.cap = atan2(vers.x, vers.z)


# Il voit les trous, et les contourne.
func _marcher_vers(point: Vector3) -> void:
	point = _lieu.pont.chemin(_heros.global_position, point)
	if _a_plat(point - _heros.global_position).length() < 0.05:
		return
	_faire_face(point)
	Input.action_press("avancer")
