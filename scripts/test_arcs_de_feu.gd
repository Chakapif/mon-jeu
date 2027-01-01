extends SceneTree
## =============================================================================
## test_arcs_de_feu.gd — La chasse aux arcs de feu du dragon volant
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_arcs_de_feu.gd
##
## Le joueur est déplacé à la main et les attaques avancées à pas fixe.

const PAS := 0.1
const DEPARTS := 50

var _nb_tests := 0
var _nb_echecs := 0
var _attaques: Node
var _dragon: Path3D
var _joueur: CharacterBody3D
var _stats: Node
var _navigation: Node
var _max_allumes := 0
var _ecarts_extinction: Array[float] = []
var _impacts: Array[float] = []
var _cycles := 0
var _cycle_faux := 0
var _temps_course := 0.0
var _sur_a := -100.0         # dernière fois en zone sûre, où rien n'attaque
var _annonces: Array = []   # [genre, heure] de la course en cours


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Tests des arcs de feu ===")
	Catalogue.choisir_reglages("essai")
	root.get_node("Joueur").relire_donnees()  # la carte ne le refera pas : ses réglages sont déjà là
	Catalogue.forcer_systeme("duel_dragons", false)  # la mécanique d'origine ; à deux : test_duel_dragons.gd
	var monde: Node3D = load("res://scenes/essai.tscn").instantiate()
	root.add_child(monde)
	Catalogue.forcer_systeme("coups_plafonnes", false)  # la règle d'origine ; plafonnés : test_dragons_un_coup.gd
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)  # la carte reste : on la regarde après la mort
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)
	for i in 5:
		await physics_frame
	_dragon = monde.find_child("DragonVolant", true, false)
	_attaques = _dragon.get_node("Attaques")
	_joueur = monde.find_child("Player", true, false)
	_stats = _joueur.get_node("StatsVitales")
	_navigation = load("res://scripts/navigation_ennemis.gd").pour(_attaques)
	var limite := Time.get_ticks_msec() + 180000
	while not _navigation.est_prete() and Time.get_ticks_msec() < limite:
		await physics_frame
	_verifier(_navigation.est_prete(), "carte de navigation prête")
	# Hors évènement la carte d'essai le met de côté, barrières comprises.
	_dragon.process_mode = Node.PROCESS_MODE_INHERIT
	_attaques.set_physics_process(false)
	# La chasse seule : la carte d'essai a maintenant un boss, qui changerait d'étape.
	for boss in get_nodes_in_group("boss"):
		boss.remove_from_group("boss")
		boss.get_parent().process_mode = Node.PROCESS_MODE_DISABLED
	_attaques.en_evenement = true
	_attaques.attaque_annoncee.connect(func(g: String) -> void:
		_annonces.append([g, _temps_course, _sur_a]))
	_dragon.set_process(false)
	_joueur.set_physics_process(false)
	paused = false

	var departs := _departs()
	_verifier(departs.size() == DEPARTS, "%d départs trouvés" % departs.size())
	for vitesse: float in [5.0, 10.0]:
		var vivants := 0
		for d in departs:
			var fin := await _course(d, vitesse, INF)
			if fin["vivant"] and fin["arrive"]:
				vivants += 1
			else:
				print("   mort ou bloqué : départ %s, %s" % [d, fin])
		_verifier(vivants == departs.size(), "à %d m/s, %d/%d arrivent vivants au lac"
				% [vitesse, vivants, departs.size()])
		for quand: float in [0.0, 12.0]:
			var brules := 0
			var comptes := 0
			var delais: Array[float] = []
			for d in departs:
				var fin := await _course(d, vitesse, quand)
				if fin["arrive"]:
					continue   # au lac avant de s'arrêter
				if fin["vivant"] and _attaques.en_zone_sure(fin["ou"]):
					continue   # arrêté au village ou dans la cour : rien n'y attaque
				comptes += 1
				if fin["vivant"]:
					print("   survit à l'arrêt : %s, au lac %s" % [fin["ou"], _attaques.arrive(fin["ou"])])
				if not fin["vivant"]:
					brules += 1
					delais.append(fin["arret"])
			delais.sort()
			_verifier(brules == comptes, "à %d m/s, arrêt à %d s : %d/%d brûlés, arrêt toléré %s"
					% [vitesse, quand, brules, comptes, "—" if delais.is_empty()
					else "%.1f à %.1f s (médiane %.1f)" % [delais[0], delais[-1], delais[delais.size() / 2]]])
	_verifier(_max_allumes <= 2, "jamais plus de deux arcs allumés (maximum %d)" % _max_allumes)
	var pire := 0.0
	for e in _ecarts_extinction:
		pire = maxf(pire, absf(e - 2.0))
	_verifier(not _ecarts_extinction.is_empty() and pire <= PAS + 0.001,
			"%d arcs éteints 2 s après l'allumage complet du suivant (écart %.2f s)"
			% [_ecarts_extinction.size(), pire])
	_verifier(_cycle_faux == 0 and _cycles > 0,
			"piqué, mur, piqué, mur, une attaque toutes les 5 s (%d annonces vues, %d écart(s))"
			% [_cycles, _cycle_faux])
	print("=== %d vérifications, %d échec(s) ===" % [_nb_tests, _nb_echecs])
	quit(1 if _nb_echecs > 0 else 0)


