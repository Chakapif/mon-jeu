extends SceneTree
## =============================================================================
## test_monde_labyrinthe.gd — Les murs bougent, sauf où passe le fil
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_monde_labyrinthe.gd
## Le voyage, cinq cents labyrinthes tirés de suite, de vrais murs qui bougent autour du
## héros, les chemins des ennemis, la mer, puis la traversée à pied jusqu'au portail.
## Une partie seulement : « -- tirages murs fil chemins mer traversee ».

const Cartes := preload("res://scripts/cartes.gd")
const Commandes := preload("res://scripts/commandes_terminal.gd")
const PassageMonde := preload("res://scripts/mondes/passage_monde.gd")

var _echecs := 0
var _heros: CharacterBody3D
var _passage: Node
var _monde: Node3D
var _murs: Node3D
var _lignes: Array[String] = []


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Le labyrinthe ===")
	root.get_node("Debug").ligne_notee.connect(func(ligne: String) -> void: _lignes.append(ligne))
	var demandees := OS.get_cmdline_user_args()
	await _arriver()
	for partie: Array in [["tirages", _tirages], ["murs", _murs_qui_bougent], ["fil", _le_fil], ["chemins", _chemins],
			["mer", _mer], ["traversee", _traversee]]:
		if demandees.is_empty() or partie[0] in demandees:
			await partie[1].call()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _pas(combien: int) -> void:
	for i in combien:
		await physics_frame


func _attendre(condition: Callable, secondes: float) -> bool:
	for i in int(secondes * 60.0):
		if condition.call():
			return true
		await physics_frame
	return condition.call()


func _trace(cherche: String) -> void:
	_verifier(_lignes.any(func(ligne: String) -> bool: return cherche in ligne), "au journal : « %s »" % cherche)


func _placer(ou: Vector2) -> void:
	_heros.global_position = _monde.to_global(Vector3(ou.x, _monde.terrain.hauteur(ou.x, ou.y) + 0.1, ou.y))
	_heros.velocity = Vector3.ZERO
	_heros.reset_physics_interpolation()


func _ici() -> Vector2:
	var p := _monde.to_local(_heros.global_position)
	return Vector2(p.x, p.z)


# Un rayon à hauteur d'homme, en travers du passage.
func _barre(p: RefCounted) -> bool:
	var sens := Vector3(0, 0, 1) if p.travers else Vector3(1, 0, 0)
	var ou := Vector3(p.ou.x, 13.2, p.ou.y)
	var rayon := PhysicsRayQueryParameters3D.create(_monde.to_global(ou - sens * 2.5), _monde.to_global(ou + sens * 2.5), 1)
	rayon.exclude = [_heros.get_rid()]
	return not _heros.get_world_3d().direct_space_state.intersect_ray(rayon).is_empty()


# --- Arriver --------------------------------------------------------------------------

func _arriver() -> void:
	print("-- L'arrivée")
	var chemin: String = Cartes.CARTES["essai"]["scene"]
	change_scene_to_file(chemin)
	while current_scene == null or current_scene.scene_file_path != chemin:
		await process_frame
	await _pas(10)
	_heros = current_scene.get_node("Player")
	_passage = PassageMonde.de(_heros)
	_verifier("En route" in Commandes.executer("/monde labyrinthe"), "/monde labyrinthe répond")
	_verifier(await _attendre(func() -> bool: return _passage.ailleurs() and not _passage._en_route, 20.0), "le voyage se finit")
	_monde = _passage.monde
	_murs = _monde.murs
	_monde._avant = INF  # le test décide quand ça mugit
	root.get_node("Joueur").personnage.invulnerable = true
	await _pas(30)
	_verifier(_heros.is_on_floor() and _monde.to_local(_heros.global_position).y > 20.0, "il est debout sur la terrasse")
	_verifier(_monde.ennemis.size() == _monde._donnees["ennemis"].size(), "les %d ennemis sont là" % _monde.ennemis.size())
	for ennemi: CharacterBody3D in _monde.ennemis:
		ennemi.distance_detection = 0.0
		var ici := _monde.to_local(ennemi.global_position)
		var case: int = _murs.case_de(ici.x, ici.z)
		if ici.y < 11.5 or ici.y > 13.0 or _murs.milieu(case).distance_to(Vector2(ici.x, ici.z)) > 6.4:
			_verifier(false, "un ennemi est mal posé : %s" % ici)
	_verifier(_monde.decor.bustes.size() == 14 and _monde.decor.bustes.filter(func(b: Node) -> bool: return b.vivant).size() == 1, "quatorze visages, un vivant")
	_trace("[monde] arrivé dans « labyrinthe »")


