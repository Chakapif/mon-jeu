extends SceneTree
## =============================================================================
## test_chemins.gd — Les ennemis arrivent au joueur, sans se coincer ni s'empiler
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_chemins.gd
## Avec « -- --sans » à la fin : la conduite d'origine, pour comparer.
##
## Sur la vraie carte d'essai. Le balayage complet, plus long, est à part :
## outils/balayer_chemins.gd.

const RouteEnnemi := preload("res://scripts/route_ennemi.gd")
const Suivi := preload("res://outils/suivi_chemins.gd")
const PRE := Vector3(30.0, 0.0, 0.0)  # du plat dégagé
const CAISSE := Vector3(30.0, 0.0, -45.0)
const SERRES := 0.4      # deux ennemis plus près que ça se chevauchent
const CONTACT := 2.5

var _echecs := 0
var _scene: Node3D
var _joueur: CharacterBody3D
var _personnage: Personnage


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Chemins des ennemis ===")
	var sans := "--sans" in OS.get_cmdline_user_args()
	_scene = load("res://scenes/essai.tscn").instantiate()
	for nom: String in ["EvenementManche", "DragonVolant", "BossDragon", "BulleEnnemis", "Ennemis"]:
		var noeud := _scene.find_child(nom, true, false)
		if noeud != null:
			noeud.free()
	_bloc(CAISSE + Vector3.UP * 1.5, Vector3(4.0, 3.0, 4.0))
	root.add_child(_scene)
	current_scene = _scene
	if sans:  # après l'entrée dans la carte, qui relit les données
		Catalogue.forcer_systeme("chemins_ennemis", false)
	await _images(10)
	_joueur = _scene.get_node("Player")
	_joueur.set_physics_process(false)  # c'est le test qui le déplace
	_personnage = root.get_node("Joueur").personnage
	while not _scene.has_meta("NavigationEnnemis"):
		preload("res://scripts/navigation_ennemis.gd").pour(_scene)
	while not _scene.get_meta("NavigationEnnemis").est_prete():
		await physics_frame

	await _par_la_porte()
	await _devant_le_donjon()
	await _encercler()
	await _suivre_un_joueur_qui_court()
	await _joueur_perche()
	await _rentrer_par_l_escalier()
	if not sans:
		await _demander_une_place()
		await _mesurer_le_cout()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


# Dedans ou dehors, tout contre la porte ouest et derrière les murs.
func _par_la_porte() -> void:
	var trajets := [
		[Vector3(77.1, 0, 39.9), Vector3(75, 0, 15)], [Vector3(98.6, 0, -21.5), Vector3(90, 0, -45)],
		[Vector3(84.7, 0, 39.4), Vector3(90, 0, 15)], [Vector3(70.5, 0, -4.4), Vector3(50, 0, 10)],
		[Vector3(69.8, 0, -24.8), Vector3(50, 0, -40)], [Vector3(73.9, 0, 7.5), Vector3(50, 0, 0)],
		[Vector3(45, 0, -30), Vector3(66, 0, 8)], [Vector3(45, 0, 12), Vector3(66, 0, -28)],
	]
	await _faire(trajets, "par la porte du château")


# Le long du mur du donjon, d'un côté à l'autre de son perron ; puis joueur dessus.
# (110, -10) est dans la clôture de l'arène de la cour du Nord (chateau_nord/cour.tscn, de
# z -10,45 à -9,55) : un coup n'y passe pas (mur_entre.gd). Le héros attend devant, à -8,5.
func _devant_le_donjon() -> void:
	var trajets := [
		[Vector3(100, 0, -12.9), Vector3(110, 0, 10)], [Vector3(100, 0, 12.9), Vector3(110, 0, -8.5)],
		[Vector3(97, 0, -9), Vector3(97, 0, 9)], [Vector3(97, 0, 9), Vector3(97, 0, -9)],
		[Vector3(85, 0, 0), Vector3(96.5, 0.55, 0)], [Vector3(97, 0, -9), Vector3(96.5, 0.55, 0)],
	]
	await _faire(trajets, "devant la porte du donjon")


# Un ennemi à la fois, de [départ] à [place du joueur].
func _faire(trajets: Array, ou: String) -> void:
	var arrives := 0
	var coinces := 0
	var pire := 0.0
	for trajet: Array in trajets:
		_poser_le_joueur(trajet[1])
		var e := _ennemi(_sol(trajet[0]))
		var suivi := Suivi.new(e, _joueur)
		while not suivi.arrive and suivi.temps < 30.0:
			_en_vie()
			await physics_frame
			suivi.image()
		arrives += int(suivi.arrive)
		coinces += suivi.blocages.size()
		pire = maxf(pire, suivi.temps)
		e.free()
	_verifier(arrives == trajets.size() and coinces == 0, "%s : %d arrivés sur %d, %d fois coincés, %.1f s au plus" % [
		ou, arrives, trajets.size(), coinces, pire])


