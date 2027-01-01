extends SceneTree
## Le mur en U de la chasse : on ne le traverse pas, il enferme, il mène au lac.
##   godot --headless --path . -s res://scripts/test_mur_en_u.gd

const PAS := 0.1
const ESSAIS := 200

var _echecs := 0
var _nb := 0
var _a: Node
var _dragon: Path3D
var _joueur: CharacterBody3D
var _navigation: Node
var _heures := {}
var _boss: Array[Node] = []


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	var monde: Node3D = load("res://scenes/essai.tscn").instantiate()
	root.add_child(monde)
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)  # la carte reste : on la regarde après la mort
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)
	for i in 5:
		await physics_frame
	_dragon = monde.find_child("DragonVolant", true, false)
	_a = _dragon.get_node("Attaques")
	_joueur = monde.find_child("Player", true, false)
	_navigation = load("res://scripts/navigation_ennemis.gd").pour(_a)
	var limite := Time.get_ticks_msec() + 180000
	while not _navigation.est_prete() and Time.get_ticks_msec() < limite:
		await physics_frame
	_verifier(_navigation.est_prete(), "carte de navigation prête")
	# Hors évènement la carte d'essai le met de côté, barrières comprises.
	_dragon.process_mode = Node.PROCESS_MODE_INHERIT
	_dragon.remove_from_group("en_coulisses")  # entré en scène : on peut le toucher
	_a.set_physics_process(false)
	_a.en_evenement = true
	_dragon.set_process(false)
	_joueur.set_physics_process(false)
	_boss = get_nodes_in_group("boss")
	for boss in _boss:
		boss.remove_from_group("boss")
		boss.get_parent().process_mode = Node.PROCESS_MODE_DISABLED
	_a.attaque_annoncee.connect(func(g: String) -> void:
		if not _heures.has(g):
			_heures[g] = _a._horloge)

	await _premier_mur()
	await _traversees()
	await _au_hasard()
	await _departs()
	await _marcheurs()
	await _contre_le_boss()
	await _pose_au_sol()
	await _flaque()
	print("=== %d vérifications, %d échec(s) ===" % [_nb, _echecs])
	quit(1 if _echecs > 0 else 0)


func _invulnerable(oui: bool) -> void:
	root.get_node("Joueur").personnage.invulnerable = oui


func _sol(x: float, z: float) -> Vector3:
	return _a._sol(Vector3(x, 14.0, z))


func _repartir(point: Vector3) -> void:
	while _joueur.get_node("RetourAuSpawn").en_cours():
		await physics_frame
	_a.suspendre()
	for k in 40:
		_a._physics_process(PAS)
	for arc in _a.arcs:
		arc.retirer()
	_joueur.get_node("StatsVitales").soigner(100000)
	_joueur.global_position = point
	_a._ancienne_position = point
	_a._mort = false
	_a._a_degager = false
	_a.etape = 0
	_heures = {}
	await physics_frame


func _pas(duree: float) -> void:
	for k in int(round(duree / PAS)):
		_a._physics_process(PAS)
		_dragon._process(PAS)
		# Les feux qui durent se comptent à l'heure du combat à deux : sans elle, un second
		# passage dans les flammes, des secondes plus tard, passerait pour le même.
		if _a.duel != null:
			_a.duel.coups._heure += PAS


