extends RefCounted
## =============================================================================
## eau.gd — La plateforme de l'eau (le Kraken), au clavier (quête 16)
## =============================================================================
## Inspiré du pilote du test (scripts/boss_final/eau/pilote_kraken.gd), qui reste aux tests.
## Il lit ce qu'un joueur voit : quel courant est le plus fort, les oursins, les obstacles
## rouges et jaunes, les tentacules ; il n'écrit rien. Dans le courant, Q et E tournent,
## Espace monte, X descend, les sorts partent de leur touche, la cible se prend d'un clic
## droit bref, l'autel avec F (mains.gd). Les touches voulues à chaque image sont tenues une
## fois, à la fin de l'image (mains.vouloir / mains.appliquer).
##   var eau := Eau.new(mains, plateforme)
##   eau.jouer(delta)    à chaque image physique (mains.tic() est fait par le duel)

const Mains := preload("res://outils/pilote_combats/16_les_cinq_prisonniers/mains.gd")
const TOUCHES := ["avancer", "reculer", "pas_gauche", "pas_droite", "sauter", "descendre"]
const HORIZON_M := 160.0      # jusqu'où il prévoit sa route
const LOIN_DEVANT_M := 12.0   # le point qu'il suit des yeux
const AVANT_LE_ROUGE_M := 11.0  # à cette distance d'un obstacle rouge, il fonce
const AVANT_LE_JAUNE_S := 0.7   # et si longtemps avant un jaune, il lève le bouclier
const SEPARES_M := 28.0       # passé un carrefour, là où les courants ne se touchent plus
# Pour les oursins : ce qui se lance en conduisant, de la plus longue recharge à la plus
# courte.
const EN_ROUTE := ["fleche_explosive", "tir_en_eventail", "coup_puissant", "lancer_poignards", "coup_rapide"]
const A_L_AISE_M := 18.5      # assez près pour tout lancer, trop loin pour ses crispations
const FREIN_AVANT_M := 30.0   # un oursin qui attend, plus près : arrivera-t-il trop tôt ?
const Oursins := preload("res://scripts/boss_final/eau/oursins_a_frapper.gd")

## Ce qu'il a fait, pour le bilan du test : coups sur un oursin, dashs pour s'échapper.
var coups := 0
## Les attaques qu'il s'autorise sur les oursins, et pendant un silence.
var attaques: Array = EN_ROUTE
var au_silence := ["fleche_explosive", "tir_en_eventail", "foudre", "boule_de_feu", "coup_puissant", "lancer_poignards"]
var echappees := 0
## Secondes entre ce qu'il voit et ce qu'il fait ; part des gestes qu'il rate. Un joueur
## moins bon : 0,4 et 0,2.
var reaction := 0.35
var maladresse := 0.0
var hasard := RandomNumberGenerator.new()

var _mains: Mains
var _heros: CharacterBody3D
var _clic_a := -10.0
var _autel_note := false
var _combat: Node
var _p: PlateformeElement
var _c: Node3D
var _temps := 0.0
var _vus := {}            # coup -> instant où il l'a vu
var _tirages := {}        # geste à faire -> il va le rater
var _entrees := 0         # combien de courants il a pris
var _dans := -1
var _pret := 0.0          # secondes depuis qu'une attaque est prête
var _essais := 0          # attaques tentées sur les oursins
var _route: Array = []    # courants à suivre, celui d'ici compris
var _la := 0.0            # mètres parcourus dans le premier


func _init(mains: Mains, plateforme: PlateformeElement) -> void:
	_mains = mains
	_heros = mains.joueur()
	_combat = _heros.get_node("CombatJoueur")
	_p = plateforme
	_mains.noter("plateforme de l'eau : le Kraken")


func tout_relacher() -> void:
	pass  # chaque image repart de rien : seules les touches voulues sont tenues (appliquer)


func jouer(delta: float) -> void:
	_mains.lacher_la_souris()  # dans le courant, Q et E tournent
	_jouer(delta)
	_mains.appliquer(TOUCHES)