func _entree() -> int:
	return _murs.case_de(0.0, 54.0)


func _sortie() -> int:
	return _murs.case_de(0.0, -54.0)


# --- Les tirages ----------------------------------------------------------------------

# Le fil se promène, les murs sont tirés cinq cents fois : les deux promesses tiennent.
func _tirages() -> void:
	print("-- Cinq cents labyrinthes")
	var avant: Array = _murs.passages.map(func(p: RefCounted) -> bool: return p.ouvert)
	var gelees := {_entree(): true}
	var file: Array[int] = [_entree()]
	var coupes := 0
	var trahis := 0
	var closes := 0
	var changes := 0
	var longueurs := []
	for tour in 500:
		_murs.tirer(gelees)
		for p in _murs.passages:
			if p.futur != p.ouvert:
				changes += 1
				if gelees.has(p.a) or gelees.has(p.b):
					trahis += 1
			p.ouvert = p.futur
		var bassin: int = _murs._salles.find_key("bassin")
		var atteint := {_entree(): true}
		var reste: Array[int] = [_entree()]
		while not reste.is_empty():
			for autre: int in _murs.voisines(reste.pop_back()):
				if not atteint.has(autre):
					atteint[autre] = true
					reste.append(autre)
		if not atteint.has(bassin):
			closes += 1
		if atteint.size() < _murs.large * _murs.long - 1 - (0 if atteint.has(bassin) else 4):
			coupes += 1
		longueurs.append(_murs.trajet(_entree(), _sortie()).size())
		# Le fil avance de quelques cases, et n'en garde que sept.
		for k in 3:
			var choix: Array = _murs.voisines(file[-1])
			file.append(choix[_murs.tirage.randi() % choix.size()])
		gelees.clear()
		for case in file.slice(-7):
			gelees[case] = true
	for i in avant.size():
		_murs.passages[i].ouvert = avant[i]
	longueurs.sort()
	_verifier(coupes == 0, "de l'entrée, on va toujours partout (%d fois coupé)" % coupes)
	_verifier(trahis == 0, "aucun mur ne change le long du fil (%d fois)" % trahis)
	_verifier(closes > 100 and closes < 400, "le bassin est clos %d fois sur 500" % closes)
	_verifier(changes / 500 > 25, "%d murs changent à chaque fois" % (changes / 500))
	_verifier(longueurs[0] >= 12, "de la porte à la mer : %d à %d cases, %d d'ordinaire" % [longueurs[0], longueurs[-1], longueurs[250]])


# --- De vrais murs --------------------------------------------------------------------

func _mugir() -> void:
	_murs.mugir()
	await _attendre(func() -> bool: return not _murs.en_mouvement(), 8.0)
	await _pas(2)


func _murs_qui_bougent() -> void:
	print("-- Les murs")
	var mal := func() -> int: return _murs.passages.filter(func(p: RefCounted) -> bool: return _barre(p) == p.ouvert).size()
	_verifier(mal.call() == 0, "au départ, tout mur debout barre et tout passage ouvert laisse passer")
	var avant: Array = _murs.passages.map(func(p: RefCounted) -> bool: return p.ouvert)
	await _mugir()
	var bouges := 0
	for i in avant.size():
		bouges += int(avant[i] != _murs.passages[i].ouvert)
	_verifier(bouges > 25, "un mugissement, et %d murs ont bougé" % bouges)
	_verifier(mal.call() == 0, "ce qu'on voit est ce qui barre")
	_trace("[labyrinthe] mugissement n°")
	_trace("murs bougent")
	# Debout dans l'ouverture d'un passage : il ne se ferme pas sur lui.
	var choisi: RefCounted = _murs.passages.filter(func(p: RefCounted) -> bool:
		return p.ouvert and _murs.salle(p.a) == "" and _murs.salle(p.b) == "")[0]
	_placer(choisi.ou)
	await _pas(5)
	var haut := _heros.global_position.y
	for k in 3:
		await _mugir()
	_verifier(choisi.ouvert and absf(_heros.global_position.y - haut) < 0.3 and _ici().distance_to(choisi.ou) < 0.5, "un mur ne se ferme jamais sur quelqu'un")