func _premier_mur() -> void:
	await _repartir(_sol(10.0, -60.0))
	_invulnerable(true)
	_invulnerable(true)
	for k in 300:
		_dragon._process(PAS)
	_a.reprendre()
	var depart: float = _a._horloge
	var vitesse := 0.0
	var avant: Vector3 = _dragon.corps().global_position
	for k in 500:
		_a._physics_process(PAS)
		_dragon._process(PAS)
		var ici: Vector3 = _dragon.corps().global_position
		if ici.distance_to(avant) / PAS > 90.0:
			print("   saut : à %.1f s, phase %d, %.0f m (%s -> %s)" % [_a._horloge - depart, _a.phase,
					ici.distance_to(avant), avant, ici])
		vitesse = maxf(vitesse, ici.distance_to(avant) / PAS)
		avant = ici
	_invulnerable(false)
	var mur: float = _heures.get("mur", INF) - depart
	var allume: float = mur + float(_a.reglages["mur_chasse"]["annonce_s"])
	_verifier(mur < 3.2 and allume < 5.7,
			"de la reprise à la première annonce %.1f s, premier mur allumé à %.1f s" % [mur, allume])
	_verifier(vitesse < 90.0, "dragon : au plus %.0f m/s (piqué compris)" % vitesse)


## Joueur immobile au milieu : poussé dans tous les sens, il ne sort que par
## l'ouverture.
func _traversees() -> void:
	var hasard := RandomNumberGenerator.new()
	hasard.seed = 7
	await _repartir(_sol(10.0, -60.0))
	var centre := _joueur.global_position
	_a.lancer_mur()
	_invulnerable(true)
	_a.attente = 100000.0
	_pas(4.2)
	var arc: Node
	for a in _a.arcs:
		if not a.libre():
			arc = a
	var rayon: float = _a.reglages["mur_chasse"]["rayons_m"][0]
	var vers: Vector3 = _a._vol.get("sortie", Vector3.ZERO)
	if vers == Vector3.ZERO:
		var milieu := Vector3.ZERO
		for p: Vector3 in arc.points:
			milieu += p - centre
		vers = -_a._a_plat(milieu).normalized()
	var demi_ouverture: float = (360.0 - float(_a.reglages["mur_chasse"]["arc_deg"])) / 2.0
	await physics_frame
	await physics_frame
	var passees := 0
	var fermes := 0
	for k in ESSAIS:
		var angle := hasard.randf_range(-PI, PI)
		# Seulement le côté fermé ; 8° de jeu aux bouts.
		if absf(rad_to_deg(angle)) < demi_ouverture + 8.0:
			angle = signf(angle + 0.001) * deg_to_rad(demi_ouverture + 8.0 + absf(rad_to_deg(angle)))
		var sens: Vector3 = vers.rotated(Vector3.UP, angle)
		_joueur.global_position = centre + Vector3.UP * 0.3
		fermes += 1
		# En courant (10 m/s), en sautant, au dash (60 m/s).
		var pas: float = [10.0, 10.0, 60.0][k % 3] / 60.0
		for i in int(30.0 / pas):
			var haut: float = 0.0 if k % 3 != 1 else 2.0 * absf(sin(i * 0.1))
			_joueur.velocity = sens * pas * 60.0 + Vector3.UP * (haut - (_joueur.global_position.y - centre.y)) * 5.0
			_joueur.move_and_slide()
			if _a._a_plat(_joueur.global_position - centre).length() > rayon + 4.0:
				var parti: float = absf(rad_to_deg(vers.signed_angle_to(
						_a._a_plat(_joueur.global_position - centre), Vector3.UP)))
				if parti > demi_ouverture + 5.0:
					passees += 1
				break
	_invulnerable(false)
	_verifier(passees == 0, "%d traversées réussies en %d essais (course, saut, dash)" % [passees, fermes])


