extends SceneTree
## Vérifie les îles volantes (scenes/essais/iles_volantes.tscn) posées sur main.
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_iles.gd
## Code de sortie 1 si un test échoue.

var _scene: Node
var _joueur: CharacterBody3D
var _iles: Node3D
var _pivot: Node3D
var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Tests des îles volantes ===")
	_scene = load("res://scenes/main.tscn").instantiate()
	root.add_child(_scene)
	# Les îles vont dans la carte d'essai : on les pose ici sur la carte de jeu.
	_scene.add_child(load("res://scenes/essais/iles_volantes.tscn").instantiate())
	_joueur = _scene.get_node("Player")
	_iles = _scene.get_node("IlesVolantes")
	_pivot = _joueur.get_node("CameraPivot")
	# Des squelettes qui frappent fausseraient les trajets.
	for nom in ["Ennemis", "BulleEnnemis"]:
		var noeud := _scene.get_node_or_null(nom)
		if noeud != null:
			noeud.process_mode = Node.PROCESS_MODE_DISABLED
	for i in 30:
		await physics_frame

	_tester_hauteurs()
	for vitesse in [5.0, 10.0]:
		await _tester_parcours(vitesse)
	await _tester_chutes()
	await _tester_pique()
	await _tester_lac()
	await _tester_acces()
	await _tester_camera()
	_tester_sommet()
	await _tester_chemins()
	_verifier(Catalogue.reglage("hauteur_abandon") == 0.0, "carte de jeu : réglage hauteur_abandon à 0")
	await _tester_squelette_dessous(0.0)
	await _tester_squelette_dessous(5.0)
	_tester_cascades()
	_compter()
	await _tester_carte_essai()
	await _tester_apparition()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _verifier(ok: bool, texte: String) -> void:
	print("[OK] " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


## Hauteur du terrain seul (tout le reste est ignoré).
func _sol(p: Vector3) -> float:
	var rayon := PhysicsRayQueryParameters3D.create(Vector3(p.x, 200, p.z), Vector3(p.x, -50, p.z), 1)
	var exclus: Array[RID] = []
	for i in 40:
		rayon.exclude = exclus
		var touche := root.world_3d.direct_space_state.intersect_ray(rayon)
		if touche.is_empty():
			break
		if touche.collider == _scene.get_node("Terrain/Sol"):
			return touche.position.y
		exclus.append(touche.rid)
	return 0.0


func _tester_hauteurs() -> void:
	var pire := INF
	for i in _iles.positions.size():
		var c: Vector3 = _iles.centre(i)
		var rayon: float = _iles.positions[i].w
		for k in 8:
			var p := c + Vector3(cos(k * TAU / 8), 0, sin(k * TAU / 8)) * rayon * 0.6
			pire = minf(pire, c.y - minf(rayon * 0.7, 7.0) - _sol(p))
	_verifier(pire >= 7.0, "dessous des îles : au moins %.1f m au-dessus du terrain" % pire)
	var bas: Vector3 = _iles.trajets[0][0]
	_verifier(bas.y < _sol(bas), "le bas de l'escalier s'enfonce dans le sol (%.1f sous %.1f)" % [bas.y, _sol(bas)])
	# Aucun squelette posté sous l'escalier ni à son pied.
	var haut: Vector3 = _iles.trajets[0][2]
	var genants: Array = _scene.get_node("BulleEnnemis").obtenir_postes().filter(func(poste):
		var p: Vector3 = poste["position"]
		return p.x > bas.x - 4.0 and p.x < haut.x and absf(p.z - bas.z) < 8.0)
	_verifier(genants.is_empty(), "aucun squelette sous l'escalier ni à son pied (%d)" % genants.size())
	_verifier(get_nodes_in_group("obstacles_volants").size() == _iles.positions.size()
		and get_nodes_in_group("obstacles_volants").all(func(n): return n.has_meta("rayon") and n.has_meta("sommet")),
		"chaque île est annoncée au dragon (groupe obstacles_volants)")


## Marche (sans sauter) vers un point. Renvoie false si le joueur n'y arrive pas
## ou tombe en route.
func _aller(cible: Vector3, plancher: float) -> bool:
	for image in 1800:
		var ecart := Vector3(cible.x - _joueur.global_position.x, 0, cible.z - _joueur.global_position.z)
		if ecart.length() < 0.6:
			return true
		_joueur.cap = atan2(ecart.x, ecart.z)
		await physics_frame
		if _joueur.global_position.y < plancher - 1.5:
			return false
	return false


func _tester_parcours(vitesse: float) -> void:
	_joueur.vitesse = vitesse
	var depart: Vector3 = _iles.trajets[0][0]
	depart.x -= 3.0
	depart.y = _sol(depart) + 0.1
	_joueur.global_position = depart
	_joueur.velocity = Vector3.ZERO
	var etapes: Array = []  # [point, hauteur sous laquelle on est tombé]
	for t in _iles.trajets.size():
		var points: Array = _iles.trajets[t]
		var bas := minf(points[0].y, points[3].y) if t > 0 else depart.y
		for k in [1, 2, 3]:
			etapes.append([points[k], points[0].y if t > 0 and k == 1 else bas])
		etapes.append([_iles.centre(t), points[3].y])
	Input.action_press("avancer")
	var rate := ""
	var images := Engine.get_physics_frames()
	for k in etapes.size():
		# Au pied de l'escalier, la hauteur monte avec la rampe : pas de seuil.
		if not await _aller(etapes[k][0], etapes[k][1] if k > 3 else -10.0):
			rate = "aller, étape %d, position %s" % [k, _joueur.global_position]
			break
	if rate == "":
		_verifier(absf(_joueur.global_position.y - _iles.centre(_iles.positions.size() - 1).y) < 0.5,
			"à %.0f m/s : sommet atteint en %.0f s sans sauter" % [vitesse, (Engine.get_physics_frames() - images) / 60.0])
		etapes.reverse()
		for k in etapes.size():
			var seuil: float = etapes[k][1] if k < etapes.size() - 4 else -10.0
			if not await _aller(etapes[k][0], minf(seuil, etapes[mini(k + 1, etapes.size() - 1)][1]) if seuil > -10.0 else seuil):
				rate = "retour, étape %d, position %s" % [k, _joueur.global_position]
				break
		if rate == "":
			await _aller(depart, -10.0)
	Input.action_release("avancer")
	_verifier(rate == "" and _joueur.global_position.y < 2.0,
		"à %.0f m/s : toutes les îles visitées à pied, aller et retour %s" % [vitesse, rate])


## Où qu'il tombe, le joueur doit pouvoir repartir.
func _peut_repartir(depart: Vector3) -> bool:
	_joueur.global_position = depart
	_joueur.velocity = Vector3.ZERO
	for i in 360:
		await physics_frame
	if not _joueur.is_on_floor():
		return false
	var pose := _joueur.global_position
	Input.action_press("avancer")
	var ok := false
	for k in 4:
		_joueur.global_position = pose
		_joueur.cap = k * PI / 2.0
		for i in 45:
			await physics_frame
		if Vector2(_joueur.global_position.x - pose.x, _joueur.global_position.z - pose.z).length() > 2.0:
			ok = true
			break
	Input.action_release("avancer")
	return ok


func _tester_chutes() -> void:
	_joueur.vitesse = 5.0
	var coinces: Array = []
	var total := 0
	for i in _iles.positions.size():
		for k in 4:
			var d := Vector3(cos(k * TAU / 4 + 0.3), 0, sin(k * TAU / 4 + 0.3))
			total += 1
			if not await _peut_repartir(_iles.bord(i, d) + d * 1.0 + Vector3.UP):
				coinces.append("île %d côté %d : %s" % [i + 1, k, _joueur.global_position])
	for t in _iles.trajets.size():
		var a: Vector3 = _iles.trajets[t][1]
		var b: Vector3 = _iles.trajets[t][2]
		var cote := (b - a).cross(Vector3.UP).normalized()
		for part in [0.25, 0.6]:
			total += 1
			var p := a.lerp(b, part) + cote * 3.5 + Vector3.UP
			p.y = maxf(p.y, _sol(p) + 0.5)
			if not await _peut_repartir(p):
				coinces.append("trajet %d : %s" % [t, _joueur.global_position])
	_verifier(coinces.is_empty(), "%d chutes : jamais coincé %s" % [total, coinces])


## Le dragon annonce son piqué 5 s à l'avance sur une zone de 6 m de rayon :
## de chaque île et de chaque pont, on doit en sortir à pied sans tomber.
func _tester_pique() -> void:
	_joueur.vitesse = 10.0
	var departs: Array = []  # [départ, point vers lequel on fuit]
	for t in _iles.trajets.size():
		var points: Array = _iles.trajets[t]
		departs.append([points[1].lerp(points[2], 0.5), points[3]])  # milieu du pont
		departs.append([_iles.centre(t), points[2] if t == 0 else points[0]])  # milieu de l'île
	departs.append([_iles.centre(_iles.positions.size() - 1), _iles.trajets[-1][1]])
	departs[1][1] = _iles.trajets[1][2]  # île 1 : par le premier pont
	var bloques: Array = []
	for d in departs:
		_joueur.global_position = d[0] + Vector3.UP * 0.3
		_joueur.velocity = Vector3.ZERO
		for i in 20:
			await physics_frame
		var depart := _joueur.global_position
		var ecart: Vector3 = d[1] - depart
		_joueur.cap = atan2(ecart.x, ecart.z)
		Input.action_press("avancer")
		var sorti := false
		for image in 300:  # 5 secondes
			await physics_frame
			if Vector2(_joueur.global_position.x - depart.x, _joueur.global_position.z - depart.z).length() > 7.0:
				sorti = true
				break
		Input.action_release("avancer")
		if not sorti or _joueur.global_position.y < minf(depart.y, d[1].y) - 1.5:
			bloques.append("%s -> %s" % [depart, _joueur.global_position])
	_verifier(bloques.is_empty(), "piqué du dragon : de %d places on sort de la zone sans tomber %s" % [departs.size(), bloques])


func _tester_lac() -> void:
	var centre := Vector3(100, 0, -105)
	_joueur.global_position = Vector3(centre.x, 5, centre.z)
	_joueur.velocity = Vector3.ZERO
	for i in 120:
		await physics_frame
	var fond := _joueur.global_position.y
	Input.action_press("avancer")
	var sorti := await _aller(centre + Vector3(0, 0, 40), -10.0)
	Input.action_release("avancer")
	_verifier(sorti and _joueur.global_position.y > -0.6,
		"tombé au fond du lac (%.1f m), le joueur en ressort à pied (%.1f m)" % [fond, _joueur.global_position.y])


## Depuis toutes les rives du lac, on rejoint à pied le repère au bas de
## l'escalier, en passant par le côté ouvert (à l'ouest), puis on monte.
func _tester_acces() -> void:
	_joueur.vitesse = 10.0
	var pied: Node3D = get_first_node_in_group("pied_escalier_iles")
	var p := pied.global_position
	_verifier(absf(_sol(p) - p.y) < 0.3, "repère du pied de l'escalier posé au sol (%.1f, sol %.1f)" % [p.y, _sol(p)])
	var espace := root.world_3d.direct_space_state
	var genes := 0
	# Rien à 8 m à la ronde côté ouvert, et la première marche libre.
	for hauteur in [0.3, 1.2]:
		for k in 9:
			var angle := PI / 2.0 + k * PI / 8.0
			var rayon := PhysicsRayQueryParameters3D.create(p + Vector3.UP * hauteur,
				p + Vector3(cos(angle) * 8.0, hauteur, sin(angle) * 8.0), 1)
			genes += int(not espace.intersect_ray(rayon).is_empty())
		for z in [-1.5, 0.0, 1.5]:
			var devant := PhysicsRayQueryParameters3D.create(p + Vector3(0, hauteur + 0.3, z), p + Vector3(3.0, hauteur + 0.3, z), 1)
			genes += int(not espace.intersect_ray(devant).is_empty())
	_verifier(genes == 0, "abords de l'escalier dégagés (%d obstacles)" % genes)

	var rates: Array = []
	var departs := 0
	for degres in range(0, 360, 30):
		var angle := deg_to_rad(degres)
		var rive := Vector3(100.0 + cos(angle) * 37.0, 0, -105.0 + sin(angle) * 32.0)
		if absf(rive.z - p.z) < 6.0 and rive.x < 100.0:
			continue  # sous l'escalier
		departs += 1
		# On longe le lac jusqu'au côté ouest, on s'écarte, puis on arrive de face.
		var cote := -1.0 if sin(angle) < 0.0 else 1.0
		var trajet: Array = []
		var a := degres
		while absi(a - 180) > 30:
			a += (30 if (a < 180) else -30)
			trajet.append(Vector3(100.0 + cos(deg_to_rad(a)) * 37.0, 0, -105.0 + sin(deg_to_rad(a)) * 32.0))
		trajet.append(Vector3(p.x - 1.0, 0, p.z + cote * 9.0))
		trajet.append(p)
		_joueur.global_position = Vector3(rive.x, _sol(rive) + 0.2, rive.z)
		_joueur.velocity = Vector3.ZERO
		Input.action_press("avancer")
		for point: Vector3 in trajet:
			if not await _aller(point, -10.0):
				rates.append("rive %d°, bloqué en %s" % [degres, _joueur.global_position])
				break
		Input.action_release("avancer")
	_verifier(rates.is_empty(), "depuis %d points des rives, on rejoint le pied de l'escalier %s" % [departs, rates])


func _tester_camera() -> void:
	var bras: SpringArm3D = _joueur.get_node("CameraPivot/PitchPivot/SpringArm3D")
	var raccourcis := 0
	for t in range(1, _iles.trajets.size()):
		var p: Vector3 = _iles.trajets[t][1].lerp(_iles.trajets[t][2], 0.5)
		_joueur.global_position = Vector3(p.x, _sol(p) + 0.1, p.z)
		_joueur.velocity = Vector3.ZERO
		for k in 4:
			_pivot.rotation.y = k * PI / 2.0
			for i in 10:
				await physics_frame
			# Sous la forêt ou un mur, le bras peut être court : on ne compte
			# que ce qui vient des îles.
			var camera: Camera3D = bras.get_node("Camera3D")
			if bras.get_hit_length() < bras.spring_length - 0.1 and camera.global_position.y > 6.0:
				raccourcis += 1
	_verifier(raccourcis == 0, "sous les ponts, la caméra ne se colle pas au joueur (%d cas)" % raccourcis)


func _tester_sommet() -> void:
	var repere: Marker3D = _iles.get_node("EmplacementTremplin")
	var espace := root.world_3d.direct_space_state
	var p := repere.global_position
	var genes := 0
	for hauteur in [0.3, 1.0, 2.0, 4.0]:
		for k in 16:
			var rayon := PhysicsRayQueryParameters3D.create(p + Vector3.UP * hauteur,
				p + Vector3.UP * hauteur + Vector3(cos(k * TAU / 16), 0, sin(k * TAU / 16)) * 6.0, 1)
			genes += int(not espace.intersect_ray(rayon).is_empty())
		var devant := PhysicsRayQueryParameters3D.create(p + Vector3.UP * hauteur,
			p + Vector3.UP * hauteur - repere.global_basis.z * 30.0, 1)
		genes += int(not espace.intersect_ray(devant).is_empty())
	var dessus := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 0.5, p + Vector3.UP * 30.0, 1)
	genes += int(not espace.intersect_ray(dessus).is_empty())
	_verifier(genes == 0, "sommet : 6 m dégagés, rien au-dessus ni devant sur 30 m (%d obstacles)" % genes)


