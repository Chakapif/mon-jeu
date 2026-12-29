extends RefCounted
## =============================================================================
## juge_dragons.gd — Un coup reçu était-il juste ? Pour les tests
## =============================================================================
## Très dur, oui, mais une mort s'explique toujours. Pour chaque zone au sol, il
## retient depuis quand elle se voit et si, quand elle a paru, on pouvait encore en
## sortir à temps : en courant, sans traverser un feu, vers un point hors de toutes
## les zones. Un coup est juste s'il était annoncé et qu'une sortie existait.
##   juge.regarder(delta)       à chaque image, avant de jouer
##   juge.expliquer("souffle")  {"juste", "suite", "texte"} ; « suite » : pas de sortie
##                              parce qu'un coup d'avant l'étourdissait encore
## Il compte aussi les zones et les feux présents en même temps.

const Etourdissement := preload("res://scripts/etourdissement.gd")
const REACTION := 0.35       # s : le temps de voir
const COURSE := 10.0         # m/s : le héros
const ANNONCE_MIN := 0.6     # s : en dessous, on ne peut pas réagir
const LOIN := 30.0           # m
const ENSUITE := 0.6         # s : une zone qui frappe plus tard que ça après se fuit ensuite
const NOMS := { "piqué": "pique", "météorite": "météorite", "griffes": "griffes",
	"souffle": "cethiel", "charge": "cethiel", "coup de pied": "cethiel" }

var zones_max := 0
var zones_somme := 0.0
var feux_max := 0
var feux_somme := 0.0

var _pilote                  # pilote_dragons.gd : il sait lire les zones
var _duel: Node
var _temps := 0.0
var _vues := {}              # nom -> {"depuis", "sortie", "dedans"}


func _init(pilote, duel: Node) -> void:
	_pilote = pilote
	_duel = duel


func commencer() -> void:
	zones_max = 0
	zones_somme = 0.0
	feux_max = 0
	feux_somme = 0.0
	_vues.clear()


func regarder(delta: float) -> void:
	_temps += delta
	var zones: Array = _pilote._zones()
	var allumes := 0
	var annonces := 0
	for feu in _duel._feux():
		if _duel.attaques._horloge < feu.debut:
			annonces += 1
		else:
			allumes += 1
	zones_max = maxi(zones_max, zones.size() + annonces)
	zones_somme += (zones.size() + annonces) * delta
	feux_max = maxi(feux_max, allumes)
	feux_somme += allumes * delta
	for zone: Array in zones:
		if not _vues.has(zone[0]):
			_fermer_les_autres(zones, zone[0])
			_vues[zone[0]] = {"depuis": _temps, "sortie": _sortie(zones, zone[2]), "etourdi": _reste_etourdi() > 0.0}
		_vues[zone[0]]["vue"] = _temps


# Une zone de plus : ferme-t-elle la sortie d'une autre, qu'on pouvait encore fuir ?
func _fermer_les_autres(zones: Array, nouvelle: String) -> void:
	var avant := zones.filter(func(z: Array) -> bool: return z[0] != nouvelle)
	for zone: Array in avant:
		if _vues.has(zone[0]) and _sortie(avant, zone[2]) >= 0.0 and _sortie(zones, zone[2]) < 0.0:
			_vues[zone[0]]["fermee"] = nouvelle


func expliquer(attaque: String) -> Dictionary:
	if attaque in ["mur de feu", "flammes du piqué"]:
		return _expliquer_le_feu()
	var zone := {}
	for nom: String in _vues:
		if nom.begins_with(NOMS.get(attaque, attaque)) and _temps - _vues[nom]["vue"] < 0.1:
			if zone.is_empty() or _vues[nom]["depuis"] < zone["depuis"]:
				zone = _vues[nom]
	if zone.is_empty():
		return {"juste": false, "suite": false, "texte": "aucune zone vue"}
	var annonce: float = _temps - zone["depuis"]
	var juste: bool = annonce >= ANNONCE_MIN and zone["sortie"] >= 0.0 and not zone.has("fermee")
	# Étourdi par un coup qu'on pouvait éviter, on prend le suivant : la suite d'une erreur.
	return {"juste": juste, "suite": not juste and annonce >= ANNONCE_MIN and zone["etourdi"],
		"texte": "annoncé %.1f s avant, %s%s%s" % [annonce,
			"sortie à %.0f m" % zone["sortie"] if zone["sortie"] >= 0.0 else "AUCUNE SORTIE",
			", étourdi quand la zone a paru" if zone["etourdi"] else "",
			", sortie FERMÉE ensuite par %s" % zone["fermee"].get_slice(" ", 0) if zone.has("fermee") else ""]}


# Un feu ne bouge pas : il suffit qu'on l'ait vu avant.
func _expliquer_le_feu() -> Dictionary:
	var ici: Vector3 = _duel.joueur.global_position
	var depuis := -1.0
	for feu in _duel._feux():
		if feu.menace(ici, _duel.attaques._horloge, 0.5):
			depuis = maxf(depuis, _duel.attaques._horloge - feu.debut)
	var pose: float = float(_duel.attaques.reglages["mur_boss"]["annonce_s"])
	return {"juste": depuis >= 0.0, "suite": false, "texte": "feu allumé depuis %.1f s, annoncé %.1f s avant%s" % [depuis, pose,
		", encore étourdi" if _reste_etourdi() > 0.0 else ""]}


# Mètres jusqu'à la place sûre la plus proche atteignable en [param secondes] ; -1 : aucune.
func _sortie(zones: Array, secondes: float) -> float:
	var ici: Vector3 = _duel.joueur.global_position
	var temps := secondes - maxf(REACTION, _reste_etourdi())
	var espace = _duel.espace
	var plus_pres := -1.0
	for i in espace.directions:
		var libre: float = espace.libre[i]
		var loin := 0.0
		while loin <= minf(libre, LOIN) and loin <= maxf(temps, 0.0) * COURSE:
			var point: Vector3 = ici + espace.sens(i) * loin
			if not zones.any(func(z: Array) -> bool: return z[2] < secondes + ENSUITE and z[1].call(point)):
				if plus_pres < 0.0 or loin < plus_pres:
					plus_pres = loin
				break
			loin += 0.5
	return plus_pres


func _reste_etourdi() -> float:
	return _duel.joueur.get_node(Etourdissement.NOM).restant if Etourdissement.est_etourdi(_duel.joueur) else 0.0
