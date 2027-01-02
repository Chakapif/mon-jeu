extends SceneTree
## =============================================================================
## test_navire_coque.gd — Le navire fantôme n'enferme pas le héros dans sa coque
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_navire_coque.gd
## Le héros est posé dans la coque, à six endroits, puis sur la route du navire, qui avance
## sur lui : chaque fois il ressort tout seul, côté côte, debout, et le journal le dit. Sur le
## pont, rien ne le déplace. Fabriqué : le navire appelé par l'horloge, le héros immortel.

const SortieDeCoque := preload("res://scripts/navire/sortie_de_coque.gd")
const Cartes := preload("res://scripts/cartes.gd")
const Horloge := preload("res://scripts/horloge_du_monde.gd")
const PONT := Vector3(-2.4, 3.1, 0.6)   # au milieu du navire, à côté de la chaloupe
const DEDANS := [Vector3(0.0, 1.2, 0.0), Vector3(1.5, 1.2, -8.0), Vector3(-1.5, 1.2, 8.0),
	# Entre les flancs, sans rien au-dessus : le long du flanc côté côte, à la poupe, à la proue.
	Vector3(3.9, 1.2, -5.0), Vector3(2.5, 1.2, -14.0), Vector3(0.0, 1.2, 14.0)]
const ENFERME_MAX := 30                  # images de suite : une demi-seconde

var _echecs := 0
var _heros: CharacterBody3D
var _navire: Node
var _horloge: Node
var _lignes: Array[String] = []


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _secondes(s: float) -> void:
	for i in ceili(s * 60.0):
		await physics_frame


func _placer(ou: Vector3) -> void:
	_heros.velocity = Vector3.ZERO
	_heros.global_position = ou
	_heros.reset_physics_interpolation()


func _ici() -> Vector3:
	return _navire.pont.to_local(_heros.global_position)


# Ce que le navire a autour de la poitrine du héros : au-dessus, côté côte, côté large.
func _autour() -> Array:
	var pont: CollisionObject3D = _navire.pont
	var de := _heros.global_position + Vector3.UP * 0.9
	var vu := []
	for vers: Vector3 in [Vector3.UP * 20.0, pont.global_basis.x * 14.0, -pont.global_basis.x * 14.0]:
		var rayon := PhysicsRayQueryParameters3D.create(de, de + vers, pont.collision_layer)
		var sauf: Array[RID] = [_heros.get_rid()]
		var touche := {}
		for essai in 6:  # ce qui n'est pas le navire ne compte pas
			rayon.exclude = sauf
			touche = _heros.get_world_3d().direct_space_state.intersect_ray(rayon)
			if touche.is_empty() or touche["collider"] == pont:
				break
			sauf.append(touche["rid"])
		vu.append(not touche.is_empty() and touche["collider"] == pont)
	return vu


# Dans la coque : entre ses deux flancs, le navire au-dessus ou non : il y a une bande, entre
# le bord du pont et le flanc, où rien ne le couvre. Debout contre le flanc, dehors, sous la rampe
# qui passe, il a aussi du navire des deux côtés : ce n'est pas la coque, il en sort à pied.
func _enferme() -> bool:
	return absf(_ici().x) <= float(_navire.reglages["navire"]["pont"]["demi_x"]) and _autour().slice(1) == [true, true]


func _lancer() -> void:
	print("=== Le navire et sa coque ===")
	root.get_node("Sauvegarde").actif = false
	root.get_node("Debug").ligne_notee.connect(func(ligne: String) -> void: _lignes.append(ligne))
	Catalogue.choisir_reglages(Cartes.CARTES["essai"]["reglages"])
	Catalogue.forcer_systeme("navire_fantome", true)
	var chemin: String = Cartes.CARTES["essai"]["scene"]
	change_scene_to_file(chemin)
	while current_scene == null or current_scene.scene_file_path != chemin or not current_scene.is_node_ready():
		await process_frame
	await _secondes(1.0)
	_heros = current_scene.get_node("Player")
	_navire = get_first_node_in_group("navire_fantome")
	_horloge = get_first_node_in_group("horloge_du_monde")
	root.get_node("Joueur").personnage.immortel = true
	for ennemi in get_nodes_in_group("ennemis"):
		ennemi.process_mode = Node.PROCESS_MODE_DISABLED
	Horloge.imposee = 1
	var refus: String = _horloge.appeler("navire")
	_verifier(refus == "", "le navire s'annonce « %s »" % refus)
	await _secondes(1.0)
	while _horloge.etat("navire") == Horloge.SIGNES:
		_horloge.avancer(0.5)
	await _secondes(0.5)
	_verifier(_navire.pont != null, "il est là")
	if _navire.pont == null:
		quit(1)
		return
	await _pose_dedans()
	await _sur_sa_route()
	await _sur_le_pont()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _sorti(depuis: int) -> bool:
	return _lignes.slice(depuis).any(func(ligne: String) -> bool: return ligne.begins_with("[navire] ") and "coque" in ligne)


