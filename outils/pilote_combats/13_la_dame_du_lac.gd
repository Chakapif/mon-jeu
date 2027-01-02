extends RefCounted
## =============================================================================
## 13_la_dame_du_lac.gd — Quête 13 pour le pilote de l'alpha : au lac, Cethiel à l'arbalète
## =============================================================================
## L'étape « cethiel » (13_la_dame_du_lac.json) : marcher jusqu'au lac, attendre les deux
## gardiens, et tuer Cethiel comme un joueur, au clavier et à la souris (mains_10_13.gd).
## Les étapes « pierre » et « aldric » sont des « parler » : le pilote de l'alpha les sait.
## Interface du pilote de l'alpha : debut(pilote, etape), image(pilote, etape), fin(pilote, etape).
## Ce qu'il lit (jamais écrit) : les zones annoncées au sol, les feux, la roche ouverte, la
## couvée, la barre de sorts. Les règles de lecture viennent de pilote_dragons.gd (le pilote
## du test), recopiées : celui-là écrit le cap du héros et lance les capacités par le code.
## Ici : W/S/Q/E pour se déplacer, A/D pour tourner vers elle, clic droit pour l'engager
## (le tir simple part seul), les touches de la barre pour coup_puissant et coup_rapide
## (qui tirent avec l'arbalète), dash et blocage pour se sauver. Temps de réaction 0,35 s.
## Bilan (« bilan ») : gagné ou non, vie de Cethiel restante, durée, coups reçus, vie au
## plus bas. Chaque esquive, chaque cible, chaque coup reçu va au journal par « noter ».

const Mains := preload("res://outils/pilote_combats/mains_10_13.gd")
const Vivres := preload("res://outils/pilote_combats/vivres_10_13.gd")
const Bulle := preload("res://scripts/bulle_monde.gd")
const Etourdissement := preload("res://scripts/etourdissement.gd")

const QUETE := "13_la_dame_du_lac"
const LAC := Vector3(100.0, 0.0, -105.0)   # acte3/scenes.json « lac », « centre »
const LOIN_DU_LAC := 70.0
const PRES_DU_LAC := 50.0                  # il s'arrête là (« pres_m » : 75)
const MARGE := 0.7
const TIR := 14.0
const REACTION := 0.35
const MAINS_LIBRES_S := 0.7    # avant l'or plein des runes : ni tir, ni roulade, ni dash
const VOISIN_M := 5.0          # il ne laisse pas un autre ennemi venir plus près
const VOISIN_VU_M := 14.0
const PIED_DE_L_ESCALIER := Vector2(57.0, -104.0)   # iles_volantes.gd, trajets[0]
const ESCALIER_M := 14.0
const AU_MILIEU_M := 38.0      # plus loin du milieu du lac, les gardes du château le voient
const MARCHE_MAX_S := 240.0
const ATTENTE_MAX_S := 360.0               # les dragons arrivent (« là dans 180 s »)
const COMBAT_MAX_S := 1200.0

var noter := Callable()
var bilan := {}

var _arbre: SceneTree
var _heros: CharacterBody3D
var _combat: Node
var _duel: Node
var _mains
var _temps := 0.0
var _vues := {}
var _fuite: Variant = null
var _devant := ""
var _parade := -1.0
var _tente_a := -1.0
var _reste_min := 1.0
var _salve_vue: Node = null
var _vu_a := 0.0
var _appat: Variant = null
var _appat_a := -1.0
var _hasard := RandomNumberGenerator.new()
var _esquives := 0
var _dashs := 0
var _blocages := 0
var _roulades := 0
var _vivres
var _pris := {}
var _bas := 1.0
var _derniere_ligne := -100.0
var _cle := ""
var _echec := ""
var _boss: Node3D = null
var _debut_combat := 0.0


var _attend_l_histoire := 0.0


func sait(cle: String) -> bool:
	return cle == QUETE + "/cethiel"


## L'interface du pilote de l'alpha (outils/LISEZMOI.md, « Les combats des quêtes »).
## debut : à pied jusqu'au lac, puis l'attente des dragons (l'appel attend) ; vrai si l'étape
## est la sienne, même s'il n'y arrive pas (image rend alors faux tout de suite, et le dit).
func debut(pilote: SceneTree, _etape: Dictionary) -> bool:
	_arbre = pilote
	_cle = _cle_de(pilote)
	if not sait(_cle):
		return false
	if pilote.has_method("_noter"):
		noter = Callable(pilote, "_noter")
	_heros = pilote.get_first_node_in_group("joueur") as CharacterBody3D
	if _heros == null:
		_echec = "pas de héros sur la carte"
		return true
	_combat = _heros.get_node("CombatJoueur")
	_mains = Mains.new(pilote, _heros)
	_mains.noter = noter
	_hasard.seed = 13
	_vivres = Vivres.new(_mains, pilote, _heros)
	_vivres.noter = noter
	var horloge := [_temps]
	if int(pilote.root.get_node("Joueur").inventaire.pieces) > 0:
		_noter(await _vivres.ravitailler(horloge))
	await _vivres.avant_le_combat(horloge)
	_temps = float(horloge[0])
	if not _vivres.heros_la():
		return false
	_echec = await _aller_au_lac(_cle)
	if _echec == "":
		_echec = await _attendre_les_dragons(_cle)
	_mains.lacher_tout()
	if _echec == "" and not _etape_passee(_cle):
		_commencer_le_combat()
	elif _echec != "":
		_noter(_echec)
	return true


