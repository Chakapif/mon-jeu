extends RefCounted
## =============================================================================
## pilote_kraken.gd — Un joueur appliqué, pour les tests et les films du Kraken
## =============================================================================
## Il joue avec les vraies touches et les vraies capacités, un temps de réaction
## humain, et ne sait que ce qu'un joueur voit : les courants, les oursins visibles,
## les yeux qui s'allument, les obstacles, les formes rouges et l'anneau jaune.
##   var pilote := Pilote.new(heros, plateforme)
##   pilote.jouer(delta)    à chaque image physique
##
## Conduite : il regarde par où passent les oursins et le retient. Il prend la route où
## il en rattrapera un, et fonce dedans au dash. Dans l'encre, il joue de mémoire.
## Silence : il tire de loin.

const TOUCHES := ["avancer", "reculer", "pas_gauche", "pas_droite", "sauter", "descendre"]
const HORIZON_M := 260.0      # jusqu'où il prévoit sa route
const PAS_S := 0.15           # il prévoit par petits pas, sur PAS secondes
const PAS := 80
const LOIN_DEVANT_M := 12.0   # le point qu'il suit des yeux
const ELAN_DU_DASH_M := 13.0  # à cette distance d'un oursin, il fonce
const AVANT_LA_GUEULE_S := 0.9  # après les yeux : elle s'ouvre le temps que l'oursin arrive
const AVANT_LE_ROUGE_M := 11.0  # à cette distance d'un obstacle rouge, il fonce
const AVANT_LE_JAUNE_S := 0.7   # et si longtemps avant un jaune, il lève le bouclier
const SEPARES_M := 28.0       # passé un carrefour, là où les courants ne se touchent plus
const PROMIS_M := 14.0        # avant un carrefour, il ne change plus d'avis
const SORTS := ["foudre", "boule_de_feu", "coup_puissant", "lancer_poignards"]
const A_L_AISE_M := 18.5      # assez près pour tout lancer, trop loin pour ses crispations

## Ce qu'il a fait, pour le bilan du test : dashs vers un oursin, dashs pour s'échapper.
var pousses := 0
var echappees := 0
## Secondes entre ce qu'il voit et ce qu'il fait ; part des gestes qu'il rate. Un joueur
## moins bon : 0,4 et 0,2.
var reaction := 0.35
var maladresse := 0.0
var hasard := RandomNumberGenerator.new()

var _heros: CharacterBody3D
var _combat: Node
var _p: PlateformeElement
var _c: Node3D
var _temps := 0.0
var _vus := {}            # coup -> instant où il l'a vu
var _tirages := {}        # geste à faire -> il va le rater
var _entrees := 0         # combien de courants il a pris
var _dans := -1
var _passages := {}       # courants où il a vu passer un oursin
var _phase := -1
var _yeux := 0.0          # secondes depuis que ses yeux sont allumés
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
	_observer()
	_yeux = _yeux + delta if _p.kraken.yeux_allumes else 0.0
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


# Il retient les courants où il a vu passer un oursin ; l'entonnoir en a d'autres.
func _observer() -> void:
	if _p.phase != _phase:
		if _p.phase == _p.TOURBILLON:
			_passages.clear()
		_phase = _p.phase
	for rang: int in _p.oursins.liste.size():
		if _p.oursins.en_place(rang) and _p.oursins.liste[rang].noeud.visible:
			_passages[_p.oursins.liste[rang].branche] = true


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


# Un maladroit rate une partie de ses gestes : tiré une fois pour chaque chose à faire.
func _rate(quoi: Variant) -> bool:
	if not _tirages.has(quoi):
		_tirages[quoi] = maladresse > 0.0 and hasard.randf() < maladresse
	return _tirages[quoi]


func _parer() -> void:
	for coup in _p.coups.en_cours:
		if coup.sorte == "etreinte" and coup.conduite == _c and _vu_depuis(coup) > reaction \
				and coup.restant < 1.0 and not _combat.bouclier_leve() and not _rate(coup.get_instance_id()):
			_combat.lancer("blocage")
	for o in _p.obstacles.liste:
		if o.conduite == _c and o.sorte == "jaune" and o.age > reaction \
				and _metres_jusqu_a(o.branche, o.distance) < _vitesse() * AVANT_LE_JAUNE_S \
				and not _combat.bouclier_leve() and not _rate(o.get_instance_id()):
			_combat.lancer("blocage")


# Mètres à faire sur sa route avant ce point ; INF s'il n'y passe pas.
func _metres_jusqu_a(branche: int, distance: float) -> float:
	var metres := -_la
	for i: int in _route:
		if i == branche and metres + distance >= -1.0:
			return metres + distance
		metres += _longueur(i)
	return INF