## Joueur qui court dans tous les sens : la part des murs qui l'enferment.
func _au_hasard() -> void:
	var hasard := RandomNumberGenerator.new()
	hasard.seed = 11
	_invulnerable(true)
	var murs := 0
	var enfermes := 0
	for essai in 60:
		await _repartir(_sol(hasard.randf_range(-60, 20), hasard.randf_range(-90, 90)))
		if _a.en_zone_sure(_joueur.global_position) or not _a.lancer_mur():
			continue
		_a.attente = 100000.0
		var sens := Vector3.FORWARD.rotated(Vector3.UP, hasard.randf() * TAU)
		var arc: Node
		for a in _a.arcs:
			if not a.libre():
				arc = a
		for k in 26:
			if k % 10 == 9:
				sens = Vector3.FORWARD.rotated(Vector3.UP, hasard.randf() * TAU)
			var p: Vector3 = _joueur.global_position + sens * 10.0 * PAS
			_joueur.global_position = _sol(p.x, p.z)
			_a._physics_process(PAS)
		if arc.points.is_empty():
			continue
		murs += 1
		# Enfermé : il est dans le cercle du mur, qui est donc autour de lui.
		var rayon: float = _a._vol["rayon"]
		var ecart: float = _a._a_plat(_joueur.global_position - _a._vol["centre"]).length()
		if ecart < rayon - float(_a.reglages["mur_chasse"]["largeur_m"]) / 2.0:
			enfermes += 1
		else:
			print("   ouvert : joueur à %.1f m du centre d'un mur de %.0f m, %d points, en %s" % [
					ecart, rayon, arc.points.size(), _joueur.global_position])
	_invulnerable(false)
	_verifier(murs > 0 and enfermes * 100 >= murs * 95, "%d murs sur %d enferment le joueur qui court au hasard"
			% [enfermes, murs])


## Quatre départs dont le village et la cour : on suit l'ouverture jusqu'au lac.
func _departs() -> void:
	for d in [["village", Vector3(1.8, 1.0, -5.0)], ["cour du château", Vector3(90, 1.0, 0)],
			["ouest", Vector3(-100, 1.0, 40)], ["sud", Vector3(40, 1.0, 100)]]:
		for vitesse: float in [5.0, 10.0]:
			await _repartir(_sol(d[1].x, d[1].z))
			_a.reprendre()
			var ici := _joueur.global_position
			var route := PackedVector3Array()
			var suivant := 0
			var temps := 0.0
			var bloque := 0.0
			var pire := 0.0
			var repere := ici
			while temps < 120.0 and _a.etape == 0 and _joueur.get_node("StatsVitales").pv_courants > 0:
				if fmod(temps, 1.0) < PAS or suivant >= route.size():
					route = _navigation.chemin(ici, _a.but_du_mur(ici))
					suivant = 1 if route.size() > 1 else 0
				var reste := vitesse * PAS
				while reste > 0.0 and suivant < route.size():
					var p: Vector3 = route[suivant]
					var e := Vector2(p.x - ici.x, p.z - ici.z).length()
					var pas := minf(e, reste)
					if e > 0.001:
						ici.x += (p.x - ici.x) / e * pas
						ici.z += (p.z - ici.z) / e * pas
					reste -= pas
					if e <= pas + 0.001:
						suivant += 1
				ici.y = _a._sol(Vector3(ici.x, ici.y + 2.0, ici.z)).y
				_joueur.global_position = ici
				_pas(PAS)
				temps += PAS
				if _joueur.get_node("StatsVitales").pv_courants <= 0:
					var feu := 0
					for arc in _a.arcs:
						if arc.menace(ici, _a._horloge, 0.5):
							feu += 1
					print("   mort en %s : phase %d, à %.1f m du dernier piqué, %d arc(s) dessus, zone lac %s"
							% [ici, _a.phase, ici.distance_to(_a.zone_centre), feu, _a.arrive(ici)])
				if ici.distance_to(repere) > 3.0:
					repere = ici
					bloque = 0.0
				else:
					bloque += PAS
				pire = maxf(pire, bloque)
			_verifier(_a.etape != 0 and _joueur.get_node("StatsVitales").pv_courants > 0 and pire < 10.0,
					"%s à %d m/s : au lac en %.0f s, arrêt le plus long %.1f s (%.0f, %.0f)"
					% [d[0], vitesse, temps, pire, ici.x, ici.z])


