extends RefCounted
## =============================================================================
## pilote_dragons.gd — Un joueur simulé contre Cethiel et Vorndrak, pour les tests
## =============================================================================
## Il joue avec les vraies touches et les vraies capacités, à l'épée, un temps de
## réaction humain, et ne connaît d'une attaque que la zone qu'on voit au sol.
##   var pilote := Pilote.new(heros, duel)
##   pilote.jouer(delta)    à chaque image physique
## « reaction » : secondes entre la zone qui paraît et sa course. « rate » : part des
## zones qu'il ne voit pas. « a_l_arc » : il reste loin d'elle et tire.

const Etourdissement := preload("res://scripts/etourdissement.gd")
const Bulle := preload("res://scripts/bulle_monde.gd")
const TOUCHES := ["avancer", "reculer", "pas_gauche", "pas_droite", "sauter", "descendre"]
const VUE := 4.0          # rad/s, la main sur la souris
const MARGE := 0.7        # m : il ne s'arrête pas au ras d'une zone
const CONTACT := 1.3      # m du bord du corps : là où frappe l'épée
const TIR := 14.0         # m du bord du corps, à l'arc
## Il reste autour du lac : plus loin, il tombe sur les squelettes du château, et ses
## résultats mélangeraient deux combats.
const LAC := Vector3(100.0, 0.0, -105.0)
const LOIN_DU_LAC := 70.0

var reaction := 0.35
var rate := 0.0
var a_l_arc := false
var pare_les_runes := false
var _salve_vue: Node = null   # celle à laquelle il se prépare
## Il frappe aussi Vorndrak quand il est posé tout près.
var frappe_les_deux := false
var guide_la_rage := true    ## seule, il l'attire contre un rocher ou la rive
var _appat: Variant = null   # où il l'attend alors
var _appat_a := -1.0
var vise_vorndrak := false   ## à l'arc : lui d'abord, tant qu'il est là
var tentees := 0          # parades de runes tentées
var hasard := RandomNumberGenerator.new()
## À l'arc : l'endroit où il revient toujours tirer. null : il suit Cethiel.
var poste: Variant = null

var _heros: CharacterBody3D
var _combat: Node
var _duel: Node
var _temps := 0.0
var _vues := {}           # zone -> [instant où elle a paru, vue ou non]
var _fuite: Variant = null    # où il court
var _parade := -1.0       # secondes avant l'impact où il lèvera son bouclier ; -1 : pas décidé, 99 : non
var _vu_a := 0.0
var _devant := ""         # les zones pour lesquelles il a choisi cette place


func _init(heros: CharacterBody3D, duel: Node) -> void:
	_heros = heros
	_combat = heros.get_node("CombatJoueur")
	_duel = duel


static func tout_relacher() -> void:
	for touche: String in TOUCHES:
		Input.action_release(touche)


func jouer(delta: float) -> void:
	_temps += delta
	tout_relacher()
	if Etourdissement.est_etourdi(_heros) or not is_instance_valid(_duel.cethiel):
		return
	if not _parer_les_runes() and not _esquiver():
		_se_battre()
	if not Input.is_action_pressed("avancer"):
		var rig: Node3D = _heros.camera_rig
		rig.rotation.y = rotate_toward(rig.rotation.y, _heros.cap + PI, VUE * delta)


# --- En vol, contre Vorndrak -------------------------------------------------------------

