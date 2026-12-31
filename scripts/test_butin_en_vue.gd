extends SceneTree
## =============================================================================
## test_butin_en_vue.gd — Le signe de butin d'un corps ne se voit pas à travers un mur
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_butin_en_vue.gd
## Carte d'essai (corps_au_sol.gd) : un corps à 20 m, en vue, puis derrière un mur posé
## entre la caméra et lui ; puis un corps à 5 m, derrière le même mur. Code 1 si un test échoue.

const Cartes := preload("res://scripts/cartes.gd")
const Apparition := preload("res://scripts/apparition.gd")
const BUTIN := {"id": "epee", "rarete": "commun", "quantite": 1}

var _echecs := 0
var _heros: CharacterBody3D
var _gardien: Node
var _lignes: Array[String] = []


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print("[OK]    " if condition else "[ECHEC] ", texte)
	_echecs += int(not condition)


func _images(n: int) -> void:
	for i in n:
		await physics_frame


func _lancer() -> void:
	root.get_node("Debug").ligne_notee.connect(func(ligne: String) -> void:
		if ligne.contains("signes de butin cachés"):
			_lignes.append(ligne))
	Catalogue.choisir_reglages(Cartes.CARTES["essai"]["reglages"])
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	for i in 900:
		await process_frame
		if i > 10 and current_scene != null and current_scene.scene_file_path == Cartes.CARTES["essai"]["scene"]:
			break
	await _images(30)
	_heros = current_scene.get_node("Player")
	_heros.get_node("CombatJoueur").intouchable = true
	_gardien = get_first_node_in_group("corps_au_sol")
	_verifier(_gardien != null, "les corps sont gardés sur la carte d'essai")
	# Un coin dégagé, loin du château : le héros regarde vers +x.
	_heros.global_position = Vector3(20.0, 30.0, 120.0)
	await _images(5)
	_heros.global_position = _sol(Vector3(20.0, 0.0, 120.0)) + Vector3.UP * 0.1
	await _images(20)
	var camera := root.get_viewport().get_camera_3d()
	var loin := await _mort(camera, 20.0)
	_gardien.avancer(0.3)
	_verifier(_signe(loin).visible, "à 20 m, en vue : le signe se montre")
	var mur := _mur(camera.global_position.lerp(_signe(loin).global_position, 0.5), camera)
	await _images(3)
	_gardien.avancer(0.3)
	_verifier(not _signe(loin).visible, "derrière un mur : le signe se cache")
	await _images(70)  # le journal : une ligne par seconde au plus
	var pres := await _mort(camera, 0.0, _heros.global_position + _devant(camera) * 5.0)
	mur.global_position = camera.global_position.lerp(_signe(pres).global_position, 0.5)
	await _images(3)
	_gardien.avancer(0.3)
	_verifier(_signe(pres).visible, "à 5 m du héros, même derrière le mur : le signe se montre")
	mur.queue_free()
	await _images(3)
	for i in 5:
		await _images(15)
		_gardien.avancer(0.3)
	_verifier(_signe(loin).visible, "le mur parti : le signe revient")
	_verifier(_lignes.size() >= 2 and _lignes.any(func(l: String) -> bool: return l.contains("cachés par le décor : 1 sur")),
		"au journal : %s" % [_lignes])
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _devant(camera: Camera3D) -> Vector3:
	var vers := -camera.global_basis.z
	vers.y = 0.0
	return vers.normalized()


func _sol(point: Vector3) -> Vector3:
	var espace := (current_scene as Node3D).get_world_3d().direct_space_state
	var touche := espace.intersect_ray(PhysicsRayQueryParameters3D.create(point + Vector3.UP * 200.0, point + Vector3.DOWN * 200.0, 1, [_heros.get_rid()]))
	return point if touche.is_empty() else touche["position"]


# Un squelette tué devant la caméra, à [param distance] du héros (ou là où on le dit).
func _mort(camera: Camera3D, distance: float, ou := Vector3.INF) -> CharacterBody3D:
	var ici := ou if ou != Vector3.INF else _heros.global_position + _devant(camera) * distance
	var ennemi := Apparition.creer("squelette_guerrier")
	ennemi.set_meta("poste_bulle", true)
	ennemi.position = _sol(ici) + Vector3.UP * 0.1
	current_scene.add_child(ennemi)
	ennemi.subir_degats(ennemi.pv_max * 3)
	ennemi.butin = BUTIN.duplicate()
	ennemi.autres_butins = []
	if ennemi.get_node_or_null("SigneButin") == null:
		ennemi._marquer_butin(0.9)
	await _images(5)
	return ennemi


func _signe(corps: Node3D) -> Node3D:
	return corps.get_node("SigneButin")


# Un pan de décor, tourné vers la caméra.
func _mur(milieu: Vector3, camera: Camera3D) -> StaticBody3D:
	var mur := StaticBody3D.new()
	mur.collision_layer = 1
	var forme := CollisionShape3D.new()
	forme.shape = BoxShape3D.new()
	forme.shape.size = Vector3(8.0, 8.0, 0.5)
	mur.add_child(forme)
	current_scene.add_child(mur)
	mur.global_position = milieu
	mur.look_at(camera.global_position * Vector3(1, 0, 1) + Vector3.UP * milieu.y)
	return mur