# Rouge sur la route : au dash, on passe au travers au moment où elle s'abat.
func _esquiver() -> void:
	for coup in _p.coups.en_cours:
		if coup.sorte != "balayage" or _vu_depuis(coup) < reaction or coup.restant > 0.4 \
				or _rate(coup.get_instance_id()):
			continue
		var la: Vector3 = _point_devant(_vitesse() * coup.restant) + Vector3.UP * 0.9
		if la.distance_to(_p.reseau.to_local(coup.visuel.global_position)) < coup.rayon + 1.0:
			_dasher()
	for o in _p.obstacles.liste:
		if o.conduite == _c and o.sorte == "rouge" and o.age > reaction and not _c.fonce() \
				and _metres_jusqu_a(o.branche, o.distance) < AVANT_LE_ROUGE_M and not _rate(o.get_instance_id()):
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
	if _c.branche != _dans:
		_dans = _c.branche
		_entrees += 1
	if _c.branche < 0:
		_route = []
		if _c.tire > 0.3 and not _rate(_entrees) and _combat.lancer("dash"):
			echappees += 1  # la gueule l'aspire : il s'en arrache
		_rejoindre_un_courant()
		return
	_se_reperer()
	if _p.reseau.branches[_c.branche].sorte == "but" and (_route[0] == _c.branche or _c.distance > 14.0):
		if not _rate(_entrees) and _combat.lancer("dash"):
			echappees += 1  # pris malgré lui : il en sort
		return
	if _p.reseau.branches[_route[0]].est_deviee:
		_rejoindre_un_courant()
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
	var chemins: Array = range(_p.oursins.liste.size()).map(_ou_ira)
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


# Où sera cet oursin à chaque pas : [courant, mètres], ou [-1, 0] s'il n'est pas là.
# Leur trajet ne change jamais : il le prévoit sur les courants où il en a vu passer,
# même dans le noir. Avalé, il sait que l'oursin reviendra en face de l'autre.
func _ou_ira(rang: int) -> Array:
	var suite: Array = []
	var o = _p.oursins.liste[rang]
	var absent := 0.0
	if not _p.oursins.en_place(rang):
		absent = o.retour if o.branche < 0 else float(_p.oursins.reglages["retour_s"]) + 1.0
	for n in PAS:
		var ici: Array = _p.oursins.place(rang, n * PAS_S)
		if not _passages.has(ici[0]):
			break
		suite.append(ici if n * PAS_S >= absent else [-1, 0.0])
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


# Secondes avant de rattraper cet oursin là où il peut le pousser ; INF sinon.
func _rattrape(moi: Array, lui: Array) -> float:
	for n in mini(moi.size(), lui.size()):
		var ecart: float = lui[n][1] - moi[n][1]
		if lui[n][0] == moi[n][0] and ecart > -2.0 and ecart < 5.0 \
				and _bien_place(lui[n][0]) and _combat.recharge_restante("dash") <= n * PAS_S:
			return n * PAS_S
	return INF


# De là, un oursin poussé file droit dans la gueule.
func _bien_place(branche: int) -> bool:
	return _p.phase == _p.TOURBILLON or _vers_la_gueule(branche) >= 0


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
	# Tourner à un carrefour est un geste comme les autres : raté, l'eau choisit.
	if _rate(["virage", _entrees - (1 if _la < SEPARES_M else 0)]):
		return
	# La gueule tire vers elle : il vise d'autant de l'autre côté.
	var devant := maxf(LOIN_DEVANT_M, _c.elan.length() * 0.45)
	var derive: Vector3 = _c.aspiration * devant / maxf(_c.elan.length(), 10.0)
	_tourner_vers(_point_devant(devant) - ici - derive * 1.5, 0.1)
	var ecart: float = _point_devant(3.0).y - ici.y - derive.y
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


# L'oursin est juste devant, la gueule sera ouverte quand il y arrivera : on fonce.
func _foncer() -> void:
	if _yeux < AVANT_LA_GUEULE_S or _c.fonce():
		return
	for rang: int in _p.oursins.liste.size():
		var o = _p.oursins.liste[rang]
		if not _p.oursins.en_place(rang) or not o.noeud.visible or not _bien_place(o.branche):
			continue
		var ecart := _metres_jusqu_a(o.branche, o.distance)
		# À chaque passage de l'oursin, un seul essai.
		if ecart < ELAN_DU_DASH_M and not _rate([rang, _entrees]) and _dasher():
			pousses += 1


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
		if coup.sorte != "crispation" or _vu_depuis(coup) < reaction:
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