## Pour la quête 14, quand Cethiel est encore là : le même combat, avec les mains d'un autre module.
func reprendre(arbre: SceneTree, heros: CharacterBody3D, mains, vivres, duel: Node, dire: Callable) -> void:
	_arbre = arbre
	_heros = heros
	_combat = heros.get_node("CombatJoueur")
	_mains = mains
	_vivres = vivres
	_duel = duel
	noter = dire
	_hasard.seed = 13
	_commencer_le_combat()


## Une image de ce combat-là ; qui l'appelle envoie les touches (mains.appliquer).
func une_image() -> void:
	_temps += 1.0 / 60.0
	if not _vivres.image(false):
		if not _salve_en_route():
			_vivres.boire_si_il_faut()
		_cerveau()


## Une image du combat ; faux quand il n'y a plus rien à faire ici.
func image(_pilote: SceneTree, _etape: Dictionary) -> bool:
	if _echec != "" or _boss == null:
		return false
	if _etape_passee(_cle) or not _vivant() or _temps - _debut_combat > COMBAT_MAX_S:
		return false
	if not is_instance_valid(_boss) or not _boss.est_vivant():
		# Elle est tombée : l'histoire l'entend un instant après.
		_attend_l_histoire += 1.0 / 60.0
		_mains.appliquer(1.0 / 60.0)
		_temps += 1.0 / 60.0
		return _attend_l_histoire < 5.0
	var stats: Node = _heros.get_node("StatsVitales")
	_bas = minf(_bas, float(stats.pv_courants) / maxf(stats.pv_max, 1.0))
	_reste_min = minf(_reste_min, float(_boss.personnage.obtenir_pv()) / maxf(_boss.pv_max, 1.0))
	# Au sac (une potion) : il ne fait rien d'autre ; jamais pendant une salve de runes.
	if not _vivres.image(false):
		if not _salve_en_route():
			_vivres.boire_si_il_faut()
		_cerveau()
	if _temps - _derniere_ligne >= 15.0:
		_derniere_ligne = _temps
		_noter("combat %.0f s : Cethiel %d %%, héros %d %%, %s m d'elle, roche %s, moment %s" % [_temps - _debut_combat,
			roundi(100.0 * _boss.personnage.obtenir_pv() / maxf(_boss.pv_max, 1.0)), roundi(100.0 * stats.pv_courants / maxf(stats.pv_max, 1.0)),
			"%.0f" % _boss.distance_bord(_heros.global_position), "ouverte" if _duel.est_ouverte() else "fermée", _duel.moments.get("rang")])
	_mains.appliquer(1.0 / 60.0)
	_temps += 1.0 / 60.0
	return true


func fin(_pilote: SceneTree, _etape: Dictionary) -> void:
	if _mains != null:
		_mains.lacher_tout()
	if _boss == null:
		bilan = {"gagne": _etape_passee(_cle), "mort": not _vivant(), "echec": _echec}
		return
	if is_instance_valid(_duel) and _duel.coups.joueur_touche.is_connected(_sur_coup):
		_duel.coups.joueur_touche.disconnect(_sur_coup)
	var gagne: bool = not is_instance_valid(_boss) or not _boss.est_vivant() or _etape_passee(_cle)
	var reste := 0.0 if gagne else _reste_min  # sa vie la plus basse : à la mort du héros, elle se soigne
	var coups := 0
	for a in _pris:
		coups += int(_pris[a])
	bilan = {"gagne": gagne, "mort": not _vivant(), "duree_s": roundi(_temps - _debut_combat), "vie_cethiel": roundi(reste * 100.0),
		"coups_recus": coups, "pris": _pris.duplicate(), "vie_au_plus_bas": roundi(_bas * 100.0), "esquives": _esquives,
		"dashs": _dashs, "blocages": _blocages, "roulades": _roulades, "bues": _vivres.bues if _vivres != null else 0, "achats": _vivres.achats.duplicate() if _vivres != null else [], "gestes": _mains.gestes.duplicate()}
	_noter("combat fini : Cethiel %s en %d s ; vie de Cethiel %d %% au plus bas ; %d coups reçus %s ; vie du héros au plus bas %d %% ; %d esquives, %d dashs, %d blocages" % [
		"tuée" if gagne else ("PAS tuée, héros mort" if bilan["mort"] else "PAS tuée, temps passé"), bilan["duree_s"], bilan["vie_cethiel"],
		coups, _pris, bilan["vie_au_plus_bas"], _esquives, _dashs, _blocages])


