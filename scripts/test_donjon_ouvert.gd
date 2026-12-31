extends SceneTree
## Le donjon ouvert (carte d'essai) : un vrai joueur entre par la porte, monte
## jusqu'au toit, redescend, et n'est coincé nulle part. Carte de jeu inchangée.
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_donjon_ouvert.gd
## Code de sortie 1 si un test échoue.

const Apparition := preload("res://scripts/apparition.gd")
const Cartes := preload("res://scripts/cartes.gd")
const CoupDonne := preload("res://scripts/coup_donne.gd")
const DEPART := Vector3(83.7, 0, -4.1)   # dans la cour, loin du donjon
## Le trajet, dans le repère du donjon : (x, z). La porte est vers +Z.
const MONTEE := [Vector2(0, 13), Vector2(0, 8), Vector2(0, 4.6), Vector2(4.74, 4.6),
	Vector2(4.74, -4.74), Vector2(-4.74, -4.74), Vector2(-4.74, 4.85), Vector2(-1.0, 4.85)]
const ESTRADE := 13.24
const SOL := 0.96

var _nb := 0
var _echecs := 0
var _joueur: CharacterBody3D
var _donjon: Node3D
var _bras: SpringArm3D
var _journal: Node


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	_nb += 1
	if not condition:
		_echecs += 1
	print(("[OK]    " if condition else "[ECHEC] ") + texte)


func _ouvrir(carte: String, batiment := "Donjon") -> void:
	change_scene_to_file(Cartes.CARTES[carte]["scene"])
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == Cartes.CARTES[carte]["scene"] and i > 10:
			break
	_joueur = current_scene.get_node("Player")
	_donjon = current_scene.get_node("Chateau/" + batiment)
	_bras = _joueur.get_node("CameraPivot/PitchPivot/SpringArm3D")
	root.get_node("Joueur").personnage.invulnerable = true
	for i in 10:
		await physics_frame


## Branche le vrai journal de partie : ses lignes se relisent avec _lignes().
func _ouvrir_le_journal() -> void:
	_journal = load("res://scripts/debug_log.gd").new()
	_journal.nb_logs_a_conserver = 0  # n'efface aucun ancien fichier
	_journal.verbosite = "minimal"
	root.add_child(_journal)
	root.get_node("Debug")._modules["log"] = _journal


func _lignes(categorie: String) -> Array:
	return Array(FileAccess.get_file_as_string(_journal._chemin_fichier).split("\n", false)).filter(
		func(ligne: String) -> bool: return ligne.contains("[%s] " % categorie))


func _lancer() -> void:
	print("\n-- Carte de jeu : inchangée --")
	await _ouvrir("jeu")
	_verifier(_donjon.get_node_or_null("DonjonOuvert") == null and _donjon.rotation == Vector3.ZERO
		and _donjon.find_children("*", "CollisionShape3D", false, false).all(
			func(f: CollisionShape3D) -> bool: return not f.disabled and f.shape is BoxShape3D),
		"donjon plein, non tourné, collisions d'origine")

	print("\n-- Carte d'essai --")
	# Ici, ils restent dehors. Quand ils entrent : test_ennemis_dans_les_tours.gd.
	Catalogue.choisir_reglages("essai")  # oublie ce qui était forcé
	Catalogue.forcer_systeme("ennemis_dans_les_tours", false)
	await _ouvrir("essai")
	var ouvert: Node3D = _donjon.get_node_or_null("DonjonOuvert")
	_verifier(ouvert != null and ouvert.ouvert, "le donjon est ouvert")
	if ouvert == null:
		quit(1)
		return
	_calmer()
	var vers_l_entree := _donjon.global_basis.z
	_verifier(vers_l_entree.dot(Vector3.LEFT) > 0.99, "la porte regarde l'entrée du château")

	await _tester_porte(ouvert.get_node("PorteBattante"), 3.5)
	await _tester_trajets()
	await _tester_coffre(ouvert)
	_tester_reprise([["salle", _monde(0, SOL, 0)], ["volée", _monde(0, 7.05, -4.74)], ["estrade", _monde(-1, ESTRADE, 4.8)]])
	await _tester_chemins_vers([_monde(0, SOL, 0), _monde(-1, ESTRADE, 4.8)])
	await _tester_ennemi_dehors([["dans la salle", _monde(0, SOL + 0.05, 0)], ["sur la première volée", _monde(4.74, 3.4, 0)]],
		Vector3(0, 0.1, 16), Vector3(0, 0.1, 27))
	# Comme avant, tant que les ennemis n'entrent pas : le squelette rentré se laisse tuer.
	_tester_coups_de_l_abri([["devant le perron", _monde(0, 0.1, 12.5), true], ["dans l'embrasure", _monde(0, SOL + 0.05, 6.0), true],
		["dans la salle", _monde(0, SOL + 0.05, 2.5), true]])
	await _tester_places(7, 0.8, [30.0, 11.8, 4.5])
	await _tester_envol(ouvert.get_node("Haut/Tremplin"), _monde(-1.5, ESTRADE + 0.05, 4.8))
	_finir()


