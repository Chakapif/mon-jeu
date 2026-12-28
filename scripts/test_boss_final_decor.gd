extends SceneTree
## =============================================================================
## test_boss_final_decor.gd — Le décor du Néant : son ciel
## =============================================================================
##   godot --headless --path . -s res://scripts/test_boss_final_decor.gd
## Sans carte ni combat : la dalle, son ciel et une caméra. Sans écran, on ne juge pas
## l'image, seulement ce qui est réglé et ce qui revient comme avant.

const DalleNeant := preload("res://scripts/boss_final/ossature/dalle_neant.gd")
const Ambiance := preload("res://scripts/ambiance.gd")
const HAUTEUR_DU_NEANT := 900.0
# Les dalles qui se retournent. Sans elles, c'est tout le Néant qu'on retourne.
const TERRAIN := "res://scripts/boss_final/sorcier/terrain.gd"

var _echecs := 0
var _neant: Node3D
var _terrain: Node3D = null
var _camera: Camera3D


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _lancer() -> void:
	_preparer()
	await _tester_le_ciel()
	await _tester_le_demi_tour()
	print("\n%s" % ("TOUT EST OK" if _echecs == 0 else "%d ECHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _preparer() -> void:
	_neant = DalleNeant.new()
	root.add_child(_neant)
	_neant.position.y = HAUTEUR_DU_NEANT
	if ResourceLoader.exists(TERRAIN):
		var reglages: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://scripts/bdd/data/gestes/bascule.json"))
		reglages.merge(ReglagesBossFinal.lire("sorcier")["terrain"], true)
		_terrain = load(TERRAIN).new(reglages)
		_neant.add_child(_terrain)
		_terrain.installer(_neant)
	_camera = Camera3D.new()
	root.add_child(_camera)


func _tester_le_ciel() -> void:
	print("\n=== Le ciel de la carte, tout autour ===")
	_camera.far = 4321.0
	_neant.ciel.montrer(_camera)
	_neant.ciel.montrer(_camera)  # deux fois de suite : à chaque retour d'une plateforme
	var vu := _camera.environment
	_verifier(vu.background_mode == Environment.BG_SKY and vu.sky.sky_material.shader == Ambiance.CIEL,
		"le ciel du Néant est le ciel spatial de la carte d'essai")
	_verifier(vu.sky.sky_material.get_shader_parameter("etoiles") != null, "il a ses étoiles")
	_verifier(not vu.fog_enabled, "sans brume")
	_verifier(_camera.far < HAUTEUR_DU_NEANT - 100.0, "la carte est plus loin que ce que la caméra affiche (%d m)" % _camera.far)
	_verifier(_camera.far > 200.0, "mais tout le Néant se voit")
	var boules := _neant.find_children("*", "MeshInstance3D", true, false).filter(func(m: MeshInstance3D) -> bool:
		return m.mesh is SphereMesh and m.mesh.radius > 50.0)
	_verifier(boules.is_empty(), "plus de boule noire qui cacherait les étoiles")
	DalleNeant.Ciel.rendre(_camera)
	_verifier(_camera.environment == null and _camera.far == 4321.0, "en partant, la caméra revoit la carte, aussi loin qu'avant")
	_camera.far = 1234.0
	DalleNeant.Ciel.rendre(_camera)
	_verifier(_camera.far == 1234.0, "rendre le ciel une fois de trop ne change rien")
	await process_frame


func _tester_le_demi_tour() -> void:
	print("\n=== La gravité bascule, le ciel reste fixe ===")
	_neant.ciel.montrer(_camera)
	var ciel: Environment = _neant.ciel.environnement
	var images := 0
	var bouge := 0
	if _terrain != null:
		var pose: Transform3D = _neant.ciel.global_transform
		var dessus: Node3D = _terrain.bas
		_terrain.basculer([], Vector3(0.6, 0.0, -0.8))
		while _terrain.en_retournement:
			await physics_frame
			await process_frame
			images += 1
			if not ciel.sky_rotation.is_zero_approx() or _neant.ciel.global_transform != pose or _camera.environment != ciel:
				bouge += 1
		await process_frame
		_verifier(images > 30 and _terrain.bas != dessus, "les dalles ont fait leur demi-tour (%d images)" % images)
	else:
		while images < 40:
			images += 1
			_neant.rotation.z = PI * images / 40.0
			await process_frame
			if not ciel.sky_rotation.is_zero_approx() or _camera.environment != ciel:
				bouge += 1
		_verifier(_neant.global_basis.y.dot(Vector3.DOWN) > 0.99, "le Néant a fait son demi-tour (%d images)" % images)
	_verifier(bouge == 0 and ciel.sky_rotation.is_zero_approx(), "le ciel n'a pas bougé d'une seule image")