func _commencer_le_combat() -> void:
	_boss = _duel.cethiel
	_debut_combat = _temps
	var stats: Node = _heros.get_node("StatsVitales")
	_duel.coups.joueur_touche.connect(_sur_coup)
	_noter("combat : Cethiel %d / %d de vie ; héros %d / %d, arme « %s » ; barre : %s" % [_boss.personnage.obtenir_pv(), _boss.pv_max,
		stats.pv_courants, stats.pv_max, _arme(), _barre()])


func _cle_de(pilote: SceneTree) -> String:
	var histoire: Node = pilote.root.get_node_or_null("Histoire")
	return str(histoire.deroulement.cle_de_l_etape()) if histoire != null and histoire.get("deroulement") != null else ""


# --- Avant le combat -------------------------------------------------------------------

func _aller_au_lac(cle: String) -> String:
	var but := LAC + (_heros.global_position - LAC).normalized() * PRES_DU_LAC
	but.y = 0.0
	var horloge := [_temps]
	var arreter := func() -> bool:
		return not _vivant() or _etape_passee(cle) or Bulle.distance_a_plat(_heros.global_position, LAC) < PRES_DU_LAC
	var dit: String = await _mains.marcher(but, 3.0, MARCHE_MAX_S, arreter, horloge)
	_avancer_l_horloge(float(horloge[0]) - _temps)
	if not _vivant():
		return "mort en marchant vers le lac"
	if _etape_passee(cle):
		return "étape finie en chemin"
	if dit != "" and Bulle.distance_a_plat(_heros.global_position, LAC) > PRES_DU_LAC + 3.0:
		return "PILOTE : vers le lac, " + dit
	_noter("au lac : %.0f m du milieu" % Bulle.distance_a_plat(_heros.global_position, LAC))
	return ""


func _attendre_les_dragons(cle: String) -> String:
	var depart := _temps
	while _temps - depart < ATTENTE_MAX_S:
		_duel = _arbre.get_first_node_in_group("duel_dragons")
		if is_instance_valid(_duel) and _duel.is_inside_tree() and is_instance_valid(_duel.get("cethiel")):
			_noter("les dragons sont là après %.0f s ; Cethiel à %.0f m" % [_temps - depart, _heros.global_position.distance_to(_duel.cethiel.global_position)])
			return ""
		if _etape_passee(cle):
			return "étape finie avant le combat"
		if not _vivant():
			return "mort en attendant les dragons"
		# Comme un joueur qui attend : face au lac, il se défend seulement s'il le faut. Des morts d'une vague l'y
		# suivent parfois : il restait là, frappé jusqu'à sa mort (052802 et 052946, 71 s sans un geste).
		if _arbre.has_method("_se_defendre") and _arbre._ennemi_eveille(18.0) != null:
			_mains.lacher_tout()
			var avant: float = _arbre._temps
			await _arbre._se_defendre(null)
			_temps += _arbre._temps - avant
			if not _vivant():
				return "mort en attendant les dragons"
		_mains.tourner_vers(LAC)
		await _image()
	return "JEU : aucun dragon au lac en %.0f s d'attente (groupe « duel_dragons » vide)" % ATTENTE_MAX_S


# --- Le combat -------------------------------------------------------------------------

func _sur_coup(_qui: String, attaque: String) -> void:
	_pris[attaque] = int(_pris.get(attaque, 0)) + 1
	_noter("touché par « %s », à %.1f m d'elle, vie %d" % [attaque, _duel.cethiel.distance_bord(_heros.global_position) if is_instance_valid(_duel.cethiel) else -1.0,
		_heros.get_node("StatsVitales").pv_courants])


