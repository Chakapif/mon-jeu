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
const Calques := preload("res://scripts/calques.gd")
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
## Secondes sans aucune menace (ni zone, ni geste d'attaque, ni feu qui s'annonce), hors
## dispute : en tout, de suite au plus, et de suite au plus à portée d'épée d'elle.
var calme := 0.0
## Combien de zones ont paru sous les pieds du joueur : ce qu'il a dû esquiver.
var visees := 0
var calme_max := 0.0
var calmes := 0               # combien de fois il a dépassé une seconde
var frappe_max := 0.0
## Toutes les 5 s : part du terrain fermée par le feu (%), mètres courus par le héros.
var fermes: Array[int] = []
var parcours: Array[int] = []
var chemin := 0.0
var coin_min := Vector2.INF
var coin_max := -Vector2.INF

## Sorties : directions libres assez loin (« sortie_m »), d'où l'on voit encore Cethiel. Le
## moins qu'il y en a eu, et les secondes passées sans aucune.
var sorties_min := 99
var sans_sortie := 0.0
var sans_sortie_quand := []   # le moment, ce qui menaçait alors, et la part fermée
var ferme_max := 0.0          # part du terrain fermée par le feu qui brûle, au plus
var trop_ferme := 0.0         # secondes au-dessus de la limite « brule_max », en tout
var annonce_max := 0.0        # la même part, avec un mur seulement annoncé : on y passe encore

var _regard := 0.0
var _calme_de_suite := 0.0
var _frappe_de_suite := 0.0
var _depuis_releve := 0.0
var _pas := 0.0
var _avant := Vector3.INF
var _pilote                  # pilote_dragons.gd : il sait lire les zones
var _duel: Node
var _temps := 0.0
var _debut := 0.0             # heure du début de ce tour
var _vues := {}              # nom -> {"depuis", "sortie", "dedans"}


func _init(pilote, duel: Node) -> void:
	_pilote = pilote
	_duel = duel


func commencer() -> void:
	zones_max = 0
	zones_somme = 0.0
	feux_max = 0
	feux_somme = 0.0
	calme = 0.0
	visees = 0
	calme_max = 0.0
	calmes = 0
	frappe_max = 0.0
	fermes.clear()
	parcours.clear()
	chemin = 0.0
	coin_min = Vector2.INF
	coin_max = -Vector2.INF
	sorties_min = 99
	sans_sortie = 0.0
	sans_sortie_quand.clear()
	ferme_max = 0.0
	trop_ferme = 0.0
	annonce_max = 0.0
	_debut = _temps
	_regard = 0.0
	_calme_de_suite = 0.0
	_frappe_de_suite = 0.0
	_depuis_releve = 0.0
	_pas = 0.0
	_avant = Vector3.INF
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
	_mesurer_le_calme(zones.size() + annonces, delta)
	_mesurer_l_espace(delta, annonces > 0)
	_regard += delta
	if _regard >= 0.5:
		var libres := _sorties_en_vue()
		sorties_min = mini(sorties_min, libres)
		if libres == 0:
			sans_sortie += _regard
			sans_sortie_quand.append("à %.1f s, %s, menacé par %s%s, %d %% fermé" % [_temps - _debut, _ou_est_il(),
				zones.map(func(z: Array) -> String: return "%s dans %.1f s" % [z[0].get_slice(" ", 0), z[2]]),
				" et un mur annoncé" if annonces > 0 else "", roundi(_duel.espace.part_brulee() * 100.0)])
		_regard = 0.0
	for zone: Array in zones:
		if not _vues.has(zone[0]):
			_fermer_les_autres(zones, zone[0])
			visees += 1 if zone[1].call(_duel.joueur.global_position) else 0
			_vues[zone[0]] = {"depuis": _temps, "sortie": _sortie(zones, _frappe_dans(zone)), "etourdi": _reste_etourdi() > 0.0}
		_vues[zone[0]]["vue"] = _temps


func _mesurer_le_calme(menaces: int, delta: float) -> void:
	var boss: Node3D = _duel.cethiel
	var attaques: Node = _duel.attaques
	var geste: bool = boss.phase in [boss.Phase.PIED, boss.Phase.RECUL, boss.Phase.SOUFFLE, boss.Phase.BALANCE,
			boss.Phase.CHARGE, boss.Phase.METEORES] or attaques.phase in [attaques.Phase.ANNONCE, attaques.Phase.PIQUE]
	if menaces > 0 or geste or _duel.en_dispute():
		_calme_de_suite = 0.0
		_frappe_de_suite = 0.0
		return
	calme += delta
	calmes += 1 if _calme_de_suite <= 1.0 and _calme_de_suite + delta > 1.0 else 0
	_calme_de_suite += delta
	calme_max = maxf(calme_max, _calme_de_suite)
	_frappe_de_suite = _frappe_de_suite + delta if boss.distance_bord(_duel.joueur.global_position) <= 2.4 else 0.0
	frappe_max = maxf(frappe_max, _frappe_de_suite)


