extends SceneTree
## =============================================================================
## test_dragon_attaques.gd — Piqué et interruptions des attaques du dragon volant
## Les arcs de feu ont leur propre test : test_arcs_de_feu.gd.
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_dragon_attaques.gd
##
## Les attaques sont avancées à la main, à pas fixe.

const PAS := 1.0 / 30.0

var _nb_tests := 0
var _nb_echecs := 0
var _monde: Node3D
var _dragon: Path3D
var _attaques: Node
var _boss: Node3D
var _joueur: CharacterBody3D
var _stats: Node
var _morts := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Tests des attaques du dragon volant ===")
	await _ouvrir()
	_delai_de_depart()
	await _pique()
	await _interruptions()
	await _vraie_carte()
	print("=== %d vérifications, %d échec(s) ===" % [_nb_tests, _nb_echecs])
	quit(1 if _nb_echecs > 0 else 0)


func _ouvrir() -> void:
	_monde = load("res://scenes/main.tscn").instantiate()
	root.add_child(_monde)
	_monde.add_child(load("res://scenes/essais/boss_dragon.tscn").instantiate())
	_dragon = load("res://scenes/essais/dragon_volant.tscn").instantiate()
	_monde.add_child(_dragon)
	_joueur = _monde.get_node("Player")
	_stats = _joueur.get_node("StatsVitales")
	_stats.pv_change.connect(func(pv: int, _m: int) -> void:
		if pv <= 0:
			_morts += 1)
	for i in 3:
		await process_frame
	_attaques = _dragon.get_node("Attaques")
	_boss = get_first_node_in_group("boss")
	_attaques.set_physics_process(false)
	_dragon.set_process(false)
	_joueur.set_physics_process(false)
	_boss.set_physics_process(false)
	var navigation: Node = load("res://scripts/navigation_ennemis.gd").pour(_attaques)
	var limite := Time.get_ticks_msec() + 120000
	while not navigation.est_prete() and Time.get_ticks_msec() < limite:
		await physics_frame
	_verifier(navigation.est_prete(), "carte de navigation prête")
	_verifier(_boss != null, "boss dans la scène")


# La vraie carte d'essai, telle quelle : le dragon y est posé sous "Essais".
func _vraie_carte() -> void:
	Catalogue.choisir_reglages("essai")
	root.get_node("Joueur").relire_donnees()  # la carte ne le refera pas : ses réglages sont déjà là
	Catalogue.forcer_systeme("duel_dragons", false)  # la mécanique d'origine ; à deux : test_duel_dragons.gd
	var monde: Node3D = load("res://scenes/essai.tscn").instantiate()
	root.add_child(monde)
	for i in 30:
		await physics_frame
	var attaques: Node = monde.find_child("DragonVolant", true, false).get_node("Attaques")
	_verifier(attaques.is_physics_processing(), "carte d'essai : les attaques tournent")
	_verifier(attaques.en_zone_sure(Vector3(90.0, 1.0, 0.0)) and not attaques.en_zone_sure(monde.get_node("Pnjs/Maelle").global_position + Vector3.UP),
		"carte d'essai : la cour du château est son seul refuge")
	monde.queue_free()
	for i in 3:
		await physics_frame


func _pas(duree: float) -> void:
	for i in int(round(duree / PAS)):
		_dragon._process(PAS)
		_attaques._physics_process(PAS)


func _poser_joueur(point: Vector3) -> void:
	_joueur.global_position = point
	_attaques._ancienne_position = point


## Remet tout à zéro, joueur vivant au point donné.
func _repartir(point: Vector3) -> void:
	_attaques.attente = 1000.0
	_attaques.annuler()
	_pas(3.0)
	await process_frame
	_poser_joueur(point)
	_attaques._mort = false
	_morts = 0
	await physics_frame


func _sol(x: float, z: float) -> Vector3:
	return _attaques._sol(Vector3(x, 30.0, z))


func _delai_de_depart() -> void:
	_poser_joueur(_sol(10.0, -60.0))
	var annonces := []
	_attaques.attaque_annoncee.connect(func(g: String) -> void: annonces.append(g))
	_pas(19.5)
	_verifier(annonces.is_empty(), "aucune attaque pendant les 20 premières secondes")
	_pas(2.0)
	_verifier(annonces == ["pique"], "première attaque après le délai : %s" % [annonces])
	_attaques.annuler()


## Lance un piqué sur le joueur, le déplace de "ecart" puis attend l'impact.
func _essai_pique(ecart: Vector3) -> bool:
	var depart := _sol(10.0, -60.0)
	await _repartir(depart)
	_attaques.lancer_pique()
	_pas(2.0)
	_joueur.global_position = depart + ecart
	_pas(5.0)
	return _morts > 0