## Une image du duel en vol : il s'écarte de la charge et des boules, sinon il reste au
## contact et frappe.
func voler(delta: float) -> void:
	_temps += delta
	tout_relacher()
	var volant: Node = _duel.combat
	var vol: Node = _heros.get_node("VolPlane")
	if not Etourdissement.est_etourdi(_heros) and is_instance_valid(volant.cible) and _duel.vol_aux_tornades():
		_voler_aux_tornades(vol, volant)
		return
	if Etourdissement.est_etourdi(_heros) or not vol.en_vol_de_combat() or not is_instance_valid(volant.cible):
		return
	_parer_les_runes()
	var ici := _heros.global_position
	var cible: Vector3 = volant.cible.global_position
	var sol: Vector3 = _duel.attaques._sol(ici)
	if _duel.attaques.sol_sous(ici) == null:  # très haut : le sol ne le presse plus de monter
		sol = ici + Vector3.DOWN * 80.0
	var attaque: Node = _duel.vol
	if attaque.dans_le_couloir(ici, MARGE) and (attaque.pas == attaque.Pas.FONCE or attaque._temps >= reaction):
		_marcher_vers(ici + _de_cote(ici, attaque._depart, attaque._sens) * 5.0)
		return
	if attaque.has_method("dans_la_queue") and attaque.dans_la_queue(ici, 0.4) \
			and (attaque.pas == attaque.Pas.BALAIE or attaque._temps >= reaction):
		# Il monte ; il descend s'il est déjà sous le milieu et loin du sol.
		Input.action_press("descendre" if ici.y + 1.0 < attaque._haut and ici.y > sol.y + 8.0 else "sauter")
		return
	for boule: Variant in volant._boules:  # sans type : une boule a pu s'éteindre depuis
		if not is_instance_valid(boule):
			continue
		var vers: Vector3 = ici + Vector3.UP - boule.global_position
		if vers.length() < 14.0 and vers.dot(boule.direction) > 0.0 and vers.cross(boule.direction).length() < 3.0:
			_marcher_vers(ici + _de_cote(ici, boule.global_position, boule.direction) * 5.0)
			return
	if volant._geste == "morsure" and volant._geste_temps >= reaction and Bulle.distance_a_plat(ici, volant._tete) < 9.0:
		_marcher_vers(ici + (ici - volant._tete) * Vector3(1, 0, 1))
		return
	if ici.y < sol.y + 8.0 or ici.y < cible.y - 1.5:
		Input.action_press("sauter")
	elif ici.y > cible.y + 1.5:
		Input.action_press("descendre")
	var ciblage: Node = _heros.get_node("Ciblage")
	if ciblage.cible_actuelle() != volant.cible:
		ciblage.attaquer(volant.cible)
	if Bulle.distance_a_plat(ici, cible) > 2.5:
		_marcher_vers(cible)
	else:
		_faire_face(cible)
	_combat.lancer("coup_puissant")
	_combat.lancer("coup_rapide")


## Il plane : trop bas, ou Vorndrak trop haut, il file vers la tornade la plus proche qu'il
## peut atteindre ; dedans, il monte jusqu'au-dessus de Vorndrak, puis sort vers lui ; au sol,
## il rejoint à pied le souffle chaud le plus proche, en s'écartant des tornades (elles
## blessent à pied). Sinon il se bat comme en vol (voler()), en planant.
var bas_m := 14.0          ## sous cette hauteur, il va remonter
var au_dessus_m := 8.0     ## dans une tornade, il sort à tant au-dessus de Vorndrak
var _remonte := false      # il est parti vers une tornade


func _voler_aux_tornades(vol: Node, volant: Node) -> void:
	var tornades: Node = _duel.tornades
	var ici := _heros.global_position
	var cible: Vector3 = volant.cible.global_position
	var hauteur: float = ici.y - _duel.attaques._hauteur_du_sol(ici.x, ici.z)
	var porteuse: Node3D = tornades.qui_porte(_heros)
	var ciblage: Node = _heros.get_node("Ciblage")
	if ciblage.cible_actuelle() != volant.cible:
		ciblage.attaquer(volant.cible)
	if porteuse != null:
		_remonte = false
		# Dedans : il tire en montant ; une morsure ou un crachat sur lui, il sort de côté ;
		# assez haut, il sort vers lui.
		if _esquiver_en_planant(ici, volant):
			return
		_faire_face(cible)
		_combat.lancer("coup_puissant")
		_combat.lancer("coup_rapide")
		if ici.y >= cible.y + au_dessus_m or ici.y >= porteuse.sommet() - 2.0:
			_marcher_vers(cible)
		return
	var proche: Node3D = _tornade_proche(tornades, ici)
	if not vol.actif():  # au sol : à pied jusqu'au souffle chaud le plus proche, loin des tornades
		if tornades.jete(_heros):
			return
		var souffle: Node3D = tornades.souffle_proche(ici)
		var danger := proche != null and Bulle.distance_a_plat(ici, proche.pied()) < float(tornades.reglages["rayon_m"]) + 6.0
		if danger:
			_marcher_vers(ici + (ici - proche.pied()) * Vector3(1, 0, 1))
		elif hauteur > float(tornades.reglages["en_tombant"]["hauteur_m"]) + 3.0 and proche != null:
			_marcher_vers(proche.pied())  # posé haut : il saute vers une tornade, la voile s'ouvre
		elif souffle != null:
			_marcher_vers(souffle.pied())
		return
	_remonte = _remonte or hauteur < bas_m or cible.y > ici.y + 10.0
	if _remonte and proche != null:
		_marcher_vers(proche.pied())
		return
	# Assez haut : il se bat en planant, comme en vol, et esquive de même.
	if _esquiver_en_planant(ici, volant):
		return
	if Bulle.distance_a_plat(ici, cible) > 2.5:
		_marcher_vers(cible)
	else:
		_faire_face(cible)
	_combat.lancer("coup_puissant")
	_combat.lancer("coup_rapide")