## Les squelettes marchent sur une carte à plat : elle ignore les îles.
func _tester_chemins() -> void:
	var navigation: Node = _scene.get_node("NavigationEnnemis")
	for i in 3600:
		if navigation.est_prete():
			break
		await physics_frame
	var bas: Vector3 = _iles.trajets[0][0]
	var chemin: PackedVector3Array = navigation.chemin(Vector3(bas.x - 5, 0, bas.z), _iles.centre(0))
	var haut := 0.0
	for p in chemin:
		haut = maxf(haut, p.y)
	_verifier(not chemin.is_empty() and haut < 6.0,
		"les chemins des squelettes ne montent pas (point le plus haut %.1f m)" % haut)


## Le joueur est sur une île : le squelette arrivé dessous rentre chez lui.
func _tester_squelette_dessous(hauteur: float) -> void:
	var ennemis := _scene.get_node("Ennemis")
	ennemis.process_mode = Node.PROCESS_MODE_INHERIT
	for autre in ennemis.get_children():
		autre.process_mode = Node.PROCESS_MODE_DISABLED
	var e: CharacterBody3D = ennemis.get_child(0)
	e.process_mode = Node.PROCESS_MODE_INHERIT
	e.hauteur_abandon = hauteur
	var dessous: Vector3 = _iles.centre(0)
	_joueur.global_position = dessous + Vector3(-7, 0.1, 0)
	_joueur.velocity = Vector3.ZERO
	# Son poste est à quelques pas : il arrive sous l'île, le joueur dessus.
	e.poste = Vector3(dessous.x - 7.0, _sol(dessous), dessous.z + 25.0)
	e.global_position = Vector3(dessous.x - 7.0, _sol(dessous) + 0.1, dessous.z + 4.0)
	e._changer_etat(e.Etat.POURSUITE)  # il le poursuivait déjà
	for i in 900:
		await physics_frame
	var du_poste := Vector2(e.global_position.x - e.poste.x, e.global_position.z - e.poste.z).length()
	if hauteur > 0.0:
		_verifier(du_poste < 2.0, "réglage %.0f m, joueur perché : le squelette rentre à son poste (%.1f m)" % [hauteur, du_poste])
	else:
		_verifier(du_poste > 15.0, "réglage 0 (carte de jeu) : le squelette reste sous le joueur (%.1f m du poste)" % du_poste)


