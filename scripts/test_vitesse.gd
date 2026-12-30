extends SceneTree
## Vérifie les vitesses de course du joueur et des squelettes, dans la vraie scène.
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_vitesse.gd
## Code de sortie 1 si un test échoue.

const IMAGE := 1.0 / 60.0
## [scène, course du joueur, course des squelettes, cadence des animations, dash]
const CARTES := [
	["res://scenes/main.tscn", 5.0, 3.5, 1.0, 4.0],
	["res://scenes/essai.tscn", 10.0, 7.0, 2.0, 6.0],
]
## Exprès plus lents que les autres : [sur la carte de jeu, sur la carte d'essai].
const LOURDS := {"squelette_chevalier": [3.0, 6.0], "squelette_golem": [2.5, 6.0]}
const PLAINE := Vector3(30, 0, -20)

var _carte: Array
var _scene: Node
var _joueur: CharacterBody3D
var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print("[OK] " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _charger() -> void:
	if _scene != null:
		_scene.free()
	root.get_node("Joueur").personnage.restaurer_tout()
	_scene = load(_carte[0]).instantiate()
	root.add_child(_scene)
	_joueur = _scene.get_node("Player")
	for e in _scene.get_node("Ennemis").get_children():
		e.process_mode = Node.PROCESS_MODE_DISABLED
	for coffre in get_nodes_in_group("coffres"):  # l'un d'eux est sur la piste
		coffre.queue_free()
	await _images(30)
	var navigation: Node = _scene.get_node_or_null("NavigationEnnemis")
	var debut := Time.get_ticks_msec()
	while navigation != null and not navigation.est_prete() and Time.get_ticks_msec() - debut < 60000:
		await physics_frame


func _images(n: int) -> void:
	for i in n:
		await physics_frame
		_joueur.get_node("CombatJoueur").stats.pv_courants = 100


func _plat(v: Vector3) -> float:
	return Vector2(v.x, v.z).length()


func _sol(point: Vector3) -> Vector3:
	var exclus: Array[RID] = []
	for i in 20:
		var requete := PhysicsRayQueryParameters3D.create(
			Vector3(point.x, 100.0, point.z), Vector3(point.x, -50.0, point.z), 1)
		requete.exclude = exclus
		var touche := root.world_3d.direct_space_state.intersect_ray(requete)
		if touche.is_empty():
			break
		if _scene.get_node("Terrain").is_ancestor_of(touche.collider):
			return touche.position + Vector3(0, 0.05, 0)
		exclus.append(touche.rid)
	return point


## Tient les touches, et rend le plus grand pas fait en une image.
func _courir(touches: Array, images: int) -> float:
	for t in touches:
		Input.action_press(t)
	var pire := 0.0
	for i in images:
		var avant := _joueur.global_position
		await physics_frame
		pire = maxf(pire, _plat(_joueur.global_position - avant))
	for t in touches:
		Input.action_release(t)
	return pire


## Tourne la caméra et le héros pour que "avancer" mène vers le point.
func _viser(point: Vector3) -> void:
	var vers := point - _joueur.global_position
	_joueur.get_node("CameraPivot").rotation.y = atan2(-vers.x, -vers.z)
	_joueur.get_node("CameraPivot").aligner_le_heros()


func _boite(position: Vector3, taille: Vector3) -> StaticBody3D:
	var mur := StaticBody3D.new()
	var forme := CollisionShape3D.new()
	var boite := BoxShape3D.new()
	boite.size = taille
	forme.shape = boite
	mur.add_child(forme)
	mur.position = position
	_scene.add_child(mur)
	return mur


func _lancer() -> void:
	print("=== Tests des vitesses ===")
	for carte in CARTES:
		_carte = carte
		print("--- %s ---" % carte[0])
		await _tester_joueur()
		await _tester_obstacles()
		_tester_donnees()
		await _tester_melee()
		await _tester_tireur()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _tester_joueur() -> void:
	await _charger()
	var anim: AnimationPlayer = _joueur.get_node("AnimationPlayer")
	for essai in [["avant", ["avancer"]], ["recul", ["reculer"]], ["pas gauche", ["pas_gauche"]],
			["diagonale", ["avancer", "pas_droite"]]]:
		_joueur.global_position = _sol(PLAINE)
		await _images(20)
		for t in essai[1]:
			Input.action_press(t)
		await _images(10)
		var debut := _joueur.global_position
		await _images(30)
		var allure := _plat(_joueur.global_position - debut) / (30 * IMAGE)
		var cadence := anim.get_playing_speed()
		for t in essai[1]:
			Input.action_release(t)
		# On recule moins vite, comme dans WoW (#95) ; la marche arrière garde sa cadence.
		var recul: bool = essai[0] == "recul"
		var attendue: float = _carte[1] * (float(_joueur.part_recul) if recul else 1.0)
		var cadence_attendue: float = _joueur.cadence_recul if recul else _carte[3]
		_verifier(absf(allure - attendue) < 0.3 and is_equal_approx(cadence, cadence_attendue),
			"joueur, %s : %.2f m/s, animation x%.2f" % [essai[0], allure, cadence])
	var dash := Catalogue.obtenir_capacite("dash")
	var vitesse_dash: float = dash["distance"] / dash["duree"]
	_verifier(vitesse_dash >= _joueur.vitesse * 1.5,
		"dash : %.1f m en %.2f s, %.1f m/s contre %.1f m/s en courant" % [
			dash["distance"], dash["duree"], vitesse_dash, _joueur.vitesse])
	_joueur.global_position = _sol(PLAINE)
	await _images(20)
	var avant_dash := _joueur.global_position
	_joueur.get_node("CombatJoueur").lancer("dash")
	await _images(50)
	var longueur := _plat(_joueur.global_position - avant_dash)
	_verifier(absf(longueur - float(_carte[4])) < 0.1,
		"dash mesuré : %.2f m, attendu %.1f" % [longueur, _carte[4]])
	await _images(20)
	var haut := _joueur.global_position.y
	var sommet := haut
	Input.action_press("avancer")
	Input.action_press("sauter")
	await _images(2)
	Input.action_release("sauter")
	for i in 90:
		await physics_frame
		sommet = maxf(sommet, _joueur.global_position.y)
	Input.action_release("avancer")
	_verifier(sommet - haut > 1.2 and sommet - haut < 1.9 and _joueur.is_on_floor(),
		"saut en courant : %.2f m de haut, retombé au sol=%s" % [sommet - haut, _joueur.is_on_floor()])
	# La descente des départs de l'issue 70 : on reste collé au sol ?
	_joueur.global_position = Vector3(-16.07, 4.46, 72.33)
	_viser(Vector3(-6.78, 0.71, 44.10))
	await _images(20)
	Input.action_press("avancer")
	var en_air := 0
	var bas := 0.0
	for i in 150:
		await physics_frame
		if not _joueur.is_on_floor():
			en_air += 1
		bas = minf(bas, _joueur.global_position.y - _sol(_joueur.global_position).y)
	Input.action_release("avancer")
	_verifier(en_air < 45 and bas > -0.3,
		"descente : %d images sur 150 sans toucher le sol, sous le terrain de %.2f m au plus" % [en_air, -bas])


func _tester_obstacles() -> void:
	await _charger()
	_joueur.global_position = _sol(PLAINE)
	await _images(20)
	# Une cloison de 10 cm, plus fine que n'importe quelle porte.
	var z := PLAINE.z + 5.0
	var cloison := _boite(Vector3(PLAINE.x, 3, z), Vector3(12, 8, 0.1))
	_viser(Vector3(PLAINE.x, 0, z + 5))
	var pire := await _courir(["avancer"], 90)
	_verifier(_joueur.global_position.z < z, "cloison de 10 cm en courant : arrêté à %.2f m devant" % (z - _joueur.global_position.z))
	_joueur.global_position = _sol(PLAINE)
	await _images(10)
	_viser(Vector3(PLAINE.x, 0, z + 5))
	var dash := Catalogue.obtenir_capacite("dash")
	_joueur.global_position.z = z - 2.0
	await _images(5)
	_joueur.get_node("CombatJoueur")._dash_restant = dash["duree"]
	_joueur.get_node("CombatJoueur")._dash_vitesse = Vector3(0, 0, dash["distance"] / dash["duree"])
	await _images(40)
	_verifier(_joueur.global_position.z < z, "cloison de 10 cm en dash : arrêté à %.2f m devant" % (z - _joueur.global_position.z))
	cloison.free()
	# Des troncs de la forêt, de face.
	var troncs: Array[Vector3] = []
	for forme: CollisionShape3D in _scene.get_node("ForestFar").find_children("*", "CollisionShape3D", true, false):
		var p := forme.global_position
		if absf(_sol(p).y) < 0.2 and p.length() < 70.0:
			troncs.append(Vector3(p.x, 0.0, p.z))
	troncs.sort_custom(func(a, b): return a.length() < b.length())
	for i in [0, 10, 20]:
		var tronc := troncs[i]
		var axe := tronc.normalized()
		_joueur.global_position = _sol(tronc - axe * 3.0)
		await _images(10)
		_viser(tronc)
		var approche := 1e9
		Input.action_press("avancer")
		for n in 60:
			await physics_frame
			approche = minf(approche, _plat(_joueur.global_position - tronc))
		Input.action_release("avancer")
		_verifier(approche > 0.3, "tronc (%.1f / %.1f) : au plus près à %.2f m du centre" % [tronc.x, tronc.z, approche])
	# Le mur nord du château, de l'extérieur et de la cour.
	for essai in [[Vector3(80, 0, -36), Vector3(80, 0, -24)], [Vector3(80, 0, -24), Vector3(80, 0, -36)]]:
		_joueur.global_position = _sol(essai[0])
		await _images(15)
		_viser(essai[1])
		await _courir(["avancer"], 90)
		var sens: float = signf(essai[1].z - essai[0].z)
		var parcouru: float = (_joueur.global_position.z - essai[0].z) * sens
		_verifier(parcouru < 9.0, "mur du château depuis z=%d : %.1f m parcourus sur 12" % [essai[0].z, parcouru])


func _tester_donnees() -> void:
	var lents: Array[String] = []
	var nombre := 0
	for pnj in Catalogue.lister_pnjs():
		var id: String = pnj if pnj is String else pnj["id"]
		var fiche := Catalogue.obtenir_pnj(id)
		if fiche["famille"] == "squelette" and id not in LOURDS:
			nombre += 1
			if fiche["vitesse"] != _carte[2]:
				lents.append(id)
	_verifier(nombre >= 7 and lents.is_empty(), "%d squelettes à %.1f m/s (autres : %s)" % [nombre, _carte[2], lents])
	for id: String in LOURDS:
		var voulue: float = LOURDS[id][CARTES.find(_carte)]
		var vitesse: float = Catalogue.obtenir_pnj(id)["vitesse"]
		_verifier(is_equal_approx(vitesse, voulue), "%s, plus lourd : %.1f m/s, voulu %.1f" % [id, vitesse, voulue])


func _squelette(id: String, ou: Vector3) -> CharacterBody3D:
	var e: CharacterBody3D = load("res://scenes/ennemi.tscn").instantiate()
	e.id_pnj = id
	e.position = ou
	_scene.add_child(e)
	return e


func _tester_melee() -> void:
	await _charger()
	_joueur.global_position = _sol(PLAINE)
	await _images(20)
	var e := _squelette("squelette_guerrier", _sol(PLAINE + Vector3(0, 0, 12)))
	# Avec « ennemis_agressifs », il tourne autour du héros entre deux coups (conduite_vive.gd).
	var vif: bool = e._vif != null
	if vif:
		e._vif._attente_bond = 1e6  # un saut n'est pas sa course ; test_ennemis_agressifs.gd le vérifie
	var temps := 0.0
	var proche := 1e9
	var cadence := 0.0
	var allure := 0.0
	while e.etat != e.Etat.ATTAQUE and temps < 6.0:
		await _images(1)
		temps += IMAGE
		proche = minf(proche, e.global_position.z - _joueur.global_position.z)
		if e.etat == e.Etat.POURSUITE:
			cadence = maxf(cadence, e.lecteur.get_playing_speed())
			# La plus grande vitesse tenue : le chemin n'est pas droit.
			allure = maxf(allure, _plat(e.get_real_velocity()))
	var arret := e.global_position
	var sorties := 0
	var loin := _plat(e.global_position - _joueur.global_position)
	var au_plus_pres := loin
	var au_plus_loin := loin
	var demi_tours := 0
	var dernier := 0.0
	var allures_du_coup := []
	for i in 300:
		await _images(1)
		if e.etat != e.Etat.ATTAQUE:
			sorties += 1
		var avant := loin
		loin = _plat(e.global_position - _joueur.global_position)
		au_plus_pres = minf(au_plus_pres, loin)
		au_plus_loin = maxf(au_plus_loin, loin)
		var sens := signf(snappedf(loin - avant, 0.005))
		if sens != 0.0:
			if dernier != 0.0 and sens != dernier:
				demi_tours += 1
			dernier = sens
		if e._impact_dans >= 0.0 and not e.lecteur.speed_scale in allures_du_coup:
			allures_du_coup.append(e.lecteur.speed_scale)
	# Avec « animations_vivantes », la cadence suit le clip choisi.
	var voulue: float = _carte[3]
	if not e._variete().is_empty():
		voulue = e.vitesse / float(e.reglages_animation()["allures"][e.anim_poursuite])
	_verifier(absf(allure - _carte[2]) < 0.5 and absf(cadence - voulue) < 0.05,
		"squelette en poursuite : %.2f m/s, animation x%.2f" % [allure, cadence])
	_verifier(proche > 0.8 and proche <= e.portee_attaque,
		"il s'arrête à %.2f m du joueur sans le dépasser (portée %.1f), en %.1f s" % [proche, e.portee_attaque, temps])
	if vif:
		_verifier(au_plus_pres > 0.8 and au_plus_loin <= e.portee_attaque and demi_tours <= 1 and sorties == 0,
			"5 s à portée : il tourne entre %.2f et %.2f m du héros, %d demi-tour(s), %d images hors attaque" % [
				au_plus_pres, au_plus_loin, demi_tours, sorties])
		_verifier(allures_du_coup.size() == 1 and is_equal_approx(allures_du_coup[0], 1.0),
			"à l'attaque, animation à vitesse normale (x%s)" % [allures_du_coup])
	else:
		_verifier(_plat(e.global_position - arret) < 0.05 and sorties == 0,
			"5 s à portée : bougé de %.3f m, %d images hors attaque" % [_plat(e.global_position - arret), sorties])
		_verifier(is_equal_approx(e.lecteur.speed_scale, 1.0), "à l'attaque, animation à vitesse normale (x%.2f)" % e.lecteur.speed_scale)
	e.free()


func _tester_tireur() -> void:
	for id in ["squelette_arbaletrier", "squelette_mage_feu"]:
		await _charger()
		_joueur.global_position = _sol(PLAINE)
		await _images(20)
		var e := _squelette(id, _sol(PLAINE + Vector3(0, 0, 4)))
		var demi_tours := 0
		var changements := 0
		var dernier := 0.0
		var etat: int = e.etat
		var loin := 0.0
		for i in 600:
			var avant := _plat(e.global_position - _joueur.global_position)
			await _images(1)
			loin = _plat(e.global_position - _joueur.global_position)
			var sens := signf(snappedf(loin - avant, 0.005))
			if sens != 0.0:
				if dernier != 0.0 and sens != dernier:
					demi_tours += 1
				dernier = sens
			if e.etat != etat:
				etat = e.etat
				changements += 1
		_verifier(demi_tours == 0 and changements <= 2 and loin >= e.distance_min - 0.2 and loin < e.portee_attaque,
			"%s, joueur à 4 m : finit à %.1f m, %d demi-tour(s), %d changement(s) d'état en 10 s" % [id, loin, demi_tours, changements])
		e.free()