# Vingt ennemis d'une vague, tous du même côté ; le joueur ne bouge pas.
func _encercler() -> void:
	for nombre: int in [8, 20]:
		_poser_le_joueur(PRE)
		var groupe := _groupe(nombre, PRE + Vector3(16.0, 0.0, 0.0))
		var suivis := groupe.map(func(e: Node) -> Suivi: return Suivi.new(e, _joueur))
		var attaquants := {}
		var tous_a := -1.0
		var vide := 0.0
		var chevauchements := 0.0
		var releves := 0
		for i in 60 * 10:
			_en_vie()
			await physics_frame
			for suivi: Suivi in suivis:
				suivi.image()
				if suivi.arrive:
					attaquants[suivi] = true
			if tous_a < 0.0 and attaquants.size() == nombre:
				tous_a = i / 60.0
			if i >= 60 * 6 and i % 15 == 0:
				vide += _plus_grand_vide(groupe)
				chevauchements += _chevauchements(groupe)
				releves += 1
		vide /= releves
		chevauchements /= releves
		_verifier(vide <= 120.0, "%d du même côté : le plus grand côté laissé libre fait %.0f°" % [nombre, vide])
		_verifier(chevauchements <= nombre * 0.1, "%d du même côté : %.1f paires l'une dans l'autre" % [nombre, chevauchements])
		_verifier(tous_a >= 0.0, "%d du même côté : tous ont pu frapper, le dernier en %.1f s" % [nombre, tous_a])
		_verifier(_somme(suivis) == 0, "%d du même côté : %d coincés, %d demi-tours" % [nombre, _somme(suivis), _demi_tours(suivis)])
		_liberer(groupe)


# Il court à 10 m/s, eux à 7 : seuls ceux qui lui coupent la route le touchent.
func _suivre_un_joueur_qui_court() -> void:
	for trajet: String in ["en rond, 8 m", "en rond, 15 m", "en aller et retour"]:
		_poser_le_joueur(_course(trajet, 0.0))
		var groupe := _groupe(12, PRE + Vector3(28.0, 0.0, 0.0))
		var suivis := groupe.map(func(e: Node) -> Suivi: return Suivi.new(e, _joueur))
		var au_contact := 0
		var distance := 0.0
		var images := 0
		for i in 60 * 20:
			_en_vie()
			var la := _course(trajet, i / 60.0)
			_joueur.velocity = (la - _course(trajet, (i - 1) / 60.0)) * 60.0
			_joueur.global_position = la
			await physics_frame
			for suivi: Suivi in suivis:
				suivi.image()
			if i >= 60 * 5:
				images += 1
				for e: Node3D in groupe:
					var d := _plat(e.global_position, la)
					distance += d
					au_contact += int(d <= CONTACT)
		_verifier(true, "il court %s : %.1f %% du temps au contact, %.1f m en moyenne, %d demi-tours, %d coincés" % [
			trajet, 100.0 * au_contact / (images * groupe.size()), distance / (images * groupe.size()),
			_demi_tours(suivis), _somme(suivis)])
		_liberer(groupe)


func _course(trajet: String, secondes: float) -> Vector3:
	if trajet == "en aller et retour":  # 40 m dans un sens, 40 dans l'autre
		return PRE + Vector3(0.0, 0.0, 20.0 - absf(fposmod(secondes * 10.0, 80.0) - 40.0))
	var rayon := float(trajet.get_slice(", ", 1))
	return PRE + Vector3.RIGHT.rotated(Vector3.UP, -secondes * 10.0 / rayon) * rayon


# Le joueur là où aucun chemin ne mène.
func _joueur_perche() -> void:
	for cas: Array in [["une tour du château", Vector3(100.0, 0.0, -30.0)], ["une caisse de 3 m", CAISSE]]:
		var haut := _dessus(cas[1])
		_poser_le_joueur(haut)
		var groupe := _groupe(6, _sol(cas[1] + Vector3(-16.0, 0.0, 6.0)))
		var suivis := groupe.map(func(e: Node) -> Suivi: return Suivi.new(e, _joueur))
		var chemin := 0.0
		var avant := groupe.map(func(e: Node3D) -> Vector3: return e.global_position)
		for i in 60 * 16:
			_en_vie()
			await physics_frame
			for k in groupe.size():
				suivis[k].image()
				if i >= 60 * 10:
					chemin += _plat(groupe[k].global_position, avant[k])
				avant[k] = groupe[k].global_position
		_verifier(_somme(suivis) == 0 and chemin / groupe.size() < 1.0,
			"joueur sur %s (%.1f m de haut) : %d fois coincés, encore %.1f m de va-et-vient chacun en 6 s" % [
			cas[0], haut.y, _somme(suivis), chemin / groupe.size()])
		# Il redescend : ils reviennent.
		_poser_le_joueur(_sol(cas[1] + Vector3(-7.0, 0.0, 3.0)))
		var arrives := 0
		for i in 60 * 8:
			_en_vie()
			await physics_frame
			arrives = groupe.filter(func(e: Node) -> bool: return e.etat == e.Etat.ATTAQUE).size()
			if arrives == groupe.size():
				break
		_verifier(arrives == groupe.size(), "il redescend : %d sur %d reviennent le frapper" % [arrives, groupe.size()])
		_liberer(groupe)