# --- Le fil ---------------------------------------------------------------------------

func _le_fil() -> void:
	print("-- Le fil")
	var fil: Node3D = _monde.fil
	fil.couper()
	_placer(Vector2(0, 54))
	await _pas(5)
	_verifier(fil.noue(), "passée la porte, le fil est noué")
	_trace("[labyrinthe] le fil est noué à la porte")
	fil.nouer(Vector2(0, 54))
	for i in 200:
		fil.suivre(Vector2(-0.45 * i, 54))
	_verifier(absf(fil.longueur() - 60.0) < 0.6, "il ne dépasse pas 60 m (%.1f)" % fil.longueur())
	_verifier(fil.points[0].x < -20.0 and fil.multimesh.visible_instance_count == fil.points.size() - 1, "au-delà, le bout le plus ancien suit")
	fil.nouer(Vector2(0, 54))
	for i in 60:
		fil.suivre(Vector2(-0.45 * i, 54))
	var long: float = fil.longueur()
	for i in 40:
		fil.suivre(Vector2(-0.45 * (59 - i), 54))
	_verifier(long > 25.0 and fil.longueur() < 12.0, "revenir sur ses pas le rembobine (%.0f m, puis %.0f)" % [long, fil.longueur()])
	# Un vrai fil dans de vrais murs : le héros suit le chemin, puis ça mugit trois fois.
	fil.nouer(Vector2(0, 58))
	var route: Array = _murs.trajet(_entree(), _sortie()).slice(0, 6)
	for k in route.size() - 1:
		for i in 18:
			fil.suivre(_murs.milieu(route[k]).lerp(_murs.milieu(route[k + 1]), i / 18.0))
	_placer(_murs.milieu(route[-1]))
	await _pas(3)
	var cases: Dictionary = fil.cases(_murs)
	var tenus: Array = _murs.passages.filter(func(p: RefCounted) -> bool: return cases.has(p.a) or cases.has(p.b))
	var avant := tenus.map(func(p: RefCounted) -> bool: return p.ouvert)
	for k in 3:
		await _mugir()
	_verifier(tenus.map(func(p: RefCounted) -> bool: return p.ouvert) == avant, "trois mugissements : les %d passages le long du fil n'ont pas bougé" % tenus.size())
	_verifier(range(route.size() - 1).all(func(k: int) -> bool: return route[k + 1] in _murs.voisines(route[k])), "le retour est resté ouvert")


# --- Les chemins des ennemis ----------------------------------------------------------

func _chemins() -> void:
	print("-- Les chemins des ennemis")
	var carte: Node = _monde.navigation
	_verifier(await _attendre(func() -> bool: return carte.est_prete(), 60.0), "la carte des chemins est calculée (%d ms)" % carte.duree_calcul_ms)
	for tour in 3:
		await _pas(10)
		var de: Vector2 = _murs.milieu(_entree())
		var vers: Vector2 = _murs.milieu(_sortie())
		var route: PackedVector3Array = carte.chemin(_monde.to_global(Vector3(de.x, 12, de.y)), _monde.to_global(Vector3(vers.x, 12, vers.y)))
		var fin := Vector2.INF
		var perces := 0
		for i in route.size():
			var p := _monde.to_local(route[i])
			fin = Vector2(p.x, p.z)
			if i > 0:
				var rayon := PhysicsRayQueryParameters3D.create(route[i - 1] + Vector3.UP, route[i] + Vector3.UP, 1)
				rayon.exclude = [_heros.get_rid()]
				perces += int(not _heros.get_world_3d().direct_space_state.intersect_ray(rayon).is_empty())
		_verifier(route.size() > 5 and fin.distance_to(vers) < 2.0, "labyrinthe %d : un ennemi sait aller de la porte à la mer (%d points)" % [tour + 1, route.size()])
		_verifier(perces == 0, "sans passer à travers un mur (%d fois)" % perces)
		await _mugir()


