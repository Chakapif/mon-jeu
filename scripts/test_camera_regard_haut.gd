extends SceneTree
## =============================================================================
## test_camera_regard_haut.gd — À la souris, on voit au-dessus de soi
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_camera_regard_haut.gd
## Carte d'essai (la carte de jeu garde sa limite). Sur du plat, une pente qui monte derrière lui, dos à un mur, sous un toit :
## la vue monte presque droit vers le haut, sans que la caméra passe sous le sol ni dans
## le héros ; elle redescend comme avant, une ligne au journal. Code de sortie 1 en cas d'échec.

const HAUT_DEG := 75.0  # au moins, au-dessus de l'horizon

var _nb := 0
var _echecs := 0
var _monde: Node3D
var _joueur: CharacterBody3D
var _rig: Node3D
var _camera: Camera3D
var _crane := 0.0
var _lignes: Array[String] = []


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	_nb += 1
	if not condition:
		_echecs += 1
	print(("[OK]    " if condition else "[ECHEC] ") + texte)


func _lancer() -> void:
	root.size = Vector2i(1280, 720)
	root.get_node("Debug").ligne_notee.connect(func(texte: String) -> void: _lignes.append(texte))
	_monde = Node3D.new()
	root.add_child(_monde)
	current_scene = _monde
	_bloc(Vector3(200.0, 1.0, 200.0), Vector3(0.0, -0.5, 0.0), 0.0)
	_joueur = load("res://scenes/player.tscn").instantiate()
	_rig = _joueur.get_node("CameraPivot")
	_camera = _rig.get_node("PitchPivot/SpringArm3D/Camera3D")
	_monde.add_child(_joueur)
	await _images(30)
	for piece: MeshInstance3D in _joueur.get_node("Knight").find_children("*", "MeshInstance3D", true, false):
		if piece.is_visible_in_tree():
			_crane = maxf(_crane, (piece.global_transform * piece.get_aabb()).end.y - _joueur.global_position.y)

	_verifier(Catalogue.reglage("camera_regard_haut_deg") <= _rig.pitch_max_deg, "carte de jeu : la limite d'avant, %d°" % _rig.pitch_max_deg)
	Catalogue.choisir_reglages("essai")
	var regle: float = Catalogue.reglage("camera_regard_haut_deg")
	_verifier(regle >= HAUT_DEG and regle < 90.0, "réglage : on lève les yeux jusqu'à %d°" % regle)
	await _cas("sur du plat", [])
	await _cas("une pente qui monte derrière lui", [[Vector3(20.0, 1.0, 20.0), Vector3(0.0, 1.5, 12.0), -0.35]])
	await _cas("dos à un mur", [[Vector3(8.0, 6.0, 1.0), Vector3(0.0, 3.0, 1.2), 0.0]])
	await _cas("sous un toit bas", [[Vector3(8.0, 0.5, 8.0), Vector3(0.0, 3.4, 0.0), 0.0]])
	await _tester_le_reste()
	_monde.free()
	print("\n=== %d vérifications, %d échec(s) ===" % [_nb, _echecs])
	quit(1 if _echecs > 0 else 0)


func _images(nombre: int) -> void:
	for i in nombre:
		await physics_frame


func _bloc(taille: Vector3, lieu: Vector3, pente: float) -> StaticBody3D:
	var bloc := StaticBody3D.new()
	var forme := CollisionShape3D.new()
	forme.shape = BoxShape3D.new()
	forme.shape.size = taille
	bloc.add_child(forme)
	bloc.position = lieu
	bloc.rotation.x = pente
	_monde.add_child(bloc)
	return bloc


## Le héros à l'origine, tourné vers -Z : la caméra est derrière lui, vers +Z.
func _poser() -> void:
	_joueur.global_position = Vector3(0.0, 0.02, 0.0)
	_joueur.velocity = Vector3.ZERO
	_joueur.cap = PI
	_rig.rotation.y = 0.0
	_rig.pitch_pivot.rotation.x = deg_to_rad(-20.0)
	_rig.tourner(0.0, 0.0, false)
	_joueur.reset_physics_interpolation()


## Sous la caméra, le sol est plus bas qu'elle (aucun bloc ne la contient).
func _sous_le_sol() -> bool:
	var lieu := _camera.global_position
	var requete := PhysicsPointQueryParameters3D.new()
	requete.position = lieu
	requete.exclude = [_joueur.get_rid()]
	return not _joueur.get_world_3d().direct_space_state.intersect_point(requete).is_empty()