## La vraie carte d'essai, îles sous "Essais" : on monte l'escalier et on prend
## le tremplin. À faire en dernier : elle remplace la scène des autres tests.
func _tester_carte_essai() -> void:
	_scene.free()
	_scene = load("res://scenes/essai.tscn").instantiate()
	root.add_child(_scene)
	_joueur = _scene.get_node("Player")
	_iles = _scene.get_node("Essais/IlesVolantes")
	_pivot = _joueur.get_node("CameraPivot")
	for nom in ["Ennemis", "BulleEnnemis"]:
		var noeud := _scene.get_node_or_null(nom)
		if noeud != null:
			noeud.process_mode = Node.PROCESS_MODE_DISABLED
	for i in 30:
		await physics_frame
	# Sur cette carte, elles attendent l'évènement, loin sous le sol : on les
	# construit, puis on les met à leur place comme lui.
	_iles.faire_surgir()
	while not _iles.presentes:
		await physics_frame
	var evenement := _scene.find_child("EvenementManche", true, false)
	evenement.set_process(false)
	evenement._presenter("iles", true)
	# On mesure le chemin, pas les combats : sans les gardiens, les ponts sont ouverts.
	var gardiens := get_first_node_in_group("gardiens_iles")
	if gardiens != null:
		gardiens.free()
	for i in 5:
		await physics_frame
	_joueur.vitesse = 10.0
	var pied: Node3D = get_first_node_in_group("pied_escalier_iles")
	_joueur.global_position = pied.global_position + Vector3.UP * 0.2
	_joueur.velocity = Vector3.ZERO
	var etapes: Array = []
	for i in _iles.trajets.size():
		etapes.append_array([_iles.trajets[i][1], _iles.trajets[i][2], _iles.trajets[i][3], _iles.centre(i)])
	Input.action_press("avancer")
	var monte := true
	for point: Vector3 in etapes:
		if not await _aller(point, -10.0):
			monte = false
			break
	var sommet: float = _iles.centre(_iles.positions.size() - 1).y
	_verifier(monte and absf(_joueur.global_position.y - sommet) < 0.5,
		"carte d'essai : sommet atteint à pied (%s)" % _joueur.global_position)
	var repere: Node3D = get_first_node_in_group("emplacement_tremplin")
	var vol: Node = _joueur.get_node("VolPlane")
	await _aller(repere.global_position, -10.0)
	for i in 180:
		if _joueur.global_position.y > sommet + 8.0:
			break
		await physics_frame
	Input.action_release("avancer")
	_verifier(_joueur.global_position.y > sommet + 8.0 and vol.actif(),
		"carte d'essai : le tremplin lance le vol (%.0f m au-dessus du sommet)" % (_joueur.global_position.y - sommet))