# Comme en vol (voler()), à plat : la charge, les crachats, la morsure. Vrai s'il esquive.
func _esquiver_en_planant(ici: Vector3, volant: Node) -> bool:
	var attaque: Node = _duel.vol
	if attaque.dans_le_couloir(ici, MARGE) and (attaque.pas == attaque.Pas.FONCE or attaque._temps >= reaction):
		_marcher_vers(ici + _de_cote(ici, attaque._depart, attaque._sens) * 5.0)
		return true
	for boule: Variant in volant._boules:  # sans type : une boule a pu s'éteindre depuis
		if not is_instance_valid(boule):
			continue
		var vers: Vector3 = ici + Vector3.UP - boule.global_position
		if vers.length() < 14.0 and vers.dot(boule.direction) > 0.0 and vers.cross(boule.direction).length() < 3.0:
			_marcher_vers(ici + _de_cote(ici, boule.global_position, boule.direction) * 5.0)
			return true
	if volant._geste == "morsure" and volant._geste_temps >= reaction and Bulle.distance_a_plat(ici, volant._tete) < 9.0:
		_marcher_vers(ici + (ici - volant._tete) * Vector3(1, 0, 1))
		return true
	return false


func _tornade_proche(tornades: Node, ici: Vector3) -> Node3D:
	var meilleure: Node3D = null
	for tornade: Node3D in tornades.vives():
		if meilleure == null or Bulle.distance_a_plat(ici, tornade.pied()) < Bulle.distance_a_plat(ici, meilleure.pied()):
			meilleure = tornade
	return meilleure


# De quel côté on sort le plus vite d'une trajectoire droite.
func _de_cote(ici: Vector3, depart: Vector3, sens: Vector3) -> Vector3:
	var cote := (sens * Vector3(1, 0, 1)).cross(Vector3.UP).normalized()
	return cote if (ici - depart).dot(cote) >= 0.0 else -cote


# --- Ce qu'il voit ------------------------------------------------------------------

# Toutes les zones au sol : [nom unique, point -> dedans ou non, secondes avant le coup].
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


# Degrés entre son regard et ce point.
func _ecart(p: Vector3) -> float:
	var boss: Node3D = _duel.cethiel
	var vers := Vector3(p.x - boss.global_position.x, 0.0, p.z - boss.global_position.z)
	return rad_to_deg(boss.avant().angle_to(vers)) if vers.length() > 0.1 else 0.0


# Celles qu'il a eu le temps de voir.
func _dangers() -> Array:
	var dangers := []
	for zone: Array in _zones():
		if not _vues.has(zone[0]):
			_vues[zone[0]] = [_temps, hasard.randf() >= rate]
		if _vues[zone[0]][1] and _temps - _vues[zone[0]][0] >= reaction:
			dangers.append(zone)
	return dangers


# --- Les runes de Cethiel -------------------------------------------------------------

# Il court vers elle et pare juste avant l'impact, comme une main humaine : il vise 0,15 s
# avant, à plus ou moins un dixième de seconde. S'il est trop loin, si autre chose le menace
# ou si son bouclier n'est pas prêt, il esquive comme d'habitude.
func _parer_les_runes() -> bool:
	for runes: Node in _heros.get_tree().get_nodes_in_group(&"runes_boss"):
		if not pare_les_runes or runes.doree == null or not runes.salve_en_cours():
			continue
		if _salve_vue != runes or runes._salve_dans > _vu_a:
			_salve_vue = runes
			tentees += 1
			var fenetre: float = runes.doree.reglage("fenetre_s")
			_parade = clampf(hasard.randfn(fenetre * 0.75, 0.04), 0.1, fenetre - 0.03) if hasard.randf() >= rate else -1.0
		_vu_a = runes._salve_dans
		if runes._salve_dans <= _parade and not _combat.bouclier_leve() and not _combat.en_dash():
			if not _combat.lancer("blocage"):
				_combat.lancer("dash")
			return true
		# Il garde ses mains libres juste avant : un coup en cours ferait lever le bouclier trop tard.
		if _parade > 0.0 and runes._salve_dans <= runes.doree.reglage("fenetre_s") + 0.25:
			_esquiver()
			return true
		return false
	_salve_vue = null
	return false


# --- Ce qu'il fait --------------------------------------------------------------------

