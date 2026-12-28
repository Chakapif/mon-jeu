extends RefCounted
## =============================================================================
## pilote_kraken.gd — Un joueur appliqué, pour les tests et les films du Kraken
## =============================================================================
## Il joue avec les vraies touches et les vraies capacités, un temps de réaction
## humain, et ne sait que ce qu'un joueur voit : les courants, les oursins visibles,
## les yeux qui s'allument, les formes rouges et l'anneau jaune.
##   var pilote := Pilote.new(heros, plateforme)
##   pilote.jouer(delta)    à chaque image physique
##
## Conduite : il calcule où il rattrapera un oursin, prend cette route, puis fonce
## dedans au dash en tournant vers la gueule. Silence : il tire de loin.

const REACTION := 0.35
const TOUCHES := ["avancer", "reculer", "pas_gauche", "pas_droite", "sauter", "descendre"]
const HORIZON_M := 260.0      # jusqu'où il prévoit sa route
const PAS_S := 0.15           # il prévoit par petits pas, sur PAS secondes
const PAS := 66
const BOUSCULE_M_S := 15.0    # l'allure d'un oursin qu'on pousse sans dash
const LOIN_DEVANT_M := 12.0   # le point qu'il suit des yeux
const ELAN_DU_DASH_M := 13.0  # à cette distance d'un oursin, il fonce
const AU_CHOC_M := 5.5        # et à celle-ci, il tourne vers la gueule
const MARGE_GUEULE_S := 0.3
const SEPARES_M := 28.0       # passé un carrefour, là où les courants ne se touchent plus
const PROMIS_M := 14.0        # avant un carrefour, il ne change plus d'avis
const RECUL_M := 20.0         # poussé plus près du carrefour, on y partirait avec lui
const SORTS := ["foudre", "boule_de_feu", "coup_puissant", "lancer_poignards"]
const A_L_AISE_M := 18.5      # assez près pour tout lancer, trop loin pour ses crispations

## Ce qu'il a fait, pour le bilan du test.
var pousses := 0

var _heros: CharacterBody3D
var _combat: Node
var _p: PlateformeElement
var _c: Node3D
var _temps := 0.0
var _vus := {}            # coup -> instant où il l'a vu
var _yeux := false
var _allumes_a := -INF    # dernière fois que les yeux se sont allumés
var _route: Array = []    # courants à suivre, celui d'ici compris
var _la := 0.0            # mètres parcourus dans le premier
var _proie := -1          # l'oursin qu'il va chercher
var _refaire := 0.0


func _init(heros: CharacterBody3D, plateforme: PlateformeElement) -> void:
	_heros = heros
	_combat = heros.get_node("CombatJoueur")
	_p = plateforme


static func tout_relacher() -> void:
	for touche: String in TOUCHES:
		Input.action_release(touche)


func jouer(delta: float) -> void:
	_temps += delta
	tout_relacher()
	if _p.kraken.yeux_allumes and not _yeux:
		_allumes_a = _temps
	_yeux = _p.kraken.yeux_allumes
	_c = _la_mienne()
	if _c == null or not _p.conduit(_c):
		_route = []
		return
	_parer()
	match _p.etat:
		_p.Etat.CONDUITE:
			_conduire(delta)
		_p.Etat.SILENCE:
			_frapper()
		_p.Etat.VAINCU:
			_toucher_l_autel()


func _la_mienne() -> Node3D:
	for conduite in _p.conduites.get_children():
		if conduite.joueur == _heros:
			return conduite
	return null


# --- Les coups ------------------------------------------------------------------

func _vu_depuis(coup: Object) -> float:
	if not _vus.has(coup.get_instance_id()):
		_vus[coup.get_instance_id()] = _temps
	return _temps - _vus[coup.get_instance_id()]


func _parer() -> void:
	for coup in _p.coups.en_cours:
		if coup.sorte == "etreinte" and coup.conduite == _c and _vu_depuis(coup) > REACTION \
				and coup.restant < 1.0 and not _combat.bouclier_leve():
			_combat.lancer("blocage")