## Une image : se sauver de ce qu'on voit au sol, sinon tirer, de loin.
func _cerveau() -> void:
	if Etourdissement.est_etourdi(_heros) or not is_instance_valid(_duel.cethiel):
		return
	if not _parer_les_runes() and not _esquiver():
		var calme: bool = _runes_dans() > 2.6 and not _dans_le_feu(_heros.global_position, 1.2) and _zones().is_empty() \
				and (_duel.est_ouverte() or _duel.cethiel.distance_bord(_heros.global_position) > 8.0)
		# Bas, il n'attend plus que tout soit calme : une seconde sans rien qui tombe sur lui suffit au
		# Soin, trois dixièmes de sa vie. En 047514 il ne l'a jamais lancé, et il est mort à 12 %.
		var stats: Node = _heros.get_node("StatsVitales")
		if not calme and stats.pv_courants < stats.pv_max * 0.45:
			calme = _runes_dans() > 1.6 and not _dans_le_feu(_heros.global_position, 1.0) \
				and not _zones().any(func(z: Array) -> bool: return z[1].call(_heros.global_position))
		if calme and _mains.se_soigner():
			return
		if not _preparer_la_boule():
			_tirer_sur_elle()


# La boule de feu fait trois fois le tir puissant, mais demande une seconde et demie sans
# bouger : seulement quand rien n'est annoncé sur lui, ni runes en route, et elle à portée.
func _preparer_la_boule() -> bool:
	if _voisin_a_abattre() != null:
		return false
	var cible: Node3D = _duel.couvee.a_abattre()
	if cible == null:
		cible = _duel.cethiel
	var ici := _heros.global_position
	if not _mains.vise(cible) or not _mains.en_vue(cible) or cible.global_position.distance_to(ici) > 36.0 \
			or _runes_dans() < 2.2 or _dans_le_feu(ici, 1.2) or _zones().any(func(z: Array) -> bool: return z[1].call(ici)):
		return false
	# Trop près d'elle, le coup de pied arrive avant la fin ; roche ouverte, elle ne frappe pas.
	if not _duel.est_ouverte() and _duel.cethiel.distance_bord(ici) < 8.0:
		return false
	if not _mains.incanter("boule_de_feu"):
		return false
	_mains.tourner_vers(cible.global_position)
	return true


# Secondes avant la prochaine salve de runes en route ; INF : aucune.
func _runes_dans() -> float:
	var dans := INF
	for runes: Node in _arbre.get_nodes_in_group(&"runes_boss"):
		if runes.salve_en_cours():
			dans = minf(dans, float(runes._salve_dans))
	return dans

# --- Ce qu'il voit (recopié de pilote_dragons.gd, en lecture seule) -----------------------

func _zones() -> Array:
	var zones := []
	var boss: Node3D = _duel.cethiel
	var attaques: Node = _duel.attaques
	if attaques.genre == "pique" and attaques.phase in [attaques.Phase.ANNONCE, attaques.Phase.PIQUE]:
		var fiche: Dictionary = attaques.reglages["pique"]
		var reste: float = fiche["annonce_s"] - attaques._temps if attaques.phase == attaques.Phase.ANNONCE \
				else fiche["descente_s"] - attaques._temps
		var centre: Vector3 = attaques.zone_centre
		zones.append(["pique %s" % centre, func(p: Vector3) -> bool:
			return Bulle.distance_a_plat(p, centre) < float(fiche["rayon_m"]) + MARGE, reste])
	if is_instance_valid(boss._zone):
		var nom := "cethiel %d" % boss._zone.get_instance_id()
		match boss.phase:
			boss.Phase.PIED:
				zones.append([nom, func(p: Vector3) -> bool:
					return boss.distance_bord(p) < float(boss.reglages["pied"]["rayon"]) + MARGE, boss.temps])
			boss.Phase.RECUL, boss.Phase.SOUFFLE:
				zones.append([nom, _dans_le_secteur, boss.temps if boss.phase == boss.Phase.RECUL else 0.0])
			boss.Phase.BALANCE, boss.Phase.CHARGE:
				zones.append([nom, _dans_le_couloir, boss.temps if boss.phase == boss.Phase.BALANCE else 0.0])
	if is_instance_valid(_duel._griffes._zone):
		var griffes: Node = boss.get_node("Griffes")
		zones.append(["griffes %d" % _duel._griffes._zone.get_instance_id(), func(p: Vector3) -> bool:
			return boss.distance_bord(p) < float(griffes.reglages["portee_m"]) + MARGE \
					and _ecart(p) < float(griffes.reglages["angle_deg"]) / 2.0 + 8.0, _duel._griffes._annonce])
	for menace: Array in _duel.couvee.menaces():
		var qui: Object = menace[0].get_object()
		zones.append(["couvée %d %s" % [qui.get_instance_id(), qui.get("_but")], menace[0], menace[1]])
	for porteur: Variant in [boss, _duel.combat.cible]:
		var runes: Node = porteur.get_node_or_null("Runes") if is_instance_valid(porteur) else null
		if runes != null and runes.salve_en_cours() and runes.doree == null:
			zones.append(["runes %s" % runes._but, func(p: Vector3) -> bool:
				return Bulle.distance_a_plat(p, runes._but) < float(runes._reglages["rayon_m"]) + MARGE, runes._salve_dans])
	# Les autres : un garde du château qui vient sur lui frappe pour un tiers de sa vie.
	var dragons: Array = [boss, _duel.combat.cible, _duel.couvee.a_abattre()]
	for e: Node in _arbre.get_nodes_in_group("ennemis"):
		if not e is Node3D or e in dragons or not e.is_inside_tree() or not e.has_method("est_vivant") or not e.est_vivant() \
				or (e as Node3D).global_position.distance_to(_heros.global_position) > VOISIN_VU_M:
			continue
		zones.append(["voisin %d" % e.get_instance_id(), func(p: Vector3) -> bool:
			return is_instance_valid(e) and Bulle.distance_a_plat(p, e.global_position) < VOISIN_M, 0.6])
	for coup: Array in _mains.coups_annonces(_heros.global_position, 12.0):
		zones.append(coup)
	# Un gardien des îles descendu après lui : ses zones, comme sur son île (gardiens.gd).
	var garde: Node = _arbre.get_first_node_in_group("gardiens_iles")
	var gardien: Variant = garde.get("gardien") if garde != null else null
	if is_instance_valid(gardien) and gardien.is_inside_tree() and gardien.global_position.distance_to(_heros.global_position) < 20.0:
		for zone: Dictionary in gardien.zones:
			zones.append(["gardien %d" % gardien.zones.find(zone), func(p: Vector3) -> bool:
				return is_instance_valid(gardien) and range(4).any(func(i: int) -> bool:
					return gardien.touche(zone, p + Vector3(MARGE, 0.0, 0.0).rotated(Vector3.UP, i * PI / 2.0))), 0.6])
	var salve: Node = boss._salve
	for i in range(salve._impacts, salve.zones.size()):
		var centre: Vector3 = salve.zones[i]
		zones.append(["météorite %s" % centre, func(p: Vector3) -> bool:
			return Bulle.distance_a_plat(p, centre) < float(salve._reglages["rayon"]) + MARGE * 0.5,
			float(salve._reglages["annonce"]) + i * float(salve._reglages["intervalle"]) - salve.temps])
	return zones