## Sans savoir où aller : une direction au hasard, changée à chaque obstacle ou
## toutes les 2 s. Murs et décor l'arrêtent.
func _marcheurs() -> void:
	var hasard := RandomNumberGenerator.new()
	hasard.seed = 23
	_invulnerable(true)
	var temps_mis: Array[float] = []
	for essai in 8:
		await _repartir(_sol(-20.0 + essai * 4.0, -40.0 + essai * 9.0))
		_a.reprendre()
		var sens := Vector3.FORWARD.rotated(Vector3.UP, hasard.randf() * TAU)
		var temps := 0.0
		while _a.etape == 0 and temps < 300.0:
			var avant := _joueur.global_position
			for i in 6:
				_joueur.velocity = sens * 10.0 + Vector3.DOWN * 8.0
				_joueur.move_and_slide()
				await physics_frame
			_pas(PAS)
			temps += PAS
			if _a._a_plat(_joueur.global_position - avant).length() < 0.5 or hasard.randf() < 0.05:
				sens = Vector3.FORWARD.rotated(Vector3.UP, hasard.randf() * TAU)
		if _a.etape != 0:
			temps_mis.append(temps)
	_invulnerable(false)
	temps_mis.sort()
	print("INFO  marcheurs au hasard : %d/8 au lac en 300 s, temps %s" % [temps_mis.size(), temps_mis])


## Boss présent : un mur toutes les 5 s en moyenne, et à chaque annonce une
## direction où courir 2,5 s (25 m) sans toucher aucun feu.
func _contre_le_boss() -> void:
	for boss in _boss:
		boss.add_to_group("boss")
	var etape: int = _a.reglages["mur"]["buts"].find("boss")
	var vus := [0, 0]   # annonces, annonces sans issue
	var noter := func(g: String) -> void:
		if g != "mur":
			return
		vus[0] += 1
		if not _issue(_joueur.global_position):
			vus[1] += 1
			print("   sans issue en %s" % _joueur.global_position)
	_a.attaque_annoncee.connect(noter)
	_invulnerable(true)
	var murs := 0
	for d: Vector2 in [Vector2(55, -105), Vector2(60, -80), Vector2(40, -120), Vector2(100, -60),
			Vector2(20, -90), Vector2(70, -140)]:
		await _repartir(_sol(d.x, d.y))
		_a.etape = etape
		_a.reprendre()
		var avant: int = vus[0]
		_pas(60.0)
		murs += vus[0] - avant
	_invulnerable(false)
	_a.attaque_annoncee.disconnect(noter)
	_verifier(murs >= 6 * 9 and vus[1] == 0, "boss : %d murs en 6 x 60 s, %d sans issue" % [murs, vus[1]])
	_verifier(is_equal_approx(_a._fiche_mur()["annonce_s"], 2.5), "boss : annonce de 2,5 s")


## Posé après son piqué, on peut le frapper pendant toute la pause.
func _pose_au_sol() -> void:
	await _repartir(_sol(10.0, -60.0))
	var combat: Node = get_first_node_in_group("dragon_combat")
	_invulnerable(true)
	_a.suspendu = false
	_a.attente = 100000.0
	_a._prevus.clear()
	_a._rejoint = {}
	_a.lancer_pique()
	var au_sol := 0.0
	var touchable := 0.0
	for k in 100:
		_pas(PAS)
		combat._physics_process(PAS)
		if _a.phase == 3:
			au_sol += PAS
			if combat.cible.touchable:
				touchable += PAS
	_invulnerable(false)
	_verifier(au_sol > 2.35 and touchable >= au_sol - 0.01,
			"posé %.1f s après le piqué, touchable %.1f s" % [au_sol, touchable])