# Rien ne doit attaquer ni pousser le joueur pendant les mesures.
func _calmer() -> void:
	for noeud: String in ["BulleEnnemis", "Vagues"]:
		current_scene.get_node(noeud).process_mode = Node.PROCESS_MODE_DISABLED
	current_scene.get_node("Essais/EvenementManche").process_mode = Node.PROCESS_MODE_DISABLED
	current_scene.get_node("Essais/DragonVolant").process_mode = Node.PROCESS_MODE_DISABLED
	for ennemi in get_nodes_in_group("ennemis"):
		ennemi.process_mode = Node.PROCESS_MODE_DISABLED


func _finir() -> void:
	print("\n=== %d vérifications, %d échec(s) ===" % [_nb, _echecs])
	quit(1 if _echecs > 0 else 0)


## F ouvre et referme ; fermée, on ne passe pas ; sur le seuil, elle écarte le héros.
func _tester_porte(porte: Node3D, devant: float) -> void:
	print("\n-- La porte --")
	var dehors: Vector3 = porte.global_transform * Vector3(0, 0.05, 2.0)
	var essai := func(texte: String, passe: bool) -> void:
		_poser(dehors)
		_joueur.cap = porte.global_rotation.y + PI
		Input.action_press("avancer")
		for i in 45:
			await physics_frame
		Input.action_release("avancer")
		var z: float = porte.to_local(_joueur.global_position).z
		_verifier((z < -1.0) == passe, "%s (à %.1f m du seuil)" % [texte, z])
	if porte.ouverte:
		_poser(dehors)
		await _appuyer_f(porte)
	_verifier(not porte.ouverte, "la porte est fermée")
	await essai.call("fermée, on ne passe pas", false)
	_poser(dehors)
	for i in 3:
		await process_frame
	_verifier(porte.get_node("Invite").visible, "devant : « %s »" % porte.get_node("Invite").text)
	await _appuyer_f(porte)
	_verifier(porte.ouverte, "F l'ouvre")
	await essai.call("ouverte, on passe", true)
	_poser(porte.global_transform * Vector3(0, 0.05, 0))
	await _appuyer_f(porte)
	_verifier(not porte.ouverte and absf(porte.to_local(_joueur.global_position).z) > 0.4, "sur le seuil, elle l'écarte et se referme")
	await _appuyer_f(porte)
	_poser(porte.global_transform * Vector3(0, 0.05, -devant + 1.0))
	await _appuyer_f(porte)
	_verifier(not porte.ouverte, "F la referme de l'intérieur")
	await _appuyer_f(porte)
	_poser(porte.global_transform * Vector3(0, 0.1, 6))
	await _appuyer_f(porte)
	_verifier(porte.ouverte, "de loin, F ne fait rien")


func _appuyer_f(porte: Node3D) -> void:
	for i in 3:
		await physics_frame
	for appui: bool in [true, false]:
		var touche := InputEventKey.new()
		touche.physical_keycode = KEY_F
		touche.keycode = KEY_F
		touche.pressed = appui
		root.push_input(touche)
	for i in int(porte.duree * 60.0) + 15:
		await physics_frame


