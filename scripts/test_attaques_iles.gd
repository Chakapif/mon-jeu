extends SceneTree
## Attaques du dragon volant sur les îles (carte d'essai).
##   godot --headless --path . -s res://scripts/test_attaques_iles.gd

const PAS := 0.1
const ILES := [0, 3, 6]   # la première, une du milieu, celle du tremplin

var _echecs := 0
var _nb := 0
var _a: Node
var _joueur: CharacterBody3D
var _iles: Node3D
var _annonces := {}


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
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
	var dragon: Node = monde.find_child("DragonVolant", true, false)
	_a = dragon.get_node("Attaques")
	_joueur = monde.find_child("Player", true, false)
	_iles = monde.find_child("IlesVolantes", true, false)
	_iles.faire_surgir()
	var limite := Time.get_ticks_msec() + 180000
	var navigation: Node = load("res://scripts/navigation_ennemis.gd").pour(_a)
	while (not _iles.presentes or not navigation.est_prete()) and Time.get_ticks_msec() < limite:
		await physics_frame
	# Comme l'évènement : les îles sorties de terre, à leur place.
	var evenement: Node = monde.find_child("EvenementManche", true, false)
	if evenement == null:
		for n in monde.find_children("*", "Node3D", true, false):
			if n.has_method("est_la_manche"):
				evenement = n
	evenement.set_process(false)
	# Les morts provoquées ici ne doivent pas remettre la carte à neuf : les
	# îles seraient remplacées en pleine mesure (voir test_carte_vierge).
	evenement.reprise_imposee = true
	evenement._presenter("iles", true)
	for i in 10:
		await physics_frame
	_verifier(absf(_iles.global_position.y) < 0.1, "îles à leur hauteur (%.1f)" % _iles.global_position.y)
	_verifier(_iles.presentes and navigation.est_prete(), "îles et carte de navigation prêtes")
	# Hors évènement la carte d'essai le met de côté, barrières comprises.
	dragon.process_mode = Node.PROCESS_MODE_INHERIT
	_a.set_physics_process(false)
	dragon.set_process(false)
	_joueur.set_physics_process(false)
	# Le boss est mort.
	for boss in get_nodes_in_group("boss"):
		boss.remove_from_group("boss")
		boss.get_parent().process_mode = Node.PROCESS_MODE_DISABLED
	_a.attaque_annoncee.connect(func(g: String) -> void: _annonces[g] = _annonces.get(g, 0) + 1)

	for i: int in ILES:
		await _sur_l_ile(i)
	# Cas réel : tué dans l'escalier par un arc posé au sol.
	for vitesse: float in [5.0, 8.0, 10.0]:
		for graine in 5:
			await _monter(vitesse, graine)
	print("=== %d vérifications, %d échec(s) ===" % [_nb, _echecs])
	quit(1 if _echecs > 0 else 0)


func _pied(i: int) -> Vector3:
	return _iles.to_global(_iles.centre(i)) + Vector3(1.5, 0.05, 1.5)


func _pv() -> int:
	return _joueur.get_node("StatsVitales").pv_courants


func _repartir(point: Vector3) -> void:
	_a.suspendre()
	for k in 40:
		_a._physics_process(PAS)
	for arc in _a.arcs:
		arc.retirer()
	# Mort à la mesure d'avant : pendant la scène de la mort, rien ne le touche.
	var retour: Node = _joueur.get_node("RetourAuSpawn")
	if retour.en_cours():
		retour.terminer_maintenant()
	_joueur.get_node("StatsVitales").soigner(100000)
	_joueur.global_position = point
	_a._ancienne_position = point
	_a._mort = false
	_a._a_degager = false
	await physics_frame
	_a.choisir_cible(&"emplacement_tremplin", 0.0)
	_a.reprendre(0.5)
	_a._suivante = "pique"
	_annonces = {}


