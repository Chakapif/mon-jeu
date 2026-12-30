extends SceneTree
## =========================================================================
## test_vol_plane.gd — Tremplin, vol plané et cas de solidité
## =========================================================================
## godot --headless --fixed-fps 60 --path . --script res://scripts/test_vol_plane.gd
## Affiche aussi la distance et la durée mesurées depuis 20, 40 et 60 m.

const TREMPLIN := preload("res://scenes/tremplin.tscn")

var _scene: Node3D
var _joueur: CharacterBody3D
var _vol: Node3D
var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Tests du vol plané ===")
	for hauteur in [20.0, 40.0, 60.0]:
		await _tester_distance(hauteur)
	await _tester_commandes_et_sorts()
	await _tester_molette()
	await _tester_lacher()
	await _tester_obstacle("un mur", _boite(Vector3(20.0, 60.0, 1.0)))
	await _tester_obstacle("une île", _boite(Vector3(16.0, 12.0, 16.0)))
	var tronc := CylinderShape3D.new()
	tronc.radius = 0.6
	tronc.height = 60.0
	await _tester_obstacle("un arbre", tronc)
	await _tester_toit()
	await _tester_eau()
	await _tester_mort()
	await _tester_deplacement()
	await _tester_panneau()
	await _tester_sauvegarde()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _charger() -> void:
	if _scene != null:
		_scene.free()
	root.get_node("Joueur").personnage.restaurer_tout()
	_scene = load("res://scenes/main.tscn").instantiate()
	root.add_child(_scene)
	_joueur = _scene.get_node("Player")
	_vol = _joueur.get_node("VolPlane")
	await _attendre(0.5)


## Plate-forme à [param hauteur] m, au sud de la carte, avec son tremplin ; le
## joueur tombe dedans et le vol commence (regard vers le nord, -Z).
func _decoller(hauteur: float) -> void:
	await _charger()
	_bloc(Vector3(0.0, hauteur - 0.5, 170.0), _boite(Vector3(6.0, 1.0, 6.0)))
	var tremplin := TREMPLIN.instantiate()
	tremplin.position = Vector3(0.0, hauteur, 170.0)
	_scene.add_child(tremplin)
	_joueur.global_position = Vector3(0.0, hauteur + 1.2, 170.0)
	_joueur.velocity = Vector3.ZERO
	await _jusqu_a(func(): return _vol.actif(), 2.0)


func _boite(taille: Vector3) -> BoxShape3D:
	var boite := BoxShape3D.new()
	boite.size = taille
	return boite


func _bloc(position: Vector3, forme: Shape3D) -> void:
	var corps := StaticBody3D.new()
	var collision := CollisionShape3D.new()
	collision.shape = forme
	corps.add_child(collision)
	corps.position = position
	_scene.add_child(corps)


func _tester_distance(hauteur: float) -> void:
	await _decoller(hauteur)
	_verifier(_vol.actif(), "%d m : le tremplin lance le joueur" % hauteur)
	var depart := _joueur.global_position
	var images := 0
	var sommet := depart.y
	while _vol.actif() and images < 3600:
		await physics_frame
		images += 1
		sommet = maxf(sommet, _joueur.global_position.y)
	var arrivee := _joueur.global_position
	var distance := Vector2(arrivee.x - depart.x, arrivee.z - depart.z).length()
	print("MESURE départ %d m : sommet %.1f m, %.0f m parcourus en %.1f s, arrivée %s" % [
		hauteur, sommet, distance, images / 60.0, arrivee])
	_verifier(not _vol.actif(), "%d m : le vol se termine" % hauteur)
	_verifier(distance >= hauteur * 4.0, "%d m : au moins 4 m parcourus par mètre de départ" % hauteur)
	await _verifier_au_sol("%d m" % hauteur)
	_verifier(_joueur.get_node("StatsVitales").pv_courants > 0, "%d m : vivant à l'arrivée" % hauteur)
	# Les squelettes proches de l'arrivée se chargent, un par image.
	await _attendre(2.0)
	var manquants := 0
	for poste in _scene.get_node("BulleEnnemis").obtenir_postes():
		var ecart := Vector2(poste.position.x - _joueur.global_position.x,
			poste.position.z - _joueur.global_position.z).length()
		if poste.vivant and ecart < 75.0 and not poste.charge:
			manquants += 1
	_verifier(manquants == 0, "%d m : squelettes chargés à l'arrivée (%d manquants)" % [hauteur, manquants])