func _monde(x: float, y: float, z: float) -> Vector3:
	return _donjon.global_transform * Vector3(x, y, z)


func _local() -> Vector3:
	return _donjon.global_transform.affine_inverse() * _joueur.global_position


func _poser(ou: Vector3) -> void:
	_joueur.global_position = ou
	_joueur.velocity = Vector3.ZERO
	_joueur.reset_physics_interpolation()


## Touche « avancer » tenue, le cap vers chaque point du trajet ; la caméra revient
## seule derrière le héros. [param souris] : il tourne avec elle, comme avec le
## clic droit, et n'avance qu'une fois tourné.
func _suivre(points: Array, souris := false) -> Dictionary:
	var lu := {"arrive": true, "en_l_air": 0, "images": 0, "bras": [], "sorties": 0, "blocage": 0}
	var camera: Camera3D = _bras.get_node("Camera3D")
	Input.action_press("avancer")
	for point: Vector2 in points:
		var but := _monde(point.x, 0, point.y)
		var immobile := 0
		while true:
			var ecart := (but - _joueur.global_position) * Vector3(1, 0, 1)
			if ecart.length() < 0.35:
				break
			var cap := atan2(ecart.x, ecart.z)
			if souris:
				var reste := angle_difference(_joueur.cap, cap)
				_joueur.get_node("CameraPivot").tourner(clampf(reste, -0.083, 0.083), 0.0, true)
				if absf(reste) < 0.4:
					Input.action_press("avancer")
				else:
					Input.action_release("avancer")
			else:
				_joueur.cap = cap
			var avant := _joueur.global_position
			await physics_frame
			lu["images"] += 1
			if not _joueur.is_on_floor():
				lu["en_l_air"] += 1
			immobile = immobile + 1 if (_joueur.global_position - avant).length() < 0.02 else 0
			lu["blocage"] = maxi(lu["blocage"], immobile)
			var ici := _local()
			if _dedans(ici):
				lu["bras"].append(_bras.get_hit_length())
				if lu["bras"].min() == lu["bras"][-1]:
					lu["serre"] = ici.snappedf(0.1)
				var vue := _donjon.global_transform.affine_inverse() * camera.global_position
				var tete := _donjon.global_transform.affine_inverse() * _bras.global_position
				if _derriere_un_mur(tete, vue):
					lu["sorties"] += 1
					print("  caméra derrière un mur en ", vue, ", héros en ", ici)
			if immobile > 60:
				lu["arrive"] = false
				print("  bloqué en ", _local(), " vers ", point)
				for k in _joueur.get_slide_collision_count():
					print("    contre ", _joueur.get_slide_collision(k).get_collider_shape().name)
				Input.action_release("avancer")
				return lu
	Input.action_release("avancer")
	return lu


## Là où la caméra est mesurée (repère du bâtiment).
func _dedans(ici: Vector3) -> bool:
	return absf(ici.x) < 5.5 and absf(ici.z) < 5.5 and ici.y > 0.5 and ici.y < 10.0


func _derriere_un_mur(tete: Vector3, vue: Vector3) -> bool:
	return vue.y < 11.8 and (absf(vue.x) > 5.89 or absf(vue.z) > 5.89) and not _par_la_porte(tete, vue)


## Dehors, la caméra peut encore voir le héros par la porte ouverte, même en
## biais : la ligne de vue passe dans l'ouverture, côté salle et côté façade.
func _par_la_porte(tete: Vector3, vue: Vector3) -> bool:
	if tete.z >= 5.89:
		return true
	for z: float in [5.89, 6.4]:
		if vue.z > z:
			var passage := tete.lerp(vue, (z - tete.z) / (vue.z - tete.z))
			if absf(passage.x) > 1.47 or passage.y > 5.0:
				return false
	return vue.z > 5.89