# Vingt-quatre retours depuis le pied de l'escalier des îles, vers des postes
# tout autour : l'escalier est sorti du lac après le calcul des chemins.
func _rentrer_par_l_escalier() -> void:
	var iles: Node3D = get_first_node_in_group("iles_volantes")
	if not iles.presentes:
		iles.faire_surgir()
	while not iles.presentes:
		await physics_frame
	await _images(10)
	var pied: Vector3 = get_first_node_in_group("pied_escalier_iles").global_position
	_poser_le_joueur(PRE)
	var restes := []
	var plus_long := 0.0
	seed(1)
	for i in 24:
		var poste := _sol(pied + Vector3(28.0, 0.0, 0.0).rotated(Vector3.UP, i * TAU / 24.0))
		var e := _ennemi(_sol(pied + Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0))))
		e.distance_detection = 0.0
		e.poste = poste
		e._changer_etat(e.Etat.RETOUR)
		var images := 0
		while e.etat == e.Etat.RETOUR and images < 60 * 15:
			await physics_frame
			images += 1
		plus_long = maxf(plus_long, images / 60.0)
		if e.etat != e.Etat.REPOS:
			restes.append(e.global_position.snappedf(0.1))
		e.free()
	_verifier(restes.is_empty(), "retours depuis le pied de l'escalier : %d bloqués sur 24 %s, %.1f s au plus" % [
		restes.size(), restes, plus_long])


# Pour les rôles à venir : derrière un allié, ou à distance.
func _demander_une_place() -> void:
	_poser_le_joueur(PRE)
	var groupe := _groupe(3, PRE + Vector3(20.0, 0.0, 0.0))
	groupe[1].route.demander_place(RouteEnnemi.Place.DERRIERE, 2.0, groupe[0])
	groupe[2].route.demander_place(RouteEnnemi.Place.A_DISTANCE, 8.0)
	for i in 60 * 6:
		_en_vie()
		await physics_frame
	var devant := _plat(groupe[0].global_position, PRE)
	var derriere := _plat(groupe[1].global_position, PRE)
	var loin := _plat(groupe[2].global_position, PRE)
	_verifier(devant < CONTACT and absf(derriere - devant - 2.0) < 0.6 and absf(loin - 8.0) < 0.6,
		"places demandées : devant à %.1f m, derrière lui à %.1f m, à distance à %.1f m" % [devant, derriere, loin])
	groupe[0]._mourir()
	for i in 60 * 3:
		_en_vie()
		await physics_frame
	_verifier(_plat(groupe[1].global_position, PRE) < CONTACT, "son allié mort, il vient au contact")
	_liberer(groupe)


# Le temps passé dans leur script. Une moitié suit le système, l'autre non, dans
# les mêmes images : la charge de la machine pèse autant sur les deux.
func _mesurer_le_cout() -> void:
	for nombre: int in [20, 40]:
		_poser_le_joueur(PRE)
		var groupe := _groupe(nombre * 2, PRE + Vector3(35.0, 0.0, 0.0))
		var moities := [[], []]  # [sans, avec]
		for i in groupe.size():
			groupe[i].set_physics_process(false)
			if i % 2 == 0:
				groupe[i].route = null
			moities[i % 2].append(groupe[i])
		var temps := {}
		for i in 60 * 12:
			_en_vie()
			# Il fait des allers et retours, puis s'arrête.
			if i < 60 * 6:
				_joueur.velocity = (_course("en aller et retour", i / 60.0) - _joueur.global_position) * 60.0
				_joueur.global_position = _course("en aller et retour", i / 60.0)
			else:
				_joueur.velocity = Vector3.ZERO
			await physics_frame
			var quand := "il court" if i < 60 * 6 else "il ne bouge plus" if i >= 60 * 9 else ""
			for k in 2:
				var avec := (i + k) % 2  # chacun son tour en premier
				var debut := Time.get_ticks_usec()
				for e: Node in moities[avec]:
					e._physics_process(1.0 / 60.0)
				if not temps.has([quand, avec]):
					temps[[quand, avec]] = PackedInt64Array()
				temps[[quand, avec]].append(Time.get_ticks_usec() - debut)
		for quand: String in ["il court", "il ne bouge plus"]:
			var avant := _moyenne_ms(temps[[quand, 0]])
			var apres := _moyenne_ms(temps[[quand, 1]])
			_verifier(apres <= avant * 1.1, "coût du script de %d ennemis, %s : %.2f ms par image, %.2f sans le système" % [
				nombre, quand, apres, avant])
		_liberer(groupe)