func _dans_le_heros() -> bool:
	var ecart := _camera.global_position - _joueur.global_position
	return Vector2(ecart.x, ecart.z).length() < 0.35 and ecart.y < _crane + 0.1


func _cas(nom: String, blocs: Array) -> void:
	print("\n-- %s --" % nom)
	var poses: Array[Node3D] = []
	for bloc: Array in blocs:
		poses.append(_bloc(bloc[0], bloc[1], bloc[2]))
	_poser()
	await _images(60)
	var avant := _camera.global_position
	# La souris monte, par petits pas comme une vraie, bien plus loin que la limite.
	for i in 60:
		_rig.tourner(0.0, 0.05, false)
		await physics_frame
	await _images(30)
	var vue := rad_to_deg(asin(clampf(-_camera.global_basis.z.y, -1.0, 1.0)))
	_verifier(vue >= HAUT_DEG, "%s : la vue monte à %.0f° au-dessus de l'horizon" % [nom, vue])
	_verifier(not _sous_le_sol() and not _dans_le_heros(),
		"%s : caméra hors du sol et hors du héros (à %.2f m de lui, %.2f m du sol)" % [
		nom, Vector2(_camera.global_position.x - _joueur.global_position.x, _camera.global_position.z - _joueur.global_position.z).length(),
		_camera.global_position.y])
	_verifier(_rig.pitch_pivot.rotation.x <= deg_to_rad(_rig.pitch_max_deg) + 0.001,
		"%s : le bras ne descend pas plus bas qu'avant (%.0f°)" % [nom, rad_to_deg(_rig.pitch_pivot.rotation.x)])
	for i in 80:
		_rig.tourner(0.0, -0.05, false)
		await physics_frame
	await _images(30)
	_verifier(_rig.levee() == 0.0 and _camera.rotation.x == 0.0 and is_equal_approx(_rig.pitch_pivot.rotation.x, deg_to_rad(_rig.pitch_min_deg)),
		"%s : elle redescend jusqu'à la limite d'avant, %.0f°" % [nom, rad_to_deg(_rig.pitch_pivot.rotation.x)])
	_poser()
	await _images(60)
	_verifier(_camera.global_position.distance_to(avant) < 0.05, "%s : remise en place, la caméra d'avant" % nom)
	for bloc in poses:
		bloc.free()


func _tester_le_reste() -> void:
	print("\n-- Le reste --")
	var notees := _lignes.filter(func(l: String) -> bool: return "regarde au-dessus du héros" in l)
	_verifier(notees.size() >= 4, "au journal : %d lignes « regarde au-dessus du héros », la première : %s" % [
		notees.size(), notees[0] if notees.size() > 0 else "aucune"])
	# Un script remet le bras ailleurs (une cinématique, le vol) : la caméra se rabaisse.
	_poser()
	for i in 60:
		_rig.tourner(0.0, 0.05, false)
	_rig.pitch_pivot.rotation.x = deg_to_rad(-30.0)
	await _images(2)
	_verifier(_rig.levee() == 0.0 and absf(_camera.rotation.x) < 0.001, "bras remis ailleurs par un script : la caméra n'est plus levée (%.1f°, %.1f°, bras %.1f°)" % [
		rad_to_deg(_rig.levee()), rad_to_deg(_camera.rotation.x), rad_to_deg(_rig.pitch_pivot.rotation.x)])
	# Le vol élargit la limite du bras : il descend jusque-là, et on lève encore les yeux au-delà.
	var avant: float = _rig.pitch_max_deg
	_rig.pitch_max_deg = 50.0
	_poser()
	for i in 60:
		_rig.tourner(0.0, 0.05, false)
	_verifier(is_equal_approx(_rig.pitch_pivot.rotation.x, deg_to_rad(50.0))
		and is_equal_approx(rad_to_deg(_rig.pitch_pivot.rotation.x + _rig.levee()), Catalogue.reglage("camera_regard_haut_deg")),
		"limite du bras à 50° : le bras va à %.0f°, la vue à %.0f°" % [rad_to_deg(_rig.pitch_pivot.rotation.x),
		rad_to_deg(_rig.pitch_pivot.rotation.x + _rig.levee())])
	_rig.pitch_max_deg = avant
	_poser()