func _tester_trajets() -> void:
	print("\n-- Monter et redescendre --")
	_poser(DEPART + Vector3.UP * 0.1)
	for i in 10:
		await physics_frame
	var lu := await _suivre(MONTEE)
	_verifier(lu["arrive"] and absf(_local().y - ESTRADE) < 0.15,
		"de la cour à l'estrade en %.1f s, hauteur %.2f m, arrêt le plus long %d image(s)" % [
		lu["images"] / 60.0, _local().y, lu["blocage"]])
	_noter_camera("en montant", lu)
	_poser(_monde(0, 0.1, 13))
	_joueur.cap = _donjon.global_rotation.y + PI
	_joueur.get_node("CameraPivot").rotation.y = _joueur.cap + PI
	lu = await _suivre(MONTEE, true)
	_verifier(lu["arrive"] and absf(_local().y - ESTRADE) < 0.15, "même montée en tournant à la souris")
	_noter_camera("à la souris", lu)
	var retour := MONTEE.duplicate()
	retour.reverse()
	lu = await _suivre(retour)
	_verifier(lu["arrive"] and _joueur.global_position.y < 0.3, "de l'estrade à la cour en %.1f s" % (lu["images"] / 60.0))
	_verifier(lu["en_l_air"] <= 6, "il garde les pieds sur les marches (%d image(s) en l'air sur %d)" % [lu["en_l_air"], lu["images"]])
	_noter_camera("en descendant", lu)
	# En marchant aussi (Maj).
	_poser(_monde(4.74, SOL + 0.05, 4.4))
	Input.action_press("marcher")
	lu = await _suivre([Vector2(4.74, -4.5)])
	Input.action_release("marcher")
	_verifier(lu["arrive"], "la première volée se monte aussi en marchant")


func _noter_camera(quand: String, lu: Dictionary) -> void:
	var bras: Array = lu["bras"]
	var moyenne: float = bras.reduce(func(a: float, b: float) -> float: return a + b, 0.0) / maxi(1, bras.size())
	var pres := bras.filter(func(b: float) -> bool: return b < 2.0).size() * 100.0 / maxi(1, bras.size())
	_verifier(bras.size() > 60 and moyenne > 3.0 and pres < 30.0 and lu["sorties"] == 0,
		"caméra %s : %.1f m en moyenne, %.1f au plus près (en %s), à moins de 2 m %.0f %% du temps, hors des murs %d fois" % [
		quand, moyenne, bras.min(), lu["serre"], pres, lu["sorties"]])


## La place du coffre personnel : dégagée, visible de la porte, on y va tout droit.
func _tester_coffre(ouvert: Node3D) -> void:
	print("\n-- Place du coffre personnel --")
	var place: Node3D = ouvert.get_node_or_null("PlaceCoffrePersonnel")
	_verifier(place != null, "le repère PlaceCoffrePersonnel existe")
	var espace := _joueur.get_world_3d().direct_space_state
	var boite := BoxShape3D.new()
	boite.size = Vector3(2.4, 2.0, 1.6)   # un coffre KayKit et un peu d'air
	var requete := PhysicsShapeQueryParameters3D.new()
	requete.shape = boite
	requete.collision_mask = 5
	requete.transform = place.global_transform.translated_local(Vector3.UP * 1.1)
	var gene := espace.intersect_shape(requete).filter(func(t: Dictionary) -> bool:
		return not place.is_ancestor_of(t["collider"]) and t["collider"].name != "CoffrePersonnel")
	_verifier(gene.is_empty(), "la place est libre %s" % [gene])
	_verifier(place.global_basis.z.normalized().dot(_donjon.global_basis.z.normalized()) > 0.99, "il regarde la porte")
	var coffre: Node3D = current_scene.get_node("Essais/CoffrePersonnel")
	_verifier(coffre.global_position.distance_to(place.global_position) < 0.1
		and coffre.global_basis.z.dot(place.global_basis.z) > 0.99, "le coffre est posé là, tourné vers la porte (%s)" % coffre.global_position)
	var vue := PhysicsRayQueryParameters3D.create(_monde(0, 2.4, 9.0), place.global_position + Vector3.UP * 0.8 + _donjon.global_basis.z, 5)
	_verifier(espace.intersect_ray(vue).is_empty(), "on le voit du perron")
	_poser(_monde(0, 0.1, 12.0))
	var lu := await _suivre([Vector2(0, 8), Vector2(0, -2.6)])
	for i in 30:
		await physics_frame
	_verifier(lu["arrive"] and _bras.get_hit_length() > 4.0,
		"on y va tout droit depuis la cour, caméra à %.1f m devant lui" % _bras.get_hit_length())