## Des places hors des zones sûres et loin du lac, d'où un chemin y mène.
func _departs() -> Array[Vector3]:
	var hasard := RandomNumberGenerator.new()
	hasard.seed = 4
	var departs: Array[Vector3] = []
	for essai in 3000:
		if departs.size() == DEPARTS:
			break
		var p: Vector3 = _attaques._sol(Vector3(hasard.randf_range(-150, 150), 14.0,
				hasard.randf_range(-150, 150)))
		if p.y < -0.5 or p.y > 12.0 or _attaques.en_zone_sure(p) or _attaques.arrive(p):
			continue
		var chemin: PackedVector3Array = _navigation.chemin(p, _attaques.but_du_mur(p))
		if chemin.is_empty() or chemin[0].distance_to(p) > 1.5 or not _attaques.arrive(chemin[-1]):
			continue
		departs.append(p)
	return departs


## Le joueur court vers le lac dès la première annonce et s'arrête à "arret_a".
func _course(depart: Vector3, vitesse: float, arret_a: float) -> Dictionary:
	_attaques.annuler()
	# Les flammes d'un piqué aussi : elles brûlent 8 s, et le coureur d'après y tomberait.
	for arc in _attaques.arcs + _attaques.flaques:
		arc.retirer()
	_attaques.phase = 0
	_attaques.attente = 0.0       # le cycle démarre : piqué, puis mur
	_attaques._suivante = "pique"
	_attaques.suspendu = false
	_attaques.etape = 0
	_noter_le_cycle()
	while _joueur.get_node("RetourAuSpawn").en_cours():
		await physics_frame
	_stats.soigner(100000)
	_joueur.global_position = depart
	_attaques._ancienne_position = depart
	_attaques._mort = false
	_attaques._a_degager = false
	await physics_frame
	var temps := 0.0
	_temps_course = 0.0
	var route := PackedVector3Array()
	var suivant := 0
	var refaire := 0.0
	_impacts.clear()
	_annonces.clear()
	_sur_a = -100.0
	var ici := depart
	var suivis := {}
	var phase := 0
	while temps < 120.0:
		if temps < arret_a:
			# Le chemin est gardé une seconde : redemandé à chaque pas, un coin de la
			# carte de navigation fait osciller le coureur sur place.
			if temps >= refaire or suivant >= route.size():
				route = _navigation.chemin(ici, _attaques.but_du_mur(ici))
				suivant = 1 if route.size() > 1 else 0
				refaire = temps + 1.0
			var reste := vitesse * PAS
			while reste > 0.0 and suivant < route.size():
				var p: Vector3 = route[suivant]
				var d := Vector2(p.x - ici.x, p.z - ici.z).length()
				if d <= reste:
					ici.x = p.x
					ici.z = p.z
					reste -= d
					suivant += 1
				else:
					ici.x += (p.x - ici.x) / d * reste
					ici.z += (p.z - ici.z) / d * reste
					reste = 0.0
			ici.y = _attaques._sol(Vector3(ici.x, ici.y + 2.0, ici.z)).y
		_joueur.global_position = ici
		if _attaques.en_zone_sure(ici):
			_sur_a = temps
		_attaques._physics_process(PAS)
		temps += PAS
		_temps_course = temps
		_observer(suivis)
		if _attaques.phase != phase:
			phase = _attaques.phase
			if phase == 3:           # au sol : un piqué vient de toucher
				_impacts.append(temps)
		if _stats.pv_courants <= 0:
			return {"vivant": false, "arrive": false, "arret": temps - arret_a, "temps": temps, "ou": ici}
		if _attaques.etape != 0:  # arrivé : l'étape suivante commence
			return {"vivant": true, "arrive": true, "arret": 0.0}
	return {"vivant": true, "arrive": false, "arret": 0.0, "ou": ici}


# Un piqué toutes les 10 s ; entre deux murs, 3,9 ou 6,1 s (3,5 puis 6 au départ).
func _noter_le_cycle() -> void:
	var dernier := {}
	for note in _annonces:
		var genre: String = note[0]
		if dernier.has(genre) and note[2] < dernier[genre] - 1.5:
			var ecart: float = note[1] - dernier[genre]
			var attendus: Array = [10.0] if genre == "pique" else [3.5, 3.9, 6.0, 6.1]
			_cycles += 1
			if attendus.all(func(a: float) -> bool: return absf(ecart - a) > 2.5 * PAS):
				_cycle_faux += 1
				if _cycle_faux <= 8:
					print("   cycle : %s après %.1f s" % [genre, ecart])
		dernier[genre] = note[1]


func _observer(suivis: Dictionary) -> void:
	_max_allumes = maxi(_max_allumes, _attaques.murs_allumes())
	var h: float = _attaques._horloge
	for arc in _attaques.arcs:
		var id: int = arc.get_instance_id()
		if not arc.libre() and arc.fin < arc.AUCUNE_FIN and not suivis.has([id, arc.fin]):
			# Le plus ancien arc entier après lui.
			var suivant := INF
			for autre in _attaques.arcs:
				if not autre.libre() and autre.entier > arc.entier and autre.entier <= h:
					suivant = minf(suivant, autre.entier)
			if suivant < INF:
				suivis[[id, arc.fin]] = true
				_ecarts_extinction.append(arc.fin - suivant)


func _verifier(condition: bool, nom: String) -> void:
	_nb_tests += 1
	if condition:
		print("OK    ", nom)
	else:
		_nb_echecs += 1
		print("ECHEC ", nom)