func _tester_commandes_et_sorts() -> void:
	await _decoller(40.0)
	var bras: SpringArm3D = _joueur.get_node("CameraPivot/PitchPivot/SpringArm3D")
	var zoom: float = bras.spring_length - _vol._recul
	await _jusqu_a(func(): return _vol.etat == _vol.Etat.PLANE, 3.0)
	await _attendre(1.0)
	_verifier(Vector2(_joueur.velocity.x, _joueur.velocity.z).length() > 19.0, "on avance vite")
	_verifier(is_equal_approx(_joueur.velocity.y, -4.0), "on perd de l'altitude régulièrement")
	_verifier(bras.spring_length > zoom + 2.5, "la caméra recule")
	_verifier(_joueur.get_node("Knight").rotation.x > 0.5, "le corps est penché")
	var combat := _joueur.get_node("CombatJoueur")
	_verifier(not combat.lancer_case(0) and not combat.lancer("coup_rapide"), "ni attaque ni sort")
	_verifier(_scene.get_node("Hud/Racine/BarreSorts").modulate.a < 0.5, "les cases sont voilées")
	var avant := _joueur.velocity
	Input.action_press("pas_droite")
	await _attendre(0.3)
	_verifier(absf(_joueur.get_node("Knight").rotation.z) > 0.15, "le corps s'incline dans le virage")
	await _attendre(0.2)
	_verifier(_joueur.velocity.x > avant.x + 5.0, "on tourne avec les touches")
	Input.action_release("pas_droite")
	await _jusqu_a(func(): return not _vol.actif(), 30.0)
	await _attendre(2.0)
	_verifier(is_equal_approx(bras.spring_length, zoom), "la caméra revient au zoom d'avant")
	_verifier(_scene.get_node("Hud/Racine/BarreSorts").modulate.a == 1.0, "les cases reviennent")
	_verifier(is_zero_approx(_joueur.get_node("Knight").rotation.x), "le corps se redresse")


# En vol, la molette règle le zoom choisi, sans les mètres que le vol ajoute (#270).
# Un cran vers l'avant rapproche de 0,5 m, entre 2 et 8 m.
func _tester_molette() -> void:
	await _charger()
	var bras: SpringArm3D = _joueur.get_node("CameraPivot/PitchPivot/SpringArm3D")
	for cas in [
		# zoom au sol, crans vers l'avant, zoom attendu ensuite
		[8.0, 0, 8.0], [8.0, 1, 7.5], [8.0, 2, 7.0], [7.0, 1, 6.5], [5.0, 1, 4.5],
		[8.0, -1, 8.0], [2.0, 1, 2.0],
	]:
		bras.spring_length = cas[0]
		_joueur.global_position = Vector3(0.0, 40.0, 170.0)
		_vol.decoller()
		await _attendre(1.0)
		var recul: float = _vol._recul
		for i in absi(cas[1]):
			var cran := InputEventMouseButton.new()
			cran.button_index = MOUSE_BUTTON_WHEEL_UP if cas[1] > 0 else MOUSE_BUTTON_WHEEL_DOWN
			cran.position = root.get_visible_rect().get_center()
			cran.pressed = true
			root.push_input(cran, true)
		var en_vol := bras.spring_length
		_verifier(_vol.actif() and recul > 2.5 and is_equal_approx(en_vol, cas[2] + recul),
			"zoom %.1f, %d cran(s) en vol : %.1f m en vol (attendu %.1f)" % [cas[0], cas[1], en_vol, cas[2] + recul])
		_vol.arreter()
		await _attendre(1.0)
		_verifier(is_equal_approx(bras.spring_length, cas[2]),
			"zoom %.1f, %d cran(s) en vol : %.1f m après le vol (attendu %.1f)" % [cas[0], cas[1], bras.spring_length, cas[2]])


func _tester_lacher() -> void:
	await _decoller(40.0)
	await _jusqu_a(func(): return _vol.etat == _vol.Etat.PLANE, 3.0)
	await _attendre(1.0)
	Input.action_press("sauter")
	await _attendre(0.1)
	Input.action_release("sauter")
	_verifier(not _vol.actif(), "la touche de saut lâche le vol")
	await _verifier_au_sol("lâcher")


func _tester_obstacle(nom: String, forme: Shape3D) -> void:
	await _decoller(30.0)
	_bloc(Vector3(0.0, 30.0, 120.0), forme)
	await _jusqu_a(func(): return not _vol.actif(), 20.0)
	_verifier(not _vol.actif() and _joueur.global_position.z > 118.0,
		"%s pris de face arrête le vol (%s)" % [nom, _joueur.global_position])
	await _verifier_au_sol(nom)