func _sur_l_ile(i: int) -> void:
	await _repartir(_pied(i))
	var sol: float = _iles.to_global(_iles.centre(i)).y
	var bas := INF
	var haut := -INF
	for k in 200:
		# Soigné à chaque pas : on compte les attaques, pas la survie.
		root.get_node("Joueur").personnage.invulnerable = true
		_a._physics_process(PAS)
		for arc in _a.arcs:
			for p: Vector3 in arc.points:
				bas = minf(bas, p.y - sol)
				haut = maxf(haut, p.y - sol)
	root.get_node("Joueur").personnage.invulnerable = false
	var murs: int = _annonces.get("mur", 0)
	_verifier(murs >= 2 and _annonces.get("pique", 0) >= 2, "île %d : en 20 s, %d piqué(s) et %d arc(s)"
			% [i, _annonces.get("pique", 0), murs])
	_verifier(murs > 0 and bas > -4.0 and haut < 1.5,
			"île %d : arcs à %.1f à %.1f m du dessus de l'île" % [i, bas, haut])

	# Dégâts : sans piqué, le joueur va dans le feu d'un arc allumé.
	await _repartir(_pied(i))
	_a.attente = 100000.0
	_a.lancer_mur()
	for k in 75:
		_a._physics_process(PAS)
	var dans := Vector3.INF   # au milieu d'un tronçon : les bouts ne brûlent pas
	for arc in _a.arcs:
		for k in range(1, arc.points.size()):
			var a: Vector3 = arc.points[k - 1]
			var b: Vector3 = arc.points[k]
			if a.distance_to(b) < 3.0 and absf(a.y - sol) < 2.0 and absf(b.y - sol) < 2.0:
				dans = a.lerp(b, 0.5)
	var avant := _pv()
	if dans.is_finite():
		_joueur.global_position = dans + Vector3.UP * 0.05
		_a._ancienne_position = _joueur.global_position
		_a._physics_process(PAS)
	_verifier(dans.is_finite() and avant > 0 and _pv() <= 0,
			"île %d : le feu blesse (%d → %d points de vie)" % [i, avant, _pv()])
	await process_frame


# Du pied des marches au tremplin, sous les attaques et un mur toutes les 3 s.
func _monter(vitesse: float, graine: int) -> void:
	var route := PackedVector3Array()
	for t in _iles.trajets.size():
		route.append(_iles.to_global(_iles.trajets[t][0]))
		route.append(_iles.to_global(_iles.trajets[t][3]))
	route.append(get_first_node_in_group("emplacement_tremplin").global_position)
	var depart: Vector3 = get_first_node_in_group("pied_escalier_iles").global_position
	depart += Vector3(-float(graine) * 3.0, 0.05, float(graine % 3 - 1) * 1.5)
	await _repartir(depart)
	_a.etape = _a.reglages["mur"]["buts"].find("tremplin")
	_a.rang = graine
	var ici := depart
	var suivant := 0
	var temps := 0.0
	var poses := 0
	var barres := 0
	var boule := SphereShape3D.new()
	boule.radius = 0.4
	var requete := PhysicsShapeQueryParameters3D.new()
	requete.shape = boule
	requete.collision_mask = load("res://scripts/calques.gd").FEU
	while suivant < route.size() and temps < 90.0:
		if fmod(temps, 3.0) < PAS * 0.5 and _a.lancer_mur():
			poses += 1
		var reste := vitesse * PAS
		while reste > 0.0 and suivant < route.size():
			var d := ici.distance_to(route[suivant])
			if d <= reste:
				ici = route[suivant]
				reste -= d
				suivant += 1
			else:
				ici = ici.move_toward(route[suivant], reste)
				reste = 0.0
		var reel := Vector3(ici.x, maxf(ici.y, 0.0), ici.z)
		_joueur.global_position = reel + Vector3.UP * 0.05
		_a._physics_process(PAS)
		temps += PAS
		requete.transform = Transform3D(Basis(), reel + Vector3.UP * 0.9)
		if not _joueur.get_world_3d().direct_space_state.intersect_shape(requete, 1).is_empty():
			barres += 1
		if _pv() <= 0:
			break
	_verifier(suivant == route.size() and _pv() > 0 and barres == 0,
			"à %d m/s, graine %d : au tremplin vivant en %.1f s (%d arc(s), %d pas barré(s)), en %s"
			% [vitesse, graine, temps, poses, barres, ici])


func _verifier(vrai: bool, quoi: String) -> void:
	_nb += 1
	if not vrai:
		_echecs += 1
	print(("OK    " if vrai else "ECHEC ") + quoi)