## Une partie enregistrée dedans se reprend au même endroit.
func _tester_reprise(lieux: Array) -> void:
	print("\n-- Reprise de partie --")
	for lieu: Array in lieux:
		_verifier(root.get_node("Sauvegarde").position_valide(_joueur, lieu[1] + Vector3.UP * 0.02), "position gardée : %s" % lieu[0])


func _tester_chemins_vers(buts: Array) -> void:
	print("\n-- Ennemis --")
	var navigation: Node = current_scene.get_node("NavigationEnnemis")
	var debut := Time.get_ticks_msec()
	while not navigation.est_prete() and Time.get_ticks_msec() - debut < 60000:
		await process_frame
	var cour := Vector3(85, 0, -24)
	var chemin: PackedVector3Array = navigation.chemin(Vector3(45, 0, -10), cour)
	_verifier(not chemin.is_empty() and chemin[-1].distance_to(cour) < 1.5, "la cour reste accessible")
	for but: Vector3 in buts:
		chemin = navigation.chemin(Vector3(80, 0, 0), but)
		var fin := _donjon.global_transform.affine_inverse() * chemin[-1]
		# En bas, dehors : sur le perron, la carte des chemins passe un peu au-dessus des marches.
		_verifier(not _dedans(fin) and fin.y < 2.5, "les ennemis n'entrent pas (chemin arrêté en %s)" % fin.snappedf(0.1))


## Le joueur s'abrite dedans : le squelette rentre à son poste au lieu
## de courir contre le mur. Il revient dès que le joueur ressort.
func _tester_ennemi_dehors(lieux: Array, depart: Vector3, poste: Vector3) -> void:
	# Un ennemi à lui : ceux de la carte ne sont là que près du héros, et dorment parfois sous terre.
	var e: CharacterBody3D = Apparition.creer("squelette_guerrier")
	e.set_meta("poste_bulle", true)  # pas de réapparition (ennemi.gd)
	e.position = _donjon.global_transform * poste
	current_scene.get_node("Ennemis").add_child(e)
	e.poste = _donjon.global_transform * poste
	e.global_position = _donjon.global_transform * depart
	e.process_mode = Node.PROCESS_MODE_INHERIT
	for lieu: Array in lieux:
		_poser(lieu[1])
		e._changer_etat(e.Etat.POURSUITE)
		var entre := false
		for i in 480:
			await physics_frame
			entre = entre or _dedans(_donjon.global_transform.affine_inverse() * e.global_position)
		var du_poste: float = ((e.global_position - e.poste) * Vector3(1, 0, 1)).length()
		_verifier(not entre and du_poste < 2.0, "joueur %s : le squelette rentre chez lui (à %.1f m du poste, entré : %s)" % [lieu[0], du_poste, entre])
	_poser(_donjon.global_transform * (poste + (depart - poste).normalized() * 9.0))
	for i in 120:
		await physics_frame
	_verifier(e.etat == e.Etat.POURSUITE or e.etat == e.Etat.ATTAQUE, "joueur ressorti : il l'attaque de nouveau")
	e.process_mode = Node.PROCESS_MODE_DISABLED
	e.global_position = _monde(0, 0.1, 40)