## Les îles surgissent pendant la partie, sans figer l'image ni coincer un
## joueur qui se trouve là où l'escalier apparaît.
func _tester_apparition() -> void:
	_scene.free()
	_scene = load("res://scenes/main.tscn").instantiate()
	root.add_child(_scene)
	_joueur = _scene.get_node("Player")
	_pivot = _joueur.get_node("CameraPivot")
	for nom in ["Ennemis", "BulleEnnemis"]:
		_scene.get_node(nom).process_mode = Node.PROCESS_MODE_DISABLED
	_iles = load("res://scenes/essais/iles_volantes.tscn").instantiate()
	_iles.au_chargement = false
	_scene.add_child(_iles)
	for i in 30:
		await physics_frame
	_verifier(_iles.find_children("*", "GeometryInstance3D", true, false).is_empty()
		and get_nodes_in_group("obstacles_volants").is_empty(), "avant l'appel : aucune île")
	var coinces: Array = []
	for x in [62.0, 68.0, 76.0]:
		if x > 62.0:
			_iles.free()
			_iles = load("res://scenes/essais/iles_volantes.tscn").instantiate()
			_iles.au_chargement = false
			_scene.add_child(_iles)
		_joueur.global_position = Vector3(x, _sol(Vector3(x, 0, -104)) + 0.1, -104)
		_joueur.velocity = Vector3.ZERO
		for i in 10:
			await physics_frame
		var pire := 0
		var etapes := 0
		var total := Time.get_ticks_usec()
		var avant := total
		_iles.faire_surgir()
		pire = Time.get_ticks_usec() - avant
		while not _iles.presentes:
			avant = Time.get_ticks_usec()
			await process_frame
			pire = maxi(pire, Time.get_ticks_usec() - avant)
			etapes += 1
		print("apparition : %d images, %.0f ms en tout, image la plus longue %.1f ms" % [
			etapes, (Time.get_ticks_usec() - total) / 1000.0, pire / 1000.0])
		if not await _peut_repartir(_joueur.global_position):
			coinces.append(x)
	_verifier(coinces.is_empty(), "joueur à l'emplacement de l'escalier quand il surgit : jamais coincé %s" % [coinces])
	_verifier(get_nodes_in_group("obstacles_volants").size() == _iles.positions.size(), "après l'appel : toutes les îles sont là")