func _esquiver() -> bool:
	var dangers := _dangers()
	var ici := _heros.global_position
	var menace := dangers.any(func(z: Array) -> bool: return z[1].call(ici))
	var brule := _dans_le_feu(ici, 0.6)
	if not menace and not brule:
		if _fuite == null or dangers.is_empty():
			_fuite = null
			return false
		if a_l_arc:
			_tirer()
		return true  # sorti : il attend que ça tombe
	var noms := ",".join(dangers.map(func(z: Array) -> String: return z[0])) + str(brule)
	if _fuite == null or noms != _devant or Bulle.distance_a_plat(_fuite, ici) < 0.5:
		_devant = noms
		_fuite = _choisir_la_sortie(dangers)
	if _fuite == null:
		return false
	_marcher_vers(_fuite)
	var presse := dangers.any(func(z: Array) -> bool:
		return z[1].call(ici) and z[2] < Bulle.distance_a_plat(_fuite, ici) / 10.0 + 0.1)
	if (presse or brule) and not _combat.lancer("dash") and presse:
		_combat.lancer("blocage")  # trop tard pour courir : il se protège
	return true


# La place sûre la plus proche, de préférence près d'elle, sans traverser un feu.
func _choisir_la_sortie(dangers: Array) -> Variant:
	# La plus pressée d'abord ; ce qui frappe bien après, il en sortira ensuite.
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
			var cout := loin + 0.25 * maxf(boss.distance_bord(point) - CONTACT, 0.0)
			if _quitte_le_lac(point):
				cout += 12.0
			if espace.longueur_vers(sens) < loin:
				cout += 15.0  # il faudrait traverser un feu
			# À travers son corps, il serait repoussé.
			for k in range(1, 4):
				if boss.distance_bord(ici.lerp(point, k / 4.0)) < 0.2:
					cout += 8.0
					break
			if cout < meilleur:
				meilleur = cout
				choisie = point
	return choisie


func _se_battre() -> void:
	var boss: Node3D = _duel.couvee.a_abattre()
	if boss == null and frappe_les_deux and _duel.attaques.phase == _duel.attaques.Phase.AU_SOL \
			and not _duel.est_ouverte() and _duel.combat.cible.distance_bord(_heros.global_position) < 9.0:
		boss = _duel.combat.cible
	if vise_vorndrak and not _duel.retire() and _duel.combat.cible.est_vivant():
		var lui: Node3D = _duel.combat.cible
		var visee: Node = _heros.get_node("Ciblage")
		if visee.cible_actuelle() != lui:
			visee.attaquer(lui)
		if _duel.cethiel.distance_bord(_heros.global_position) < _distance_de_tir():
			_s_eloigner(_duel.cethiel)
		else:
			_faire_face(lui.global_position)
		_combat.lancer("coup_puissant")
		_combat.lancer("coup_rapide")
		return
	if boss == null:
		boss = _duel.cethiel
	var ciblage: Node = _heros.get_node("Ciblage")
	if ciblage.cible_actuelle() != boss:
		ciblage.attaquer(boss)
	var bord: float = boss.distance_bord(_heros.global_position)
	var butoir: Variant = _ou_la_fracasser() if boss == _duel.cethiel else null
	if butoir != null:
		if Bulle.distance_a_plat(butoir, _heros.global_position) > 1.5:
			var pas := _voie_vers((butoir - _heros.global_position) * Vector3(1, 0, 1))
			if pas != Vector3.ZERO:
				_marcher_vers(_heros.global_position + pas * 5.0)
		if a_l_arc:
			_tirer()
		else:
			_faire_face(boss.global_position)
			_combat.lancer("lancer_poignards")
		return
	if a_l_arc and poste != null:
		if Bulle.distance_a_plat(poste, _heros.global_position) > 3.0:
			var sens := _voie_vers((poste - _heros.global_position) * Vector3(1, 0, 1))
			if sens != Vector3.ZERO:  # un feu lui barre la route : il tire d'où il est
				_marcher_vers(_heros.global_position + sens * 5.0)
		_tirer()
		return
	if a_l_arc and boss == _duel.cethiel:
		# Roche ouverte : il en profite, même s'il est près d'elle.
		var voulue := _distance_de_tir()
		if bord < voulue and not _duel.est_ouverte():
			_s_eloigner(boss)
		elif bord >= voulue * 1.4:
			_marcher_vers(_heros.global_position + _voie_vers(boss.global_position - _heros.global_position) * 5.0)
		_tirer()
		return
	var appat: Variant = _ou_l_attirer() if boss == _duel.cethiel else null
	if appat != null:
		if Bulle.distance_a_plat(appat, _heros.global_position) > 1.5:
			var chemin := _voie_vers((appat - _heros.global_position) * Vector3(1, 0, 1))
			if chemin != Vector3.ZERO:
				_marcher_vers(_heros.global_position + chemin * 5.0)
		else:
			_faire_face(boss.global_position)
		_combat.lancer("lancer_poignards")
		return
	if bord > CONTACT:
		var vers := boss.global_position - _heros.global_position
		vers.y = 0.0
		var sens := _voie_vers(vers)
		if sens != Vector3.ZERO:
			_marcher_vers(_heros.global_position + sens * 5.0)
	else:
		_faire_face(boss.global_position)
	if bord <= 2.4:
		_combat.lancer("coup_puissant")
		_combat.lancer("coup_rapide")
	_combat.lancer("lancer_poignards")