func _dans_le_secteur(p: Vector3) -> bool:
	var boss: Node3D = _duel.cethiel
	var souffle: Dictionary = boss.reglages["souffle"]
	var loin := Bulle.distance_a_plat(p, boss.global_position)
	return loin < float(souffle["portee"]) + MARGE \
			and deg_to_rad(maxf(_ecart(p) - float(souffle["demi_angle"]), 0.0)) * loin < MARGE


func _dans_le_couloir(p: Vector3) -> bool:
	var boss: Node3D = _duel.cethiel
	var vers := Vector2(p.x - boss.global_position.x, p.z - boss.global_position.z)
	var devant := Vector2(boss.avant().x, boss.avant().z)
	var reste: float = boss._avant_du_corps() + boss._longueur - boss._parcouru * (1.0 if boss.phase == boss.Phase.CHARGE else 0.0)
	return vers.dot(devant) > 0.0 and vers.dot(devant) < reste + MARGE \
			and absf(devant.cross(vers)) < float(boss._demi_couloir()) + MARGE


func _ecart(p: Vector3) -> float:
	var boss: Node3D = _duel.cethiel
	var vers := Vector3(p.x - boss.global_position.x, 0.0, p.z - boss.global_position.z)
	return rad_to_deg(boss.avant().angle_to(vers)) if vers.length() > 0.1 else 0.0


# Celles qu'il a eu le temps de voir (REACTION après leur apparition).
func _dangers() -> Array:
	var dangers := []
	for zone: Array in _zones():
		if not _vues.has(zone[0]):
			_vues[zone[0]] = _temps
		if _temps - float(_vues[zone[0]]) >= REACTION:
			dangers.append(zone)
	return dangers


func _dans_le_feu(point: Vector3, marge: float) -> bool:
	var attaques: Node = _duel.attaques
	return (attaques.arcs + attaques.flaques).any(func(feu) -> bool: return feu.menace(point, attaques._horloge, marge))


func _quitte_le_lac(point: Vector3) -> bool:
	var loin := Bulle.distance_a_plat(point, LAC)
	return loin > LOIN_DU_LAC and loin > Bulle.distance_a_plat(_heros.global_position, LAC)


func _voie_vers(vers: Vector3) -> Vector3:
	var espace = _duel.espace
	var besoin := minf(vers.length() - 3.0, 8.0)
	if espace.longueur_vers(vers) >= besoin:
		return vers.normalized()
	var choisie := Vector3.ZERO
	var angle := PI * 0.6
	for i in espace.directions:
		var ecart: float = absf(espace.sens(i).angle_to(vers))
		if espace.libre[i] >= maxf(besoin, 4.0) and ecart < angle:
			angle = ecart
			choisie = espace.sens(i)
	return choisie