# Rouge sur la route : au dash, on passe au travers au moment où elle s'abat.
func _esquiver() -> void:
	for coup in _p.coups.en_cours:
		if coup.sorte != "balayage" or _vu_depuis(coup) < REACTION or coup.restant > 0.4:
			continue
		var la: Vector3 = _point_devant(_vitesse() * coup.restant) + Vector3.UP * 0.9
		if la.distance_to(_p.reseau.to_local(coup.visuel.global_position)) < coup.rayon + 1.0:
			_dasher()


# Tout droit : un dash pendant qu'on tourne jette dans le courant d'à côté.
func _dasher() -> bool:
	Input.action_release("pas_gauche")
	Input.action_release("pas_droite")
	return _combat.lancer("dash")


# --- Conduire -------------------------------------------------------------------

func _vitesse() -> float:
	return float(_c.reglages["vitesse_courant"])


func _conduire(delta: float) -> void:
	if _c.branche < 0:
		_route = []
		_rejoindre_un_courant()
		return
	_se_reperer()
	if _p.reseau.branches[_route[0]].sorte == "but" or _p.reseau.branches[_route[0]].est_deviee:
		_rejoindre_un_courant()  # pris malgré lui : il en sort
		return
	_refaire -= delta
	if _refaire <= 0.0 and _longueur(_route[0]) - _la > PROMIS_M \
			or _route.size() > 1 and _interdit(_route[1]) or _route.size() < 2:
		_refaire = 0.2
		_choisir_la_route()
	_tenir_la_route()
	_esquiver()
	_foncer()


# Où en est-il de sa route ? Juste après un carrefour les courants se mêlent : pris
# par le voisin, il continue de tourner vers celui qu'il voulait.
func _se_reperer() -> void:
	var ici: Vector3 = _p.reseau.to_local(_heros.global_position)
	var trouve: int = _route.find(_c.branche)
	if trouve < 0:
		for n in _route.size():
			if _p.reseau.branches[_route[n]].de == _p.reseau.branches[_c.branche].de and _c.distance < SEPARES_M:
				trouve = n
				break
	if trouve < 0:
		_route = [_c.branche]
		_la = _c.distance
		_refaire = 0.0
		return
	_route = _route.slice(trouve)
	_la = _c.distance if _route[0] == _c.branche \
		else _p.reseau.branches[_route[0]].courbe().get_closest_offset(ici)


# Un courant où l'on n'ira pas : la gueule, ou une tentacule dressée au-dessus.
func _interdit(branche: int) -> bool:
	var b = _p.reseau.branches[branche]
	return b.sorte == "but" or b.est_deviee or b.annonce >= 0.0


# Toutes les routes possibles jusqu'à l'horizon ; la première où l'on rattrape un
# oursin au bon moment, sinon la mieux placée pour en croiser.
func _choisir_la_route() -> void:
	var routes: Array = []
	_prolonger([_route[0]], _longueur(_route[0]) - _la, routes)
	var meilleure: Array = routes[0]
	var note := INF
	_proie = -1
	var chemins: Array = _p.oursins.liste.map(_ou_ira)
	for route: Array in routes:
		var moi := _ou_j_irai(route)
		var espoir := 1000.0 + _espoir(route)
		if espoir < note:
			note = espoir
			meilleure = route
		for rang: int in chemins.size():
			var quand := _rattrape(moi, chemins[rang])
			if quand < note:
				note = quand
				meilleure = route
				_proie = rang
	_route = meilleure


func _prolonger(route: Array, metres: float, routes: Array) -> void:
	# Au bord de la gueule, il ne prévoit rien de plus : il n'y descend que pour un
	# oursin qu'il rattrape avant le fond.
	if metres < HORIZON_M and (route.size() == 1 or not _au_fond(route[-1])):
		var suite: Array = _p.reseau.suivantes(route[-1]).filter(func(i: int) -> bool: return not _interdit(i))
		for i: int in suite:
			_prolonger(route + [i], metres + _longueur(i), routes)
		if not suite.is_empty():
			return
	routes.append(route)


