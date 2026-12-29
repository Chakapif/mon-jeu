extends SceneTree
## =============================================================================
## test_chute_dragon.gd — Mort, le dragon volant s'écrase par terre
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_chute_dragon.gd
## Sur la carte d'essai, îles sorties : tué au-dessus d'une île, il finissait sur le
## toit d'une tour du dôme. On rejoue ce défaut sans le système « chute_au_sol »,
## puis on le tue un peu partout avec. Les autres cartes ne changent pas.

## Là où il est mort au-dessus d'une île, tout près de la tour du Nord.
const PRES_DE_LA_TOUR := Vector3(5.0, 58.0, -143.0)
const HERO := Vector3(14.0, 58.0, -152.0)

var _nb := 0
var _echecs := 0
var _scene: Node
var _dragon: Path3D
var _attaques: Node
var _combat: Node
var _iles: Node3D


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	_nb += 1
	print("[OK] " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _images(nombre: int) -> void:
	for i in nombre:
		await physics_frame


func _lancer() -> void:
	print("=== La chute du dragon volant ===")
	for couches: String in ["", "essai+jeanzantest", "essai"]:
		Catalogue.choisir_reglages(couches)
		_verifier(Catalogue.systeme_actif("chute_au_sol") == (couches == "essai"),
			"réglages « %s » : chute au sol %s" % [couches, "allumée" if couches == "essai" else "éteinte"])
	await _ouvrir()

	Catalogue.forcer_systeme("chute_au_sol", false)
	var avant := await _tuer(PRES_DE_LA_TOUR)
	_verifier(avant.y > 14.0, "sans le système, le défaut est là : il s'écrase à %.1f m de haut, en %v" % [avant.y, avant])
	Catalogue.forcer_systeme("chute_au_sol", true)

	var lieux := { "près de la tour du Nord": PRES_DE_LA_TOUR, "au milieu du lac": Vector3(100.0, 45.0, -105.0),
		"sur la plaine": Vector3(10.0, 40.0, -60.0) }
	var dome: Node = get_first_node_in_group("dome_magique")
	for nom: String in ["Nord", "Est", "Sud", "Ouest"]:
		var place: Vector2 = dome.place_de_la_tour(nom)
		lieux["au-dessus de la tour %s" % nom] = Vector3(place.x, 58.0, place.y)
	for i in _iles.positions.size():
		lieux["au-dessus de l'île %d" % (i + 1)] = _iles.centre(i) + Vector3.UP * 25.0
	for nom: String in lieux:
		var sol := await _tuer(lieux[nom])
		_controler(nom, lieux[nom], sol)
	print("=== %d vérifications, %d échec(s) ===" % [_nb, _echecs])
	quit(1 if _echecs > 0 else 0)


## La carte d'essai, îles sorties, le dragon volant en liberté.
func _ouvrir() -> void:
	_scene = load("res://scenes/essai.tscn").instantiate()
	root.add_child(_scene)
	current_scene = _scene
	for nom in ["Ennemis", "BulleEnnemis"]:
		_scene.get_node(nom).process_mode = Node.PROCESS_MODE_DISABLED
	await _images(30)
	var evenement := _scene.find_child("EvenementManche", true, false)
	_iles = get_first_node_in_group("iles_volantes")
	_iles.faire_surgir()
	while not _iles.presentes:
		await physics_frame
	evenement.set_process(false)
	evenement._presenter("iles", true)
	evenement._rendre("dragon_volant")
	await _images(5)
	_attaques = get_first_node_in_group("dragon_attaques")
	_combat = get_first_node_in_group("dragon_combat")
	_dragon = _attaques.get_parent()
	_attaques.set_physics_process(false)
	_combat.set_physics_process(false)
	_dragon.set_process(false)
	var navigation: Node = load("res://scripts/navigation_ennemis.gd").pour(_attaques)
	var limite := Time.get_ticks_msec() + 180000
	while not navigation.est_prete() and Time.get_ticks_msec() < limite:
		await physics_frame
	_verifier(navigation.est_prete(), "la carte des chemins est prête")
	var heros: CharacterBody3D = get_first_node_in_group("joueur")
	heros.set_physics_process(false)
	heros.global_position = HERO


## Il meurt en [param lieu] ; réponse : où est son corps.
func _tuer(lieu: Vector3) -> Vector3:
	if _combat.situation != _combat.Situation.VIVANT:  # tué juste avant : un dragon neuf
		_combat._revenir()
		_dragon.set_process(false)
	_dragon.imposer(Transform3D(Basis.IDENTITY, lieu), 1.0)
	_combat._suivre_le_corps()
	await _images(2)
	var debut := Time.get_ticks_usec()
	_combat._mourir()
	var calcul := (Time.get_ticks_usec() - debut) / 1000.0
	while _combat.situation == _combat.Situation.CHUTE:
		_combat._chuter(1.0 / 30.0)
	await _images(2)
	var sol: Vector3 = _combat.cible.global_position
	print("     mort en %v, corps en %v, calcul %.1f ms" % [lieu, sol, calcul])
	_verifier(calcul < 100.0, "le calcul de la place ne se sent pas (%.1f ms)" % calcul)
	return sol


func _controler(nom: String, lieu: Vector3, sol: Vector3) -> void:
	var loin := Vector2(sol.x - lieu.x, sol.z - lieu.z).length()
	_verifier(sol.y < 14.0 and _attaques._iles_sous(sol) == null and not _attaques._passe_par_le_lac(sol, sol),
		"%s : il s'écrase par terre, à %.1f m de haut, %.0f m plus loin" % [nom, sol.y, loin])
	var espace := _dragon.get_world_3d().direct_space_state
	var rayon := PhysicsRayQueryParameters3D.create(sol + Vector3.UP * 70.0, sol + Vector3.UP * 0.5, 1)
	_verifier(espace.intersect_ray(rayon).is_empty(), "%s : rien au-dessus de son corps" % nom)
	var dome: Node = get_first_node_in_group("dome_magique")
	var tour := INF
	for cote: String in ["Nord", "Est", "Sud", "Ouest"]:
		tour = minf(tour, dome.place_de_la_tour(cote).distance_to(Vector2(sol.x, sol.z)))
	_verifier(tour > 12.0, "%s : à %.0f m de la tour la plus proche" % [nom, tour])