func _jouer(delta: float) -> void:
	_temps += delta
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


# Un maladroit rate une partie de ses gestes : tiré une fois pour chaque chose à faire.
func _rate(quoi: Variant) -> bool:
	if not _tirages.has(quoi):
		_tirages[quoi] = maladresse > 0.0 and hasard.randf() < maladresse
	return _tirages[quoi]


func _parer() -> void:
	for coup in _p.coups.en_cours:
		if coup.sorte == "etreinte" and coup.conduite == _c and _vu_depuis(coup) > reaction \
				and coup.restant < 1.0 and not _combat.bouclier_leve() and not _rate(coup.get_instance_id()):
			_mains.lancer("blocage")
	for o in _p.obstacles.liste:
		if o.conduite == _c and o.sorte == "jaune" and o.age > reaction \
				and _metres_jusqu_a(o.branche, o.distance) < _vitesse() * AVANT_LE_JAUNE_S \
				and not _combat.bouclier_leve() and not _rate(o.get_instance_id()):
			_mains.lancer("blocage")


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
		if coup.sorte != "balayage" or _vu_depuis(coup) < reaction or coup.restant > 0.3 \
				or _c.fonce() or _rate(coup.get_instance_id()):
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
	_mains._voulues.erase("pas_gauche")
	_mains._voulues.erase("pas_droite")
	_mains.tenir("pas_gauche", false)
	_mains.tenir("pas_droite", false)
	return _mains.lancer("dash")


# --- Conduire -------------------------------------------------------------------

func _vitesse() -> float:
	return float(_c.reglages["vitesse_courant"])


func _conduire(delta: float) -> void:
	if _c.branche != _dans:
		_dans = _c.branche
		_entrees += 1
	if _c.branche < 0:
		_route = []
		if _c.tire > 0.3 and not _rate(_entrees) and _mains.lancer("dash"):
			echappees += 1  # la gueule l'aspire : il s'en arrache
		_rejoindre_un_courant()
		return
	_se_reperer()
	if _p.reseau.au_fond(_c.branche) and _p.reseau.branches[_c.branche].sorte == "but" \
			and (_route[0] == _c.branche or _c.distance > 14.0):
		if not _rate(_entrees) and _mains.lancer("dash"):
			echappees += 1  # pris malgré lui : il en sort
		return
	_choisir_la_route()
	_tenir_la_route()
	_esquiver()
	_frapper_l_oursin(delta)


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
		return
	_route = _route.slice(trouve)
	_la = _c.distance if _route[0] == _c.branche \
		else _p.reseau.branches[_route[0]].courbe().get_closest_offset(ici)


# Il suit toujours le courant le plus fort, sauf s'il va dans la gueule. Il voit ce que
# valent les courants en ce moment : quand ils changent, sa route change.
func _choisir_la_route() -> void:
	var metres := -_la
	for n in _route.size():
		metres += _longueur(_route[n])
		if n + 1 < _route.size() and _route[n + 1] != _la_bonne(_route[n]):
			_route = _route.slice(0, n + 1)
			break
	while metres < HORIZON_M:
		_route.append(_la_bonne(_route[-1]))
		metres += _longueur(_route[-1])


func _la_bonne(branche: int) -> int:
	var suite: Array = _p.reseau.suivantes(branche)
	var sures := suite.filter(func(i: int) -> bool: return not _p.reseau.au_fond(i))
	return (suite if sures.is_empty() else sures).reduce(func(a: int, b: int) -> int:
		return b if _p.reseau.branches[b].force > _p.reseau.branches[a].force else a)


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
	# Le plus fort l'emporte déjà là où il veut aller : il ne touche à rien.
	var ici_la: int = _route[1] if _la > SEPARES_M and _route.size() > 1 else _route[0]
	if ici_la == _p.reseau.la_plus_forte(_p.reseau.branches[ici_la].de) and _c.tire < 0.3 \
			and _c.branche in _route:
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
		_mains.vouloir("sauter" if ecart > 0.0 else "descendre")
	elif _p.reseau.branches[_route[0]].sorte == "monte" and _la < SEPARES_M:
		_mains.vouloir("sauter")  # sans toucher à rien, on glisserait vers la gueule