# Où sera cet oursin à chaque pas : [courant, mètres]. S'arrête au carrefour où
# l'on ne peut pas deviner la suite.
func _ou_ira(o: Object) -> Array:
	var suite: Array = []
	if o.branche < 0 or not o.noeud.visible:
		return suite
	var branche: int = o.branche
	var distance: float = o.distance
	for n in PAS:
		suite.append([branche, distance])
		distance += float(_p.oursins.reglages["vitesse"]) * PAS_S
		if distance > _longueur(branche):
			var choix: Array = _p.reseau.suivantes(branche).filter(func(i: int) -> bool:
				return not _interdit(i) and _p.reseau.branches[i].poids > 0.0)
			if choix.size() != 1:
				break
			distance -= _longueur(branche)
			branche = choix[0]
	return suite


func _ou_j_irai(route: Array) -> Array:
	var suite: Array = []
	var n := 0
	var distance := _la
	for pas in PAS:
		suite.append([route[n], distance])
		distance += _vitesse() * PAS_S
		if distance > _longueur(route[n]):
			distance -= _longueur(route[n])
			n += 1
			if n >= route.size():
				break
	return suite


# Secondes avant de pousser cet oursin au bon moment ; INF si ça ne se présente pas.
# Rattrapé trop tôt, on peut le bousculer un peu en attendant la gueule.
func _rattrape(moi: Array, lui: Array) -> float:
	for n in mini(moi.size(), lui.size()):
		var ecart: float = lui[n][1] - moi[n][1]
		if lui[n][0] != moi[n][0] or ecart < -2.0 or ecart > 5.0:
			continue
		for attente: float in [0.0, 0.5, 1.0, 1.5]:
			var quand := n * PAS_S + attente
			if _combat.recharge_restante("dash") <= quand \
					and _bon_moment(lui[n][0], lui[n][1] + BOUSCULE_M_S * attente, quand):
				return quand
		return INF
	return INF


# Poussé là dans [param quand] secondes, sera-t-il avalé ?
func _bon_moment(branche: int, distance: float, quand: float) -> bool:
	if _p.phase == _p.TOURBILLON:
		return true  # de partout, et la gueule reste ouverte
	var gueule := _vers_la_gueule(branche)
	if gueule < 0 or _allumes_a == -INF:
		return false
	var reglages: Dictionary = _p.oursins.reglages
	var trajet := _longueur(branche) - distance
	if trajet < RECUL_M:
		return false
	if trajet > float(reglages["vitesse_pousse"]) * float(reglages["duree_pousse_s"]) * 0.95:
		return false  # il aurait perdu son élan avant le carrefour
	var arrive := quand + (trajet + _longueur(gueule)) / float(reglages["vitesse_pousse"])
	var temps: Dictionary = _p.fiche["gueule"]
	var cycle := float(temps["fermee_s"]) + float(temps["yeux_s"]) + float(temps["ouverte_s"])
	var alors := fposmod(_temps - _allumes_a + arrive, cycle) - float(temps["yeux_s"])
	return alors > MARGE_GUEULE_S and alors < float(temps["ouverte_s"]) - MARGE_GUEULE_S


# Le dernier étage de l'entonnoir : au bout, il y a la gueule.
func _au_fond(branche: int) -> bool:
	return _p.phase == _p.TOURBILLON and _vers_la_gueule(branche) >= 0


# Le courant « but » qui part du bout de celui-ci, ou -1.
func _vers_la_gueule(branche: int) -> int:
	for i: int in _p.reseau.suivantes(branche):
		if _p.reseau.branches[i].sorte == "but":
			return i
	return -1


# Sans proie : passer par les courants d'où l'on peut pousser ; dans l'entonnoir,
# aller vers l'oursin le plus proche. Le plus petit est le meilleur.
func _espoir(route: Array) -> float:
	if _p.phase != _p.TOURBILLON:
		var bons := route.filter(func(i: int) -> bool: return _vers_la_gueule(i) >= 0)
		return -100.0 * bons.size() / route.size()
	if route.size() > 1 and _au_fond(route[-1]):
		return 500.0
	var pres := 200.0
	for i: int in route.slice(1):
		for o in _p.oursins.liste:
			if o.branche >= 0:
				pres = minf(pres, _p.reseau.point(i, 0.0).distance_to(o.noeud.position))
	return pres