func _mesurer_l_espace(delta: float, un_mur_annonce: bool) -> void:
	var ici: Vector3 = _duel.joueur.global_position
	if _avant != Vector3.INF:
		_pas += Vector2(ici.x - _avant.x, ici.z - _avant.z).length()
	_avant = ici
	coin_min = coin_min.min(Vector2(ici.x, ici.z))
	coin_max = coin_max.max(Vector2(ici.x, ici.z))
	var ferme: float = _duel.espace.part_brulee()
	if un_mur_annonce:
		annonce_max = maxf(annonce_max, ferme)
	else:
		ferme_max = maxf(ferme_max, ferme)
		trop_ferme += delta if ferme > float(_duel.reglages["fermer"]["brule_max"]) else 0.0
	_depuis_releve += delta
	if _depuis_releve >= 5.0:
		_depuis_releve -= 5.0
		fermes.append(roundi(_duel.espace.part_brulee() * 100.0))
		parcours.append(roundi(_pas))
		chemin += _pas
		_pas = 0.0


func _sorties_en_vue() -> int:
	var espace = _duel.espace
	var monde: PhysicsDirectSpaceState3D = _duel.joueur.get_world_3d().direct_space_state
	var boss: Node3D = _duel.cethiel
	var loin: float = _duel.reglages["fermer"]["sortie_m"]
	var nombre := 0
	for i in espace.directions:
		if espace.libre[i] < loin:
			continue
		var la: Vector3 = _duel.joueur.global_position + espace.sens(i) * loin * 0.6 + Vector3.UP * 2.0
		var trajet := PhysicsRayQueryParameters3D.create(la, boss.global_position + Vector3.UP * boss.hauteur_visee * 0.7, Calques.DECOR)
		if monde.intersect_ray(trajet).is_empty():
			nombre += 1
	return nombre


# Où est le joueur quand rien n'est libre : ce qu'il a sous les pieds, et la place sans
# compter le feu. Pour séparer un joueur enfermé d'une mesure qui se trompe.
func _ou_est_il() -> String:
	var joueur: CharacterBody3D = _duel.joueur
	var ici := joueur.global_position
	var trajet := PhysicsRayQueryParameters3D.create(ici + Vector3.UP * 0.5, ici + Vector3.DOWN * 30.0)
	trajet.exclude = [joueur.get_rid()]
	var sol := joueur.get_world_3d().direct_space_state.intersect_ray(trajet)
	var nu: PackedFloat32Array = _duel.espace.decor
	return "héros en %s, posé %s, sur %s à %.1f m sous lui, sans compter le feu %.0f à %.0f m libres" % [ici.snapped(Vector3.ONE * 0.1), joueur.is_on_floor(),
		"rien" if sol.is_empty() else str((sol["collider"] as Node).get_path()).right(60),
		-1.0 if sol.is_empty() else ici.y - sol["position"].y, Array(nu).min(), Array(nu).max()]


# Secondes avant que cette zone blesse là où est le joueur. La flamme de Cethiel part de sa
# gueule et met du temps à arriver (boss.gd, _flamme_arrivee) : de loin, on a plus de temps.
func _frappe_dans(zone: Array) -> float:
	var boss: Node3D = _duel.cethiel
	if not zone[0].begins_with("cethiel") or boss.phase != boss.Phase.RECUL:
		return zone[2]
	var ici := _duel.joueur.global_position as Vector3
	var debut: float = boss._avance_gueule()
	var loin := Vector2(ici.x - boss.global_position.x, ici.z - boss.global_position.z).length()
	return zone[2] + boss.DUREE_FLAMME * clampf((loin - debut) / (float(boss.reglages["souffle"]["portee"]) - debut), 0.0, 1.0)


# Une zone de plus : ferme-t-elle la sortie d'une autre, qu'on pouvait encore fuir ?
func _fermer_les_autres(zones: Array, nouvelle: String) -> void:
	var avant := zones.filter(func(z: Array) -> bool: return z[0] != nouvelle)
	for zone: Array in avant:
		var quand := _frappe_dans(zone)
		if _vues.has(zone[0]) and _sortie(avant, quand) >= 0.0 and _sortie(zones, quand) < 0.0:
			_vues[zone[0]]["fermee"] = nouvelle


func expliquer(attaque: String) -> Dictionary:
	if attaque == "runes" and Catalogue.systeme_actif("runes_a_parer"):  # elle ne part que si on peut y répondre
		return {"juste": true, "suite": false, "texte": "salve dorée, sans réponse"}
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