## Les flammes du piqué : allumées au décollage, elles brûlent 1 s après, 8 s. Sur la carte
## d'essai elles prennent une part de la vie (coups_plafonnes), ailleurs toute.
func _flaque() -> void:
	for cas in ["sort", "reste"]:
		await _repartir(_sol(10.0, -60.0))
		_a.suspendu = false
		_a.attente = 100000.0
		_a._prevus.clear()
		_a._rejoint = {}
		_a.lancer_pique()
		_invulnerable(true)
		while _a.phase != 3:
			_pas(PAS)
		_invulnerable(false)
		var centre: Vector3 = _a.zone_centre
		var ici: Vector3 = _sol(centre.x + 2.0, centre.z)
		_joueur.global_position = ici
		_a._ancienne_position = ici
		var brule_au_sol := false
		while _a.phase == 3:     # il frappe, posé
			brule_au_sol = brule_au_sol or _a.flaques.any(func(f): return not f.libre())
			_pas(PAS)
		var depuis := 0.0
		var avant := _pv()
		while depuis < 3.0 and _pv() >= avant:
			if cas == "sort" and depuis >= 0.2:
				ici = _sol(ici.x + 10.0 * PAS, ici.z) if ici.x - centre.x < 9.0 else ici
				_joueur.global_position = ici
			_pas(PAS)
			depuis += PAS
		if cas == "sort":
			_verifier(not brule_au_sol and _pv() >= avant, "il frappe jusqu'au décollage puis sort : il survit")
		else:
			_verifier(_pv() < avant and depuis > 0.8 and depuis < 1.6, "resté dedans : brûlé %.1f s après le décollage" % depuis)
	# Durée et portée, et le coût d'une image avec deux murs et une flaque.
	await _repartir(_sol(10.0, -60.0))
	_invulnerable(true)
	_a.suspendu = false
	_a.attente = 100000.0
	_a.zone_centre = _sol(10.0, -60.0)
	_a._allumer_la_flaque()
	var flaque: Node = _a.flaques.filter(func(f): return not f.libre())[0]
	var loin := 0.0
	for p: Vector3 in flaque._bords:
		loin = maxf(loin, _a._a_plat(p - _a.zone_centre).length())
	_a.lancer_mur()
	_pas(1.0)
	_a.lancer_mur()
	var flammes := 0
	var pire := 0
	var vie := 1.0
	while not flaque.libre() and vie < 12.0:
		var avant := Time.get_ticks_usec()
		_a._physics_process(PAS)
		pire = maxi(pire, Time.get_ticks_usec() - avant)
		var n := 0
		for arc in _a.arcs + _a.flaques:
			n += arc.points.size() * 2
		flammes = maxi(flammes, n)
		vie += PAS
	_invulnerable(false)
	_verifier(loin <= 6.01 and loin > 5.4 and vie > 7.9 and vie < 9.0, "flaque de %.1f m, éteinte après %.1f s" % [loin, vie])
	print("INFO  au plus %d flammes à la fois, image la plus lente %.1f ms" % [flammes, pire / 1000.0])


func _pv() -> int:
	return _joueur.get_node("StatsVitales").pv_courants


func _issue(depuis: Vector3) -> bool:
	# Debout dans une flaque, il serait déjà brûlé : elle ne compte pas ici.
	var feux: Array = _a.arcs + _a.flaques.filter(func(f): return f.libre() \
			or f.points.size() > 0 and _a._a_plat(f._bords[0] - depuis).length() > 6.5)
	for k in 72:
		var sens := Vector3.FORWARD.rotated(Vector3.UP, k * TAU / 72.0)
		var avant := depuis
		var libre := true
		for i in range(1, 26):
			var ici := depuis + sens * float(i)
			for arc in feux:
				if arc.touche(avant, ici, _a._horloge + i * 0.1, 0.0, 0.0, 100.0):
					libre = false
			avant = ici
		if libre:
			return true
	return false


func _verifier(vrai: bool, quoi: String) -> void:
	_nb += 1
	if not vrai:
		_echecs += 1
	print(("OK    " if vrai else "ECHEC ") + quoi)