# --- Ce qu'il fait, avec les mains ---------------------------------------------------------

# Les runes dorées : il pare (blocage) juste avant l'impact, tourné vers elle.
# Les runes dorées suivent le héros et touchent à coup sûr ; pendant l'or plein (« fenetre_s »),
# un dash les fait passer à côté, un bouclier levé les renvoie (salve_doree.gd). Il dashe
# d'abord (deux secondes de recharge ; la parade d'une arme à deux mains en a 38), une fois par
# salve ; si le dash n'est pas parti dans les trois images, il lève sa garde.
func _parer_les_runes() -> bool:
	if not Catalogue.systeme_actif("runes_a_parer"):
		return false
	for runes: Node in _arbre.get_nodes_in_group(&"runes_boss"):
		if runes.doree == null or not runes.salve_en_cours():
			continue
		var fenetre: float = runes.doree.reglage("fenetre_s")
		if _salve_vue != runes or runes._salve_dans > _vu_a:
			_salve_vue = runes
			_parade = clampf(_hasard.randfn(fenetre * 0.6, 0.04), 0.06, fenetre - 0.03)
			_tente_a = -1.0
		_vu_a = runes._salve_dans
		if runes._salve_dans <= _parade:
			if _tente_a < 0.0:
				_tente_a = _temps
				# Le bouclier d'abord : il coupe le geste en cours, renvoie la salve et ouvre la roche.
				# Le dash, lui, attend la fin d'un tir, et passe alors l'or plein.
				if _mains.lancer("blocage"):
					_blocages += 1
					_noter("runes dorées : blocage, %.2f s avant l'impact" % runes._salve_dans)
				elif _mains.lancer("dash"):
					_dashs += 1
					_noter("runes dorées : dash (blocage pas prêt), %.2f s avant l'impact" % runes._salve_dans)
			elif _temps - _tente_a > 0.05 and not _combat.en_dash() and not _combat.bouclier_leve() and _mains.lancer("blocage"):
				_blocages += 1
				_noter("runes dorées : le dash n'est pas parti, blocage, %.2f s avant l'impact" % runes._salve_dans)
			return true
		# Il garde ses mains libres juste avant : un geste en cours retarderait la réponse.
		if runes._salve_dans <= fenetre + MAINS_LIBRES_S:
			_esquiver()
			return true
		return false
	_salve_vue = null
	return false


func _esquiver() -> bool:
	var dangers := _dangers()
	var ici := _heros.global_position
	var menace := dangers.any(func(z: Array) -> bool: return z[1].call(ici))
	var brule := _dans_le_feu(ici, 0.6)
	if not menace and not brule:
		if _fuite == null or dangers.is_empty():
			_fuite = null
			return false
		_tirer()
		return true  # sorti : il attend que ça tombe, en tirant
	var noms := ",".join(dangers.map(func(z: Array) -> String: return z[0])) + str(brule)
	if _fuite == null or noms != _devant or Bulle.distance_a_plat(_fuite, ici) < 0.5:
		_devant = noms
		_fuite = _choisir_la_sortie(dangers)
		if _fuite != null:
			_esquives += 1
			if _esquives <= 5 or _esquives % 10 == 0:
				_noter("esquive n° %d : %s ; vers %s" % [_esquives, noms.left(80), (_fuite as Vector3).snappedf(0.1)])
	# Le coup vient de devant : la roulade arrière, si elle retombe hors de tout et pas dans le feu.
	var derriere_lui: Vector3 = ici - _mains.devant() * 6.0
	if menace and not brule and not _salve_en_route() and not _dans_le_feu(derriere_lui, 0.8) and not _quitte_le_lac(derriere_lui) \
			and _mains.bondir_en_arriere(dangers):
		_roulades += 1
		_noter("roulade arrière hors de %s" % noms.left(60))
		return true
	if _fuite == null:
		return false
	_mains.aller_vers(_fuite)
	var vers: Vector3 = ((_fuite as Vector3) - ici) * Vector3(1, 0, 1)
	var presse := dangers.any(func(z: Array) -> bool:
		return z[1].call(ici) and z[2] < Bulle.distance_a_plat(_fuite, ici) / 10.0 + 0.1)
	var derriere: bool = vers.length() > 0.3 and absf(_mains.devant().signed_angle_to(vers, Vector3.UP)) > deg_to_rad(110.0)
	if presse or brule or derriere:
		# Pressé ou la sortie derrière lui : il se tourne vers elle (le dash part sur son cap).
		_mains.tourner_vers(_fuite)
		# Une salve de runes en route : le dash est à elle (sa recharge passerait l'or plein).
		if (presse or brule) and not _salve_en_route() and vers.length() > 0.5 and vers.normalized().dot(_mains.devant()) > 0.7 and _mains.lancer("dash"):
			_dashs += 1
	else:
		_mains.tourner_vers(_duel.cethiel.global_position)
	return true