# --- La mer ---------------------------------------------------------------------------

func _mer() -> void:
	print("-- La mer")
	_placer(Vector2(0, -70))
	await _pas(20)
	var avant := _ici()
	_heros.global_position = _monde.to_global(Vector3(60, -2, -120))
	_heros.reset_physics_interpolation()
	await _pas(20)
	_verifier(_ici().distance_to(avant) < 1.5 and _heros.is_on_floor(), "tombé à la mer, il est remis où il était")
	_trace("[labyrinthe] le héros tombe dans la mer")


# --- La traversée ---------------------------------------------------------------------

# Le héros marche vraiment, de la terrasse au portail, pendant que ça mugit pour de bon.
func _traversee() -> void:
	print("-- La traversée à pied")
	for ennemi: CharacterBody3D in _monde.ennemis:
		ennemi.collision_layer = 0  # une marche, pas un combat : il ne bouche pas le couloir
	if _monde.combat != null:  # Talos (test_talos.gd) : il dort, le portail reste ouvert
		_monde.combat.process_mode = Node.PROCESS_MODE_DISABLED
		_monde.combat.cible.collision_layer = 0
		_monde.liberer()
	_monde.fil.couper()
	_placer(Vector2(0, 106))
	_monde._avant = 3.0
	var debut: int = _murs.tour
	var images := 0
	var metres := 0.0
	var avant := _heros.global_position
	var bloque := 0
	var pire := 0
	var fini := [false]
	_passage.revenu.connect(func(_h: Node3D, _n: String) -> void: fini[0] = true)
	Input.action_press("avancer")
	while not fini[0] and images < 60 * 180 and is_instance_valid(_monde):
		var ici := _ici()
		var case: int = _murs.case_de(ici.x, ici.y)
		var but := Vector2(0, 54) if ici.y > 0.0 else Vector2(0, -101)
		if case >= 0:
			var route: Array = _murs.trajet(case, _sortie())
			but = Vector2(0, -66) if route.size() == 1 else _murs.milieu(route[1])
			# D'abord au milieu de sa case : on ne coupe pas le coin d'un pilier.
			var coeur: Vector2 = _murs.milieu(case)
			var axe := (but - coeur).normalized()
			if absf(axe.cross(ici - coeur)) > 1.2:
				but = coeur + axe * clampf(axe.dot(ici - coeur), 0.0, 3.0)
		var vers := but - ici
		_heros.cap = atan2(vers.x, vers.y)
		_heros.camera_rig.rotation.y = _heros.cap + PI
		await physics_frame
		images += 1
		var fait := _heros.global_position.distance_to(avant)
		metres += minf(fait, 1.0)
		bloque = bloque + 1 if fait < 0.02 else 0
		pire = maxi(pire, bloque)
		avant = _heros.global_position
	Input.action_release("avancer")
	_verifier(fini[0], "le héros va à pied de la terrasse au portail : %.0f m en %.0f s" % [metres, images / 60.0] + ("" if fini[0] else ", arrêté en %s" % _ici().round()))
	_verifier(pire < 60, "jamais bloqué plus d'une seconde (%.1f s au pire)" % (pire / 60.0))
	if is_instance_valid(_murs):
		print("  (%d mugissements)" % (_murs.tour - debut))
	await _pas(30)
	_verifier(not _passage.ailleurs(), "le portail du parvis ramène sur la carte")
	_verifier(_lignes.filter(func(l: String) -> bool: return "tombe dans la mer" in l).size() <= 1, "sans tomber à la mer")