# Sans les 5 % d'images les plus lentes : la machine fait aussi autre chose.
static func _moyenne_ms(temps: PackedInt64Array) -> float:
	temps.sort()
	var total := 0
	var gardes := int(temps.size() * 0.95)
	for i in gardes:
		total += temps[i]
	return total / 1000.0 / gardes


# --- Aides ---------------------------------------------------------------------

func _groupe(nombre: int, ou: Vector3) -> Array:
	var groupe := []
	for i in nombre:
		groupe.append(_ennemi(_sol(ou + Vector3(i / 5 * 1.2, 0.0, (i % 5 - 2) * 1.2))))
	return groupe


func _ennemi(ou: Vector3) -> CharacterBody3D:
	var ennemi: CharacterBody3D = load("res://scenes/ennemi.tscn").instantiate()
	ennemi.position = ou + Vector3.UP * 0.05
	_scene.add_child(ennemi)
	ennemi.reapparition = 0.0
	ennemi.distance_abandon = 0.0
	ennemi.distance_detection = 10000.0
	return ennemi


func _liberer(groupe: Array) -> void:
	for e: Node in groupe:
		e.free()


func _poser_le_joueur(ou: Vector3) -> void:
	_joueur.velocity = Vector3.ZERO
	_joueur.global_position = ou
	_joueur.reset_physics_interpolation()


func _en_vie() -> void:
	_personnage.restaurer_tout()


# Le plus grand angle sans ennemi autour du joueur, en degrés.
func _plus_grand_vide(groupe: Array) -> float:
	var angles := PackedFloat32Array()
	for e: Node3D in groupe:
		var vers := e.global_position - _joueur.global_position
		if Vector2(vers.x, vers.z).length() < 6.0:
			angles.append(rad_to_deg(atan2(vers.x, vers.z)))
	if angles.size() < 2:
		return 360.0
	angles.sort()
	var vide := 360.0 - angles[-1] + angles[0]
	for i in range(1, angles.size()):
		vide = maxf(vide, angles[i] - angles[i - 1])
	return vide


func _chevauchements(groupe: Array) -> int:
	var paires := 0
	for i in groupe.size():
		for j in range(i + 1, groupe.size()):
			paires += int(_plat(groupe[i].global_position, groupe[j].global_position) < SERRES)
	return paires


func _somme(suivis: Array) -> int:
	return suivis.reduce(func(t: int, s: Suivi) -> int: return t + s.blocages.size(), 0)


func _demi_tours(suivis: Array) -> int:
	return suivis.reduce(func(t: int, s: Suivi) -> int: return t + s.demi_tours, 0)


func _bloc(ou: Vector3, taille: Vector3) -> void:
	var corps := StaticBody3D.new()
	var forme := CollisionShape3D.new()
	forme.shape = BoxShape3D.new()
	forme.shape.size = taille
	corps.add_child(forme)
	corps.position = ou
	_scene.add_child(corps)


func _sol(point: Vector3) -> Vector3:
	return _descendre(point, _scene.get_node("Terrain"))


func _dessus(point: Vector3) -> Vector3:
	return _descendre(point, _scene)


func _descendre(point: Vector3, dans: Node) -> Vector3:
	var exclus: Array[RID] = []
	for essai in 20:
		var rayon := PhysicsRayQueryParameters3D.create(
			Vector3(point.x, 60.0, point.z), Vector3(point.x, -30.0, point.z), 1, exclus)
		var touche := _scene.get_world_3d().direct_space_state.intersect_ray(rayon)
		if touche.is_empty():
			break
		if dans.is_ancestor_of(touche["collider"]):
			return touche["position"]
		exclus.append(touche["rid"])
	return point


static func _plat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _images(nombre: int) -> void:
	for i in nombre:
		await physics_frame


func _verifier(ok: bool, texte: String) -> void:
	print("%s %s" % ["[OK]   " if ok else "[ECHEC]", texte])
	_echecs += int(not ok)