func _salve_en_route() -> bool:
	for runes: Node in _arbre.get_nodes_in_group(&"runes_boss"):
		if runes.doree != null and runes.salve_en_cours():
			return true
	return false


func _choisir_la_sortie(dangers: Array) -> Variant:
	var presse := INF
	for z: Array in dangers:
		if z[1].call(_heros.global_position):
			presse = minf(presse, z[2])
	dangers = dangers.filter(func(z: Array) -> bool: return z[2] < presse + 0.6)
	var ici := _heros.global_position
	var boss: Node3D = _duel.cethiel
	var espace = _duel.espace
	var choisie: Variant = null
	var meilleur := INF
	for i in 32:
		var sens := Vector3.FORWARD.rotated(Vector3.UP, i * TAU / 32.0)
		for pas in range(1, 11):
			var loin := pas * 2.0
			var point := ici + sens * loin
			if boss.distance_bord(point) < 0.6:
				continue
			if espace.decor[espace.indice(sens)] < loin or _dans_le_feu(point, 0.8) \
					or dangers.any(func(z: Array) -> bool: return z[1].call(point)):
				continue
			# Un archer veut rester à distance de tir : loin d'elle coûte moins que près.
			var cout := loin + 0.15 * absf(boss.distance_bord(point) - _distance_de_tir())
			if _quitte_le_lac(point):
				cout += 12.0
			cout += 0.8 * maxf(Bulle.distance_a_plat(point, LAC) - AU_MILIEU_M, 0.0)
			# Près de l'escalier des îles, il réveille le gardien de la première, qui saute et le suit :
			# trois coups d'un tiers de sa vie (047514).
			cout += 4.0 * maxf(ESCALIER_M - Geometry2D.get_closest_point_to_segment(Vector2(point.x, point.z),
				PIED_DE_L_ESCALIER, PIED_DE_L_ESCALIER + Vector2(16.0, 0.0)).distance_to(Vector2(point.x, point.z)), 0.0)
			if espace.longueur_vers(sens) < loin:
				cout += 15.0
			for k in range(1, 4):
				if boss.distance_bord(ici.lerp(point, k / 4.0)) < 0.2:
					cout += 8.0
					break
			if cout < meilleur:
				meilleur = cout
				choisie = point
	return choisie


func _tirer_sur_elle() -> void:
	var voisin := _voisin_a_abattre()
	if voisin != null:
		_tirer(voisin)
		return
	var boss: Node3D = _duel.couvee.a_abattre()
	if boss == null:
		boss = _duel.cethiel
	_mains.cibler(boss, 2.0 if boss == _duel.cethiel else 0.8)
	var bord: float = boss.distance_bord(_heros.global_position) if boss.has_method("distance_bord") \
			else Bulle.distance_a_plat(boss.global_position, _heros.global_position)
	var butoir: Variant = _ou_la_fracasser() if boss == _duel.cethiel else null
	if butoir != null:
		if Bulle.distance_a_plat(butoir, _heros.global_position) > 1.5:
			var pas := _voie_vers((butoir - _heros.global_position) * Vector3(1, 0, 1))
			if pas != Vector3.ZERO:
				_mains.aller_vers(_heros.global_position + pas * 5.0)
		_tirer(boss)
		return
	if boss == _duel.cethiel:
		if bord < _distance_de_tir() and not _duel.est_ouverte():
			_s_eloigner(boss)
		elif bord >= TIR * 1.4 or not _mains.en_vue(boss):
			var sens := _voie_vers(boss.global_position - _heros.global_position)
			if sens != Vector3.ZERO:
				_mains.aller_vers(_heros.global_position + sens * 5.0)
	elif bord > TIR:
		_mains.aller_vers(boss.global_position)
	_tirer(boss)


# Mal en point, il prend du champ : le souffle et les griffes de près tuent en deux coups.
func _distance_de_tir() -> float:
	var stats: Node = _heros.get_node("StatsVitales")
	return TIR + 6.0 if float(stats.pv_courants) < 0.55 * float(stats.pv_max) else TIR