func _tourner_vers(vers: Vector3, marge: float) -> bool:
	var ecart := angle_difference(_heros.cap, atan2(vers.x, vers.z))
	if absf(ecart) < marge:
		return true
	_mains.vouloir("pas_gauche" if ecart > 0.0 else "pas_droite")
	return false


# Un oursin devant lui, à portée : il frappe dès qu'une attaque est prête. Il suit la
# recharge des yeux : il la voit venir, sa réaction compte pour moitié.
func _frapper_l_oursin(delta: float) -> void:
	var rang := _oursin_devant()
	if rang < 0 or _combat.en_action() or _combat.bouclier_leve() or _c.fonce() or _va_parer():
		_pret = 0.0
		return
	var cible: Node3D = _p.oursins.elans[rang].cible
	if _heros.get_node("Ciblage").cible_actuelle() != cible and _temps - _clic_a > 0.4:
		_clic_a = _temps
		_mains.designer(cible)
	var choix := _attaque_prete(rang)
	if choix == "":
		_pret = 0.0
		_freiner_si_trop_tot(rang)
		return
	_pret += delta
	if _pret < reaction * 0.5:
		return
	_pret = 0.0
	_essais += 1
	if _rate(["coup", _essais]):
		_pret = -float(Catalogue.obtenir_capacite(choix)["delai_recharge"])  # parti dans le vide
	elif _mains.lancer(choix):
		coups += 1


# Un oursin qui attend ne l'arrête plus : arrivé avant qu'une attaque revienne, il le
# passerait. Il freine (reculer), sauf si la gueule le tire.
func _freiner_si_trop_tot(rang: int) -> void:
	if _p.oursins.elans[rang].etat != Oursins.Etat.ATTEND or _c.tire > 0.3:
		return
	var o = _p.oursins.liste[rang]
	var loin := _metres_jusqu_a(o.branche, o.distance)
	var revient := INF
	for id: String in attaques:
		revient = minf(revient, _combat.recharge_restante(id))
	if loin < FREIN_AVANT_M and revient > 0.0 and loin / maxf(_vitesse(), 1.0) < revient + reaction:
		_mains.vouloir("reculer")


# Le premier sur sa route qu'on peut encore frapper, ou -1.
func _oursin_devant() -> int:
	var choisi := -1
	var pres := INF
	for rang: int in _p.oursins.liste.size():
		var o = _p.oursins.liste[rang]
		if not _p.oursins.elans[rang].cible.touchable:
			continue
		var metres := _metres_jusqu_a(o.branche, o.distance)
		if metres < pres:
			pres = metres
			choisi = rang
	return choisi


# De près, il anticipe d'une épée sa vitesse sur un oursin qui attend.
func _attaque_prete(rang: int) -> String:
	var o = _p.oursins.liste[rang]
	var loin := _metres_jusqu_a(o.branche, o.distance)
	var arme: String = _heros.get_node("/root/Joueur").personnage.equipement.obtenir("arme")
	for id: String in attaques:
		if not _mains.a_sort(id):
			continue
		var fiche := Catalogue.capacite_selon_arme(id, arme)
		var portee: float = float(fiche["portee"]) + _p.oursins.elans[rang].cible.rayon_corps - 0.5
		if fiche.get("effet") == "frappe":
			portee += _combat.allonge
		if fiche.get("effet") == "frappe" and not fiche.get("cible_obligatoire", false):
			portee += (_vitesse() - o.vitesse) * float(fiche["delai_impact"]) * 0.6
		if _combat.recharge_restante(id) <= 0.0 and loin < portee and (not fiche.has("incantation_s")
				or _combat.incante_en_tournant or not TOUCHES.any(func(t: String) -> bool: return _mains.voulue(t))):
			return id
	return ""