func _longueur(branche: int) -> float:
	return _p.reseau.longueur(branche)


# Le point de sa route, [param metres] plus loin (repère du réseau).
func _point_devant(metres: float) -> Vector3:
	var loin: float = _la + metres
	for i: int in _route:
		if loin <= _longueur(i):
			return _p.reseau.point(i, loin)
		loin -= _longueur(i)
	var dernier: int = _route[-1]
	return _p.reseau.point(dernier, _longueur(dernier))


# Au milieu d'un courant, il porte tout seul. Près d'un carrefour, on tourne vers
# le courant voulu, et on monte ou descend avec lui.
func _tenir_la_route() -> void:
	var ici: Vector3 = _p.reseau.to_local(_heros.global_position)
	if _la > SEPARES_M and _longueur(_route[0]) - _la > 16.0:
		return
	_tourner_vers(_point_devant(maxf(LOIN_DEVANT_M, _c.elan.length() * 0.45)) - ici, 0.1)
	var ecart := _point_devant(3.0).y - ici.y
	if absf(ecart) > 0.6:
		Input.action_press("sauter" if ecart > 0.0 else "descendre")
	elif _p.reseau.branches[_route[0]].sorte == "monte" and _la < SEPARES_M:
		Input.action_press("sauter")  # sans toucher à rien, on glisserait vers la gueule


func _tourner_vers(vers: Vector3, marge: float) -> bool:
	var ecart := angle_difference(_heros.cap, atan2(vers.x, vers.z))
	if absf(ecart) < marge:
		return true
	Input.action_press("pas_gauche" if ecart > 0.0 else "pas_droite")
	return false


# L'oursin est juste devant : on fonce, puis on tourne vers la gueule au moment du
# choc, pas avant : à un carrefour, en tournant trop tôt, on y prendrait la gueule.
func _foncer() -> void:
	for o in _p.oursins.liste:
		if o.branche < 0 or not o.noeud.visible or not o.branche in _route.slice(0, 2):
			continue
		var ecart: float = o.distance - _la + (0.0 if o.branche == _route[0] else _longueur(_route[0]))
		if ecart < -1.0 or ecart > ELAN_DU_DASH_M:
			continue
		if not _c.fonce():
			if _p.phase != _p.TOURBILLON and _la < 10.0:
				continue  # encore dans le carrefour
			if o.heurt <= 0.0 and _bon_moment(o.branche, o.distance, 0.25) and _dasher():
				pousses += 1
			continue
		if _p.phase == _p.TOURBILLON or o.elan_restant > 0.0 or o.heurt > 0.0:
			continue  # déjà touché : ne pas le suivre dans la gueule
		if _p.reseau.to_local(_heros.global_position + Vector3.UP * 0.9).distance_to(o.noeud.position) > AU_CHOC_M:
			continue
		if _longueur(o.branche) - o.distance < RECUL_M - 4.0:
			continue  # trop près du carrefour
		var gueule := _vers_la_gueule(o.branche)
		if gueule >= 0:
			var t: Vector3 = _p.reseau.tangente(gueule, 0.0)
			var vers: Vector3 = _p.reseau.point(gueule, 18.0) - _p.reseau.point(gueule, 0.0)
			Input.action_release("pas_gauche")
			Input.action_release("pas_droite")
			Input.action_press("pas_gauche"
				if angle_difference(atan2(t.x, t.z), atan2(vers.x, vers.z)) > 0.0 else "pas_droite")


func _rejoindre_un_courant() -> void:
	var ici: Vector3 = _p.reseau.to_local(_heros.global_position)
	var but := Vector3.ZERO
	var pres := INF
	for i: int in _p.reseau.branches.size():
		if _interdit(i):
			continue
		var s: float = _p.reseau.branches[i].courbe().get_closest_offset(ici)
		var point: Vector3 = _p.reseau.point(i, minf(s + 5.0, _longueur(i)))
		if point.distance_to(ici) < pres:
			pres = point.distance_to(ici)
			but = point
	_nager_vers(_p.reseau.to_global(but), 1.0)