# Un squelette ordinaire venu dans le combat : deux tirs l'abattent ; laissé, il frappe pour un
# tiers de sa vie et tient toutes les sorties. Seulement éveillé, tout près et en vue.
func _voisin_a_abattre() -> Node3D:
	var choisi: Node3D = null
	var loin := VOISIN_VU_M + 4.0
	for e: Node in _arbre.get_nodes_in_group("ennemis"):
		if not e is Node3D or e in [_duel.cethiel, _duel.combat.cible, _duel.couvee.a_abattre()] or not e.is_inside_tree() \
				or not e.has_method("est_vivant") or not e.est_vivant() or e.get("etat") == null \
				or not int(e.get("etat")) in [1, 2, 3] or int(e.get("pv_max") if e.get("pv_max") != null else 0) > 15000:
			continue
		var ici := Bulle.distance_a_plat(e.global_position, _heros.global_position)
		if ici < loin and _mains.en_vue(e):
			loin = ici
			choisi = e
	return choisi


func _tirer(cible: Node3D = null) -> void:
	if cible == null:
		cible = _voisin_a_abattre()
	if cible == null:
		cible = _duel.cethiel
	if cible != _duel.cethiel:
		_mains.cibler(cible, 1.5)
	_mains.tourner_vers(cible.global_position)
	if _runes_dans() < MAINS_LIBRES_S + 0.35:
		return
	_mains.lancer("pluie_fleches_elfe")
	_mains.lancer("coup_puissant")
	_mains.lancer("fleche_explosive")
	_mains.lancer("tir_en_eventail")
	_mains.lancer("coup_rapide")


func _s_eloigner(boss: Node3D) -> bool:
	var espace = _duel.espace
	var d_elle: Vector3 = _heros.global_position - boss.global_position
	d_elle.y = 0.0
	var choisie := Vector3.ZERO
	var meilleur := 6.0
	for i in espace.directions:
		if _quitte_le_lac(_heros.global_position + espace.sens(i) * 5.0):
			continue
		var valeur: float = espace.libre[i] * (0.5 + 0.5 * cos(espace.sens(i).angle_to(d_elle))) \
			- 0.5 * maxf(Bulle.distance_a_plat(_heros.global_position + espace.sens(i) * 8.0, LAC) - AU_MILIEU_M, 0.0)
		if valeur > meilleur:
			meilleur = valeur
			choisie = espace.sens(i)
	if choisie == Vector3.ZERO:
		return false
	_mains.aller_vers(_heros.global_position + choisie * 5.0)
	return true


# Seule, elle va charger : la place d'où sa course finit contre un rocher ou la rive.
func _ou_la_fracasser() -> Variant:
	if not _duel.rage_bientot(4.0) or _duel.est_ouverte():
		_appat = null
		_appat_a = -1.0
		return null
	if _appat_a >= 0.0 and _temps - _appat_a < 0.5:
		return _appat
	_appat_a = _temps
	_appat = null
	var boss: Node3D = _duel.cethiel
	var museau: float = boss._avant_du_corps()
	var meilleur := 25.0
	for i in 16:
		var sens := Vector3.FORWARD.rotated(Vector3.UP, i * TAU / 16.0)
		var course: float = _duel.jusqu_au_butoir(sens, 30.0)
		if course < float(_duel.reglages["roche"]["elan_m"]) + 1.0 or course > 30.0:
			continue
		var point: Vector3 = boss.global_position + sens * (museau + clampf(course - 3.0, 3.0, 12.0))
		var loin := Bulle.distance_a_plat(point, _heros.global_position)
		if course - 12.0 < float(_duel.reglages["rage"]["depasse_m"]) - 2.0 and loin < meilleur and not _dans_le_feu(point, 1.0):
			meilleur = loin
			_appat = point
	return _appat


# --- Outils ------------------------------------------------------------------------------

func _image() -> void:
	await _mains.image_suivante()
	_temps += 1.0 / 60.0


func _avancer_l_horloge(secondes: float) -> void:
	_temps += secondes


func _vivant() -> bool:
	if not is_instance_valid(_heros) or not _heros.is_inside_tree():
		return false
	var combat := _heros.get_node_or_null("CombatJoueur")
	return combat != null and combat.est_vivant()


func _etape_passee(cle: String) -> bool:
	var histoire := _arbre.root.get_node_or_null("Histoire")
	if histoire == null or histoire.get("deroulement") == null:
		return false
	return histoire.deroulement.cle_de_l_etape() != cle


func _arme() -> String:
	return str(_arbre.root.get_node("Joueur").personnage.equipement.obtenir("arme"))


func _barre() -> String:
	var ids: PackedStringArray = []
	for id in ["coup_puissant", "coup_rapide", "blocage", "dash", "lancer_poignards"]:
		ids.append("%s→%s" % [id, str(_mains.case_de(id) + 1) if _mains.case_de(id) >= 0 else "absent"])
	return ", ".join(ids)


func _noter(texte: String) -> void:
	if noter.is_valid():
		noter.call("q13 : " + texte)
	else:
		print("q13 : " + texte)