# Quand sa charge dans le feu ouvre sa roche : la place, à quelques mètres d'elle, qui a
# un feu dans le dos. Il l'attend là, puis s'écarte. null : aucune, ou rien à y gagner.
func _ou_l_attirer() -> Variant:
	if not _duel.moments.ouvre("charge dans le feu") or _duel.moments.ouvre("piqué de Vorndrak") or _duel.est_ouverte():
		return null
	var boss: Node3D = _duel.cethiel
	var choisie: Variant = null
	var meilleur := 22.0
	for i in 16:
		var sens := Vector3.FORWARD.rotated(Vector3.UP, i * TAU / 16.0)
		var point: Vector3 = boss.global_position + sens * (float(boss._avant_du_corps()) + 8.0)
		var feu: float = _duel.espace.jusqu_au_feu(point, sens, _duel._feux(), _duel.attaques._horloge)
		var loin := Bulle.distance_a_plat(point, _heros.global_position)
		if feu < 12.0 and loin < meilleur and not _dans_le_feu(point, 1.0) and not _quitte_le_lac(point):
			meilleur = loin
			choisie = point
	return choisie


# Seule, elle va charger : la place la plus proche d'où sa course finit contre un rocher, un
# mur ou la rive. Il l'y attend, puis s'écarte. null : aucune, ou ce n'est pas l'heure.
func _ou_la_fracasser() -> Variant:
	if not guide_la_rage or not _duel.rage_bientot(4.0) or _duel.est_ouverte():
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


# Les runes se parent de partout : rien ne l'oblige à s'approcher.
func _distance_de_tir() -> float:
	return TIR


# Avec un arc, les cases des coups tirent (Catalogue.capacite_selon_arme).
func _tirer() -> void:
	if not Input.is_action_pressed("avancer"):
		_faire_face(_duel.cethiel.global_position)
	_combat.lancer("coup_puissant")
	_combat.lancer("coup_rapide")


# Vers le côté le plus dégagé qui ne mène pas à elle ; faux s'il n'y en a pas.
func _s_eloigner(boss: Node3D) -> bool:
	var espace = _duel.espace
	var d_elle: Vector3 = _heros.global_position - boss.global_position
	d_elle.y = 0.0
	var choisie := Vector3.ZERO
	var meilleur := 6.0
	for i in espace.directions:
		if _quitte_le_lac(_heros.global_position + espace.sens(i) * 5.0):
			continue
		var valeur: float = espace.libre[i] * (0.5 + 0.5 * cos(espace.sens(i).angle_to(d_elle)))
		if valeur > meilleur:
			meilleur = valeur
			choisie = espace.sens(i)
	if choisie == Vector3.ZERO:
		return false
	_marcher_vers(_heros.global_position + choisie * 5.0)
	return true


# Trop loin, et plus loin encore que là où il est.
func _quitte_le_lac(point: Vector3) -> bool:
	var loin := Bulle.distance_a_plat(point, LAC)
	return loin > LOIN_DU_LAC and loin > Bulle.distance_a_plat(_heros.global_position, LAC)


# La direction la plus proche de [param vers] qui ne mène pas dans un feu ou un mur.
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


func _dans_le_feu(point: Vector3, marge: float) -> bool:
	var attaques: Node = _duel.attaques
	return (attaques.arcs + attaques.flaques).any(func(feu) -> bool: return feu.menace(point, attaques._horloge, marge))


func _faire_face(point: Vector3) -> void:
	var vers := point - _heros.global_position
	if Vector2(vers.x, vers.z).length() > 0.1:
		_heros.cap = atan2(vers.x, vers.z)


func _marcher_vers(point: Vector3) -> void:
	_faire_face(point)
	Input.action_press("avancer")