## Le héros frappe un squelette de chaque lieu [nom, point du monde, le coup compte].
func _tester_coups_de_l_abri(lieux: Array) -> void:
	print("\n-- Frapper d'un abri --")
	var e: CharacterBody3D = load("res://scenes/ennemi.tscn").instantiate()
	e.position = _monde(0, 0.1, 17)
	current_scene.add_child(e)
	e.set_physics_process(false)
	var raisons: Array[String] = []
	var noter := func(_cible: Node3D, _sort: String, _voulu: int, _pris: int, evite: String, _critique: bool) -> void: raisons.append(evite)
	root.get_node("Joueur").coup_donne.connect(noter)
	for lieu: Array in lieux:
		_poser(lieu[1])
		var avant: int = e.personnage.obtenir_pv()
		CoupDonne.porter(e, 10, false)  # jamais critique
		var perdus: int = avant - e.personnage.obtenir_pv()
		_verifier(perdus == (10 if lieu[2] else 0) and raisons[-1] == ("" if lieu[2] else CoupDonne.INTOUCHABLE),
			"%s : un coup de 10 lui retire %d, raison « %s »" % [lieu[0], perdus, raisons[-1]])
	root.get_node("Joueur").coup_donne.disconnect(noter)
	e.queue_free()


## De partout dans la salle et sur le toit, une des huit directions fait avancer
## d'un mètre (en sautant s'il le faut).
func _tester_places(n: int, pas: float, hauteurs: Array, centre := Vector2.ZERO) -> void:
	print("\n-- Coincé nulle part --")
	var espace := _joueur.get_world_3d().direct_space_state
	var places: Array[Vector3] = []
	for i in range(-n, n + 1):
		for j in range(-n, n + 1):
			for haut: float in hauteurs:
				var x := i * pas + centre.x
				var z := j * pas + centre.y
				var rayon := PhysicsRayQueryParameters3D.create(_monde(x, haut, z), _monde(x, 0.2, z), 5, [_joueur.get_rid()])
				var touche := espace.intersect_ray(rayon)
				if touche.is_empty() or touche["normal"].y < 0.8:
					continue
				var p: Vector3 = touche["position"] + Vector3.UP * 0.05
				if root.get_node("Sauvegarde").position_valide(_joueur, p) and not places.has(p):
					places.append(p)
	var coinces: Array = []
	for k in range(0, places.size(), 2):
		var sorti := false
		for saute: bool in [false, true]:
			for d in 8:
				_poser(places[k])
				_joueur.cap = d * TAU / 8.0
				Input.action_press("avancer")
				for f in 24:
					if saute and f == 3:
						Input.action_press("sauter")
					await physics_frame
				Input.action_release("sauter")
				Input.action_release("avancer")
				if _joueur.get_node("VolPlane").actif() or ((_joueur.global_position - places[k]) * Vector3(1, 0, 1)).length() >= 1.0:
					sorti = true
					break
			if sorti:
				break
		if _joueur.get_node("VolPlane").actif():
			_joueur.get_node("VolPlane").arreter()
		if not sorti:
			coinces.append(_donjon.global_transform.affine_inverse() * places[k])
	_verifier(places.size() > 100 and coinces.is_empty(), "%d places essayées sur %d, coincé : %s" % [places.size() / 2, places.size(), coinces])


func _tester_envol(tremplin: Node3D, arrivee: Vector3) -> void:
	print("\n-- Tremplin du toit --")
	_verifier(not tremplin.is_in_group("tremplin"), "le dragon ne le prend pas pour celui des îles")
	_poser(arrivee + Vector3.UP * 0.05)
	_joueur.cap = _donjon.global_rotation.y
	for i in 20:
		await physics_frame
	_verifier(not _joueur.get_node("VolPlane").actif(), "on arrive en haut sans tomber dedans")
	_poser(tremplin.global_position + Vector3.UP * 0.2)
	_joueur.cap = _donjon.global_rotation.y   # vers l'entrée du château
	var plus_haut := 0.0
	var depart := _joueur.global_position
	for i in 1500:
		await physics_frame
		plus_haut = maxf(plus_haut, _joueur.global_position.y)
		if i > 60 and not _joueur.get_node("VolPlane").actif():
			break
	var distance := ((_joueur.global_position - depart) * Vector3(1, 0, 1)).length()
	_verifier(plus_haut > 24.0 and distance > 60.0, "il lance jusqu'à %.1f m de haut, on plane sur %.0f m" % [plus_haut, distance])