func _pose_dedans() -> void:
	print("-- Posé dans la coque")
	for place: Vector3 in DEDANS:
		var depuis := _lignes.size()
		_placer(_navire.pont.to_global(place))
		await physics_frame
		# Une image après : la mesure de l'essai, sans attendre la réparation.
		var pris := _enferme()
		var autour := _autour()
		await _secondes(1.0)
		_verifier(pris or _sorti(depuis), "en %s du navire, il était bien dans la coque (au-dessus, côte, large : %s)" % [place, autour])
		_verifier(not _enferme(), "une seconde après, il n'y est plus (il est en %s du navire ; au-dessus, côte, large : %s)" % [_ici().snappedf(0.1), _autour()])
		_verifier(_ici().x > 0.0, "il est ressorti côté côte")
		_verifier(_heros.is_on_floor(), "il est debout sur le sol")
		_verifier(_sorti(depuis), "au journal : « [navire] … coque … »")


func _sur_sa_route() -> void:
	print("-- Sur la route du navire")
	var proue := float(_navire.reglages["navire"]["pont"]["a_z"])
	var devant: Vector3 = _navire.pont.to_global(Vector3(0.0, 0.0, proue + 3.0))
	var rayon := PhysicsRayQueryParameters3D.create(Vector3(devant.x, 60.0, devant.z), Vector3(devant.x, -30.0, devant.z), 1,
		[_heros.get_rid(), _navire.pont.get_rid()])  # le sol, sans le navire qui passe au-dessus
	var sol := _heros.get_world_3d().direct_space_state.intersect_ray(rayon)
	_verifier(not sol.is_empty(), "il y a un sol devant la proue")
	# La proue dépasse le pont de 4 m : il peut en être sorti dès la première image.
	var depuis := _lignes.size()
	_placer(Vector3(devant.x, (sol["position"].y if not sol.is_empty() else devant.y) + 0.1, devant.z))
	await _secondes(0.5)
	var de_suite := 0
	var pire := 0
	var dedans := 0
	for i in 40 * 60:  # quarante secondes : toute la coque lui passe dessus
		await physics_frame
		if _enferme():
			de_suite += 1
			dedans += 1
			pire = maxi(pire, de_suite)
			if de_suite == 1 or de_suite == ENFERME_MAX + 1:  # où, et ce qu'en dit le navire
				print("    image %d, %d de suite dans la coque, en %s du navire ; pour le navire : %s" % [i, de_suite, _ici().snappedf(0.01),
					SortieDeCoque.enferme(_navire.pont, _heros, _navire.reglages["navire"]["pont"])])
		else:
			de_suite = 0
	for ligne: String in _lignes.slice(depuis):
		if ligne.contains("coque"):
			print("    au journal : ", ligne)
	_verifier(dedans > 0 or _sorti(depuis), "le navire est bien passé sur lui (%d image(s) dans la coque)" % dedans)
	_verifier(pire <= ENFERME_MAX, "il n'est jamais resté dans la coque plus d'une demi-seconde (au pire %d images de suite, %d en tout)" % [pire, dedans])
	_verifier(not _enferme() and _heros.is_on_floor(), "à la fin il est dehors, debout (en %s du navire)" % _ici().snappedf(0.1))


func _sur_le_pont() -> void:
	print("-- Sur le pont")
	var depuis := _lignes.size()
	_placer(_navire.pont.to_global(PONT))
	await _secondes(2.0)
	_verifier(_navire.pont.porte(_heros), "à bord, il reste à bord (en %s du navire)" % _ici().snappedf(0.1))
	_verifier(not _sorti(depuis), "et rien ne l'en a sorti")