func _pique() -> void:
	var rayon: float = _attaques.reglages["pique"]["rayon_m"]
	await _repartir(_sol(10.0, -60.0))
	_attaques.lancer_pique()
	var centre: Vector3 = _attaques.zone_centre
	_poser_joueur(centre + Vector3(2, 0, 0))
	_pas(3.6)
	_verifier(_attaques.zone_centre == centre and _attaques._zones.size() == 2,
			"la zone reste où elle s'est posée")
	_verifier(_morts == 0 and not _attaques.est_au_sol(), "l'annonce est sans danger")
	_pas(0.7)
	_verifier(_morts == 0 and _attaques.est_au_sol() and _attaques._zones.size() == 2,
			"la zone reste visible pendant le plongeon")
	_pas(1.0)
	_verifier(_morts == 1, "dans la zone à l'impact : mort")
	_verifier(_monde.get_node("Player").global_position != Vector3.INF, "joueur toujours là")
	_verifier(not await _essai_pique(Vector3(12, 0, 0)), "sorti à temps : vivant")
	_verifier(await _essai_pique(Vector3(0, 0, 0)), "immobile : mort")
	_verifier(await _essai_pique(Vector3(rayon - 0.1, 0, 0)), "juste dedans : mort")
	_verifier(not await _essai_pique(Vector3(0, 0, rayon + 0.1)), "juste dehors : vivant")
	_verifier(not await _essai_pique(Vector3(0, 12.0, 0)), "en vol plané, 12 m au-dessus : vivant")

	await _repartir(_sol(10.0, -60.0))
	_attaques.lancer_pique()
	_pas(5.4)
	_verifier(_attaques.est_au_sol(), "posé au sol après l'impact")
	var corps: Vector3 = _dragon.corps().global_position
	var vise: Vector3 = _attaques.zone_centre + Vector3.UP * _dragon.hauteur_posee()
	_verifier(corps.distance_to(vise) < 0.1, "le corps est posé au centre de la zone")
	_pas(_attaques.reglages["pique"]["au_sol_s"])
	_verifier(not _attaques.est_au_sol(), "il redécolle après %.1f s au sol"
			% _attaques.reglages["pique"]["au_sol_s"])
	_pas(2.2)
	_verifier(_attaques.phase == _attaques.Phase.REPOS and _attaques._zones.is_empty()
			and absf(_dragon.corps().position.length()) < 0.01, "il a repris son cercle")


func _interruptions() -> void:
	var depart := _sol(10.0, -60.0)
	await _repartir(depart)
	_attaques.lancer_pique()
	_pas(3.0)
	_joueur.get_node("CombatJoueur").tuer()
	_verifier(_attaques._zones.is_empty() and _attaques.attente == 20.0,
			"mort pendant l'annonce : zone retirée, 20 s de répit")
	await process_frame
	_pas(3.0)
	_verifier(_attaques.phase == _attaques.Phase.REPOS and _morts == 1, "le dragon reprend son cercle")

	_boss.remove_from_group("boss")

	for point in [Vector3(90, 0, 0)]:  # la cour du château : son seul refuge
		await _repartir(_sol(point.x, point.z))
		_attaques.attente = 0.0
		_pas(3.0)
		_verifier(_attaques.phase == _attaques.Phase.REPOS, "rien en zone sûre %v" % point)

	await _repartir(depart)
	_attaques.reglages["actives"] = false
	_attaques.attente = 0.0
	_pas(3.0)
	_verifier(_attaques.phase == _attaques.Phase.REPOS, "réglage « actives » coupé : rien")
	_attaques.reglages["actives"] = true

	await _repartir(depart)
	_attaques.lancer_mur()
	_pas(6.0)
	_verifier(_attaques.murs_allumes() == 1, "un arc brûle")
	_attaques.suspendre()
	_pas(2.0)
	_verifier(_attaques.murs_allumes() == 0 and _attaques._zones.is_empty(),
			"suspendre() retire la zone et éteint le feu")
	_attaques.attente = 0.0
	_pas(3.0)
	_verifier(_attaques.phase == _attaques.Phase.REPOS, "suspendu : aucune attaque")
	_attaques.reprendre()
	_verifier(_attaques.attente == 20.0, "reprendre() : répit de 20 s puis attaques")
	var repere := Marker3D.new()
	repere.add_to_group("repere_essai")
	_monde.add_child(repere)
	repere.global_position = _sol(68.0, -105.0)
	_attaques.choisir_cible(&"repere_essai", 0.0)
	_attaques.etape = 1   # la cible choisie est celle de l'étape du boss
	_verifier(_attaques.but_du_mur(depart).distance_to(repere.global_position) < 0.1,
			"la cible change en cours de partie")
	_attaques.choisir_cible(&"boss")
	_attaques.etape = 0

	await _repartir(depart)
	_attaques.lancer_mur()
	_pas(7.0)
	_attaques.set_physics_process(true)
	_monde.queue_free()
	for i in 10:
		await physics_frame
	_verifier(not is_instance_valid(_attaques), "changement de carte pendant une attaque")


func _verifier(condition: bool, libelle: String) -> void:
	_nb_tests += 1
	if not condition:
		_nb_echecs += 1
	print("%s %s" % ["OK   " if condition else "ÉCHEC", libelle])