func _tester_toit() -> void:
	await _decoller(30.0)
	_bloc(Vector3(0.0, 29.5, 100.0), _boite(Vector3(30.0, 1.0, 60.0)))
	await _jusqu_a(func(): return not _vol.actif(), 20.0)
	await _attendre(0.2)
	_verifier(_joueur.is_on_floor() and _joueur.global_position.y > 29.0,
		"on se pose sur un toit (%s)" % _joueur.global_position)


func _tester_eau() -> void:
	await _charger()
	var eau: MeshInstance3D = _scene.get_node("Terrain/Eau")
	var niveau := eau.mesh.get_aabb().position.y
	# Le point d'eau le plus profond : sous lui, le lit du lac.
	var lac := Vector3.ZERO
	var fond := niveau
	var espace := _scene.get_world_3d().direct_space_state
	for sommet in eau.mesh.get_faces():
		var rayon := PhysicsRayQueryParameters3D.create(sommet + Vector3.UP * 0.1,
			sommet + Vector3.DOWN * 30.0, 1)
		var touche := espace.intersect_ray(rayon)
		if not touche.is_empty() and touche.position.y < fond:
			fond = touche.position.y
			lac = sommet
	_verifier(fond < niveau - 0.5, "un lac est trouvé (fond %.1f, eau %.1f)" % [fond, niveau])
	_joueur.global_position = Vector3(lac.x, niveau + 1.0, lac.z)
	# Presque sans avancer : on redescend sur place.
	_vol.decoller({"vitesse_plane": 0.6, "vitesse_montee": 0.0})
	await _jusqu_a(func(): return not _vol.actif(), 20.0)
	_verifier(not _vol.actif() and _joueur.global_position.y <= niveau + 0.01,
		"le vol finit en touchant l'eau (%.2f)" % _joueur.global_position.y)


func _tester_mort() -> void:
	await _decoller(40.0)
	await _attendre(2.0)
	_joueur.get_node("CombatJoueur").recevoir_degats(100000)
	await _attendre(0.5)
	_verifier(not _vol.actif(), "la mort arrête le vol")
	_verifier(_joueur.global_position.distance_to(_scene.get_node("SpawnPoint").global_position) < 2.0,
		"retour au départ (%s)" % _joueur.global_position)
	_verifier(is_zero_approx(_joueur.get_node("Knight").rotation.x), "debout au départ")


# Ce que fait le chargement d'une partie : la position change d'un coup.
func _tester_deplacement() -> void:
	await _decoller(40.0)
	await _attendre(2.0)
	_joueur.global_position = Vector3(10.0, 1.0, 10.0)
	await _attendre(0.5)
	_verifier(not _vol.actif(), "un déplacement du joueur arrête le vol")
	_verifier(_joueur.global_position.distance_to(Vector3(10.0, 0.0, 10.0)) < 3.0,
		"on reste où la partie nous a mis (%s)" % _joueur.global_position)


func _tester_panneau() -> void:
	await _decoller(20.0)
	await _attendre(1.5)
	var sac: Panel = _scene.get_node("Hud/Racine/PanneauSac")
	_scene.get_node("Hud")._basculer_panneau(sac)
	_scene.get_node("Carte").basculer()
	await _jusqu_a(func(): return not _vol.actif(), 30.0)
	_verifier(not _vol.actif(), "panneau ou carte ouverts en vol : le vol se termine normalement")
	await _verifier_au_sol("panneau")


# La sauvegarde automatique tombe en plein vol.
func _tester_sauvegarde() -> void:
	await _decoller(40.0)
	await _attendre(2.0)
	var sauvegarde := root.get_node("Sauvegarde")
	sauvegarde.chemin = "user://test_vol_plane.json"
	sauvegarde.actif = true
	sauvegarde._corps = _joueur
	sauvegarde._sauvegarder_partie()
	var position: Vector3 = sauvegarde.charger(root.get_node("Joueur"))["position"]
	_verifier(position.distance_to(_vol.point_de_depart) < 0.1,
		"sauvegarde en vol : on reprendra au départ du vol (%s)" % position)
	sauvegarde.actif = false
	sauvegarde._corps = null
	DirAccess.remove_absolute(sauvegarde.chemin)


func _verifier_au_sol(nom: String) -> void:
	var posee: bool = await _jusqu_a(func(): return _joueur.is_on_floor(), 10.0)
	_verifier(posee, "%s : le joueur finit posé, pas coincé (%s)" % [nom, _joueur.global_position])


func _jusqu_a(condition: Callable, duree: float) -> bool:
	for i in roundi(duree * 60.0):
		if condition.call():
			return true
		await physics_frame
	return condition.call()


func _attendre(duree: float) -> void:
	for i in roundi(duree * Engine.physics_ticks_per_second):
		await physics_frame
	await process_frame


func _verifier(ok: bool, texte: String) -> void:
	print("[OK] " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1