## Les cascades partent d'une île, tombent dans l'eau, restent à l'écart des
## passages, ne touchent à rien et coûtent peu.
func _tester_cascades() -> void:
	var fautes: Array = []
	for c: Vector4 in _iles.cascades:
		var eau: Array[Vector3] = _iles.Cascades.ruisseau(_iles, c)
		var arrivee: Vector3 = _iles.Cascades.arrivee(_iles, c, _iles.niveau_eau)
		if _sol(arrivee) > _iles.niveau_eau:
			fautes.append("%s n'arrive pas dans l'eau (sol %.1f)" % [c, _sol(arrivee)])
		for trajet: Array in _iles.trajets:
			for entree: Vector3 in [trajet[1], trajet[2]]:
				var proche := Geometry3D.get_closest_point_to_segment(entree, eau[0], eau[1])
				if proche.distance_to(entree) < c.z * 0.5 + 3.0:
					fautes.append("%s gêne un passage (%.1f m)" % [c, proche.distance_to(entree)])
	_verifier(_iles.cascades.size() >= 3 and fautes.is_empty(),
		"%d cascades, dans l'eau et hors des passages %s" % [_iles.cascades.size(), fautes])
	var dessins: Array[Node] = _iles.find_children("Eau", "MeshInstance3D", true, false)
	dessins.append_array(_iles.find_children("Ecume", "MeshInstance3D", true, false))
	var triangles := 0
	var enfants := 0
	for n: MeshInstance3D in dessins:
		triangles += n.mesh.get_faces().size() / 3
		enfants += n.get_child_count()
	var nuee: CPUParticles3D = _iles.get_node_or_null("BrumeCascades")
	_verifier(nuee != null and enfants == 0, "brume posée, aucune collision dans les cascades")
	if nuee != null:
		triangles += nuee.amount * 2
		_verifier(dessins.size() + 1 <= 10 and triangles <= 20000,
			"cascades : %d appels de dessin, %d triangles" % [dessins.size() + 1, triangles])


func _compter() -> void:
	var surfaces := 0
	var triangles := 0
	for n: Node in _iles.find_children("*", "GeometryInstance3D", true, false):
		var mesh: Mesh = n.multimesh.mesh if n is MultiMeshInstance3D else n.mesh
		var fois: int = n.multimesh.instance_count if n is MultiMeshInstance3D else 1
		for s in mesh.get_surface_count():
			surfaces += 1
			var tableaux := mesh.surface_get_arrays(s)
			var indices = tableaux[Mesh.ARRAY_INDEX]
			var n_tri: int = (indices.size() if indices != null and indices.size() > 0 else tableaux[Mesh.ARRAY_VERTEX].size()) / 3
			triangles += n_tri * fois
	print("îles : %d surfaces à dessiner, %d triangles au total" % [surfaces, triangles])