# --- Nager ----------------------------------------------------------------------

## Vrai une fois à moins de [param assez] mètres.
func _nager_vers(point: Vector3, assez: float) -> bool:
	var vers := point - _heros.global_position
	if absf(vers.y) > 1.0:
		Input.action_press("sauter" if vers.y > 0.0 else "descendre")
	if Vector2(vers.x, vers.z).length() <= assez:
		return absf(vers.y) <= maxf(assez, 1.0)
	if _tourner_vers(vers, 0.12) or absf(angle_difference(_heros.cap, atan2(vers.x, vers.z))) < 0.8:
		Input.action_press("avancer")
	return false


# Le silence : dès qu'il est à portée, il enchaîne ses attaques au mieux du temps qui
# reste ; il ne bouge que pour un rouge, ou pour s'approcher entre deux sorts.
func _frapper() -> void:
	var cible: Node3D = _p.kraken.cible
	if _heros.get_node("Ciblage").cible_actuelle() != cible:
		_heros.get_node("Ciblage").attaquer(cible)
	var vers := cible.global_position - _heros.global_position
	if Vector2(vers.x, vers.z).length() > 3.0:
		_tourner_vers(vers, 0.1)  # on regarde ce qu'on frappe
	if _s_ecarter() or _combat.incante():
		return
	var loin: float = cible.distance_bord(_heros.global_position)
	if not _combat.en_action():
		var attaque: String = _meilleure_suite(loin, _p.examen.restant, _recharges(), 0)[1]
		if attaque != "" and _combat.recharge_restante(attaque) == 0.0 and _combat.lancer(attaque):
			return
		if attaque != "" and loin < A_L_AISE_M:
			return
	if loin > A_L_AISE_M:
		_nager_vers(cible.global_position, 1.0)


func _recharges() -> Dictionary:
	var recharges := {}
	for id: String in SORTS:
		recharges[id] = _combat.recharge_restante(id)
	return recharges


# [dégâts, première attaque] du meilleur enchaînement qui arrive à temps.
func _meilleure_suite(loin: float, reste: float, recharges: Dictionary, rang: int) -> Array:
	var meilleure := [0.0, ""]
	if rang >= 6 or reste <= 0.0:
		return meilleure
	var arme: String = _heros.get_node("/root/Joueur").personnage.equipement.obtenir("arme")
	for id: String in SORTS:
		var fiche: Dictionary = Catalogue.capacite_selon_arme(id, arme)
		if loin > float(fiche["portee"]) - 0.5 or rang > 0 and recharges[id] > 1.0:
			continue
		var part: float = recharges[id] + float(fiche.get("incantation_s", 0.0))
		var vol: float = loin / float(fiche["vitesse_projectile"]) if fiche.has("vitesse_projectile") else 0.0
		if part + float(fiche["delai_impact"]) + vol > reste - 0.1:
			continue
		var passe: float = part + float(fiche["duree_action"])
		var apres := {}
		for autre: String in SORTS:
			apres[autre] = maxf(recharges[autre] - passe, 0.0)
		apres[id] = maxf(float(fiche["delai_recharge"]) - float(fiche["duree_action"]), 0.0)
		var total: float = float(fiche["degats"]) + float(fiche.get("degats_explosion", 0.0)) \
			+ _meilleure_suite(loin, reste - passe, apres, rang + 1)[0]
		if total > meilleure[0]:
			meilleure = [total, id]
	return meilleure


func _s_ecarter() -> bool:
	for coup in _p.coups.en_cours:
		if coup.sorte != "crispation" or _vu_depuis(coup) < REACTION:
			continue
		var ecart: Vector3 = _heros.global_position + Vector3.UP * 0.9 - coup.visuel.global_position
		if ecart.length() < coup.rayon + 0.8:
			Input.action_press("sauter" if ecart.y >= 0.0 else "descendre")
			return true
	return false


func _toucher_l_autel() -> void:
	if _p.autel == null:
		return
	if _nager_vers(_p.autel.global_position, 3.0):
		_p.autel.toucher(_heros)