# Un jaune se ferme dans un instant : attaquer maintenant serait perdu.
func _va_parer() -> bool:
	for coup in _p.coups.en_cours:
		if coup.sorte == "etreinte" and coup.conduite == _c and coup.restant < 1.3:
			return true
	for o in _p.obstacles.liste:
		if o.conduite == _c and o.sorte == "jaune" \
				and _metres_jusqu_a(o.branche, o.distance) < _vitesse() * (AVANT_LE_JAUNE_S + 0.3):
			return true
	return false


func _rejoindre_un_courant() -> void:
	var ici: Vector3 = _p.reseau.to_local(_heros.global_position)
	var but := Vector3.ZERO
	var pres := INF
	for i: int in _p.reseau.branches.size():
		if _p.reseau.au_fond(i):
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
		_mains.vouloir("sauter" if vers.y > 0.0 else "descendre")
	if Vector2(vers.x, vers.z).length() <= assez:
		return absf(vers.y) <= maxf(assez, 1.0)
	if _tourner_vers(vers, 0.12) or absf(angle_difference(_heros.cap, atan2(vers.x, vers.z))) < 0.8:
		_mains.vouloir("avancer")
	return false


# Le silence : dès qu'il est à portée, il enchaîne ses attaques au mieux du temps qui
# reste ; il ne bouge que pour un rouge, ou pour s'approcher entre deux sorts.
func _frapper() -> void:
	var cible: Node3D = _p.kraken.cible
	if _heros.get_node("Ciblage").cible_actuelle() != cible and _temps - _clic_a > 0.4:
		_clic_a = _temps
		_mains.designer(cible)
	var vers := cible.global_position - _heros.global_position
	if Vector2(vers.x, vers.z).length() > 3.0:
		_tourner_vers(vers, 0.1)  # on regarde ce qu'on frappe
	if _s_ecarter() or _combat.incante():
		return
	var loin: float = cible.distance_bord(_heros.global_position)
	if not _combat.en_action():
		var attaque: String = _meilleure_suite(loin, _p.examen.restant, _recharges(), 0)[1]
		if attaque != "" and _combat.recharge_restante(attaque) == 0.0 and _mains.lancer(attaque):
			return
		if attaque != "" and loin < A_L_AISE_M:
			return
	if loin > A_L_AISE_M:
		_nager_vers(cible.global_position, 1.0)


func _recharges() -> Dictionary:
	var recharges := {}
	for id: String in au_silence.filter(_mains.a_sort):
		recharges[id] = _combat.recharge_restante(id)
	return recharges


# [dégâts, première attaque] du meilleur enchaînement qui arrive à temps.
func _meilleure_suite(loin: float, reste: float, recharges: Dictionary, rang: int) -> Array:
	var meilleure := [0.0, ""]
	if rang >= 6 or reste <= 0.0:
		return meilleure
	var arme: String = _heros.get_node("/root/Joueur").personnage.equipement.obtenir("arme")
	for id: String in au_silence:
		var fiche: Dictionary = Catalogue.capacite_selon_arme(id, arme)
		if loin > float(fiche["portee"]) - 0.5 or rang > 0 and recharges[id] > 1.0:
			continue
		var part: float = recharges[id] + float(fiche.get("incantation_s", 0.0))
		var vol: float = loin / float(fiche["vitesse_projectile"]) if fiche.has("vitesse_projectile") else 0.0
		if part + float(fiche["delai_impact"]) + vol > reste - 0.1:
			continue
		var passe: float = part + float(fiche["duree_action"])
		var apres := {}
		for autre: String in au_silence:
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
			_mains.vouloir("sauter" if ecart.y >= 0.0 else "descendre")
			return true
	return false


func _toucher_l_autel() -> void:
	if _p.autel == null:
		return
	if not _autel_note:
		_autel_note = true
		_mains.noter("le Kraken est vaincu : il nage à l'autel de l'eau")
	if _nager_vers(_p.autel.global_position, 2.5):
		_mains.fouiller()  # F tout près
