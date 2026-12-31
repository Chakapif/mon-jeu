extends SceneTree
## Vérifie que les squelettes contournent les obstacles, dans la vraie scène.
##   godot --headless --path . -s res://scripts/test_contournement.gd
## Code de sortie 1 si un test échoue. Affiche aussi des mesures.

const IMAGE := 1.0 / 60.0
const AreteCachee := preload("res://scripts/arete_cachee.gd")
const Apparition := preload("res://scripts/apparition.gd")

var _scene: Node
var _joueur: CharacterBody3D
var _ennemis: Array[Node] = []
var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Tests du contournement ===")
	# Mur nord du château : l'ennemi dehors, le joueur dans la cour.
	await _tester_poursuite("derrière le mur nord", Vector3(80, 0, -36), Vector3(80, 0, -24), 45.0)
	await _tester_arete()
	await _tester_arbre()
	await _tester_pente_et_tronc()
	# Un mur ajouté en plein champ, sans rien régénérer : la carte doit le voir.
	await _tester_poursuite("derrière un mur ajouté au décor", Vector3(30, 0, -20),
		Vector3(30, 0, -10), 20.0, _ajouter_mur.bind(Vector3(30, 0, -15)))
	await _mesurer_cout()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _ajouter_mur(scene: Node, position: Vector3) -> void:
	var mur := StaticBody3D.new()
	var forme := CollisionShape3D.new()
	var boite := BoxShape3D.new()
	boite.size = Vector3(14, 6, 2)
	forme.shape = boite
	mur.add_child(forme)
	mur.position = position + Vector3(0, 3, 0)
	scene.add_child(mur)


## "preparer" modifie la scène avant qu'elle démarre. [param essai] : la carte d'essai, avec ses
## réglages ; sinon la carte de jeu.
func _charger(preparer := Callable(), essai := false) -> void:
	if _scene != null:
		_scene.free()
	Catalogue.choisir_reglages("essai" if essai else "")
	root.get_node("Joueur").personnage.restaurer_tout()
	_scene = load("res://scenes/essai.tscn" if essai else "res://scenes/main.tscn").instantiate()
	if preparer.is_valid():
		preparer.call(_scene)
	root.add_child(_scene)
	_joueur = _scene.get_node("Player")
	_ennemis.assign(_scene.get_node("Ennemis").get_children())
	for i in 30:
		await physics_frame
	# Attend la fin du calcul des chemins (absent sur l'ancien code).
	var navigation: Node = _scene.get_node_or_null("NavigationEnnemis")
	if navigation != null:
		var debut := Time.get_ticks_msec()
		while not navigation.est_prete() and Time.get_ticks_msec() - debut < 60000:
			await physics_frame
		_verifier(navigation.est_prete(), "carte des chemins prête : lecture %d ms, calcul %d ms (en tâche de fond), %d polygones" % [
			navigation.duree_lecture_ms, navigation.duree_calcul_ms, navigation.nombre_polygones])


func _verifier(ok: bool, texte: String) -> void:
	print("[OK] " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _sol(point: Vector3) -> Vector3:
	var requete := PhysicsRayQueryParameters3D.create(
		Vector3(point.x, 100.0, point.z), Vector3(point.x, -50.0, point.z), 1)
	var exclus: Array[RID] = []
	for i in 20:
		requete.exclude = exclus
		var touche := root.world_3d.direct_space_state.intersect_ray(requete)
		if touche.is_empty():
			break
		if _scene.get_node("Terrain").is_ancestor_of(touche.collider):
			return touche.position + Vector3(0, 0.05, 0)
		exclus.append(touche.rid)
	return point


func _distance(a: Node3D, b: Node3D) -> float:
	return Vector2(a.global_position.x - b.global_position.x,
		a.global_position.z - b.global_position.z).length()


func _tester_poursuite(nom: String, depart: Vector3, cible: Vector3, delai: float,
		preparer := Callable()) -> void:
	await _charger(preparer)
	var e: CharacterBody3D = _scene.get_node("Ennemis/SqueletteDroite2")
	for autre in _ennemis:
		if autre != e:
			autre.process_mode = Node.PROCESS_MODE_DISABLED
	_joueur.global_position = _sol(cible)
	e.global_position = _sol(depart)
	e.poste = e.global_position  # posé ici : sinon il abandonne, loin de chez lui
	var temps := 0.0
	while _distance(e, _joueur) > e.portee_attaque and temps < delai:
		await physics_frame
		temps += IMAGE
	var atteint: bool = _distance(e, _joueur) <= e.portee_attaque
	_verifier(atteint, "%s : %s (distance finale %.2f m, position %.1f / %.1f)" % [
		nom, "atteint en %.1f s" % temps if atteint else "pas atteint en %.0f s" % delai,
		_distance(e, _joueur), e.global_position.x, e.global_position.z])


## Les deux départs de l'issue 70 : un chemin qui descend une pente (le
## squelette faisait demi-tour à chaque recalcul) et un tronc contre lequel il
## restait figé. Puis des coups répétés : plus de course sur place.
func _tester_pente_et_tronc() -> void:
	await _charger()
	var e: CharacterBody3D = _scene.get_node("Ennemis/SqueletteDroite2")
	for autre in _ennemis:
		if autre != e:
			autre.process_mode = Node.PROCESS_MODE_DISABLED
	var cible := Vector3(-6.78, 0.71, 44.10)
	for essai in [["pente", Vector3(-16.07, 4.46, 72.33), 10.0],
			["pente", Vector3(-16.07, 4.46, 72.33), 10.0],
			["pente", Vector3(-16.07, 4.46, 72.33), 10.0],
			["contre un tronc", Vector3(-3.46, 0.73, 44.33), 5.0]]:
		e._changer_etat(e.Etat.REPOS)
		_joueur.global_position = cible
		e.global_position = essai[1]
		e.poste = essai[1]
		await physics_frame
		e._changer_etat(e.Etat.POURSUITE)
		var temps := 0.0
		while e.etat != e.Etat.ATTAQUE and temps < essai[2]:
			await physics_frame
			temps += IMAGE
			_joueur.global_position = cible
		_verifier(e.etat == e.Etat.ATTAQUE, "%s : à portée=%s en %.1f s (distance %.2f m)" % [
			essai[0], e.etat == e.Etat.ATTAQUE, temps, _distance(e, _joueur)])

	var courses := 0
	for i in 300:
		if i % 42 == 0:
			e.personnage.definir_pv(e.pv_max)
			e.subir_degats(1)
		await physics_frame
		_joueur.get_node("CombatJoueur").stats.pv_courants = 100
		if e.etat == e.Etat.ATTAQUE and e.lecteur.current_animation == "ennemi/" + e.anim_poursuite:
			courses += 1
	_verifier(courses == 0, "frappé sans arrêt : %d images en attaque avec l'animation de course" % courses)


## Pile contre l'arête du socle, à la porte ouest : Godot l'arrêtait sans signaler de mur, et il
## poussait sans fin. Ces places ont été relevées sur des poursuites restées collées (arete_cachee.gd).
## Carte d'essai : le remède y est réservé (système « chemins_ennemis ») ; la carte de jeu ne change pas.
func _tester_arete() -> void:
	Catalogue.choisir_reglages("")
	_verifier(not Catalogue.systeme_actif(AreteCachee.SYSTEME), "carte de jeu : le remède des arêtes reste éteint")
	await _charger(Callable(), true)
	# Sur cette carte, les squelettes de la carte de jeu ne sont plus là : on en pose un.
	var restes: Array = _ennemis.filter(func(n: Variant) -> bool: return is_instance_valid(n) and n is CharacterBody3D)
	var e: CharacterBody3D = Apparition.creer("squelette_guerrier")
	e.position = Vector3(57.0, 0.0, -14.0)
	_scene.get_node("Ennemis").add_child(e)
	e.distance_detection = 10000.0
	e.distance_abandon = 0.0
	for i in 10:
		await physics_frame
	for autre: Node in restes:
		if autre != e:
			autre.process_mode = Node.PROCESS_MODE_DISABLED
	_joueur.global_position = _sol(Vector3(80, 0, -24))
	var colles := 0
	var places := [Vector3(57.5803986, 0.0009406, -11.4999914), Vector3(57.5802040, 0.0009432, -11.4990692), Vector3(57.5804138, 0.0009406, -11.4996710)]
	for place: Vector3 in places:
		for essai in 4:
			e._changer_etat(e.Etat.REPOS)
			e.velocity = Vector3.ZERO
			e.global_position = place
			e.poste = place
			e._changer_etat(e.Etat.POURSUITE)
			for i in 180:
				await physics_frame
			if e.global_position.distance_to(place) < 1.0:
				colles += 1
	_verifier(colles == 0, "carte d'essai, contre l'arête du socle : %d fois collé sur %d, après 3 s" % [colles, places.size() * 4])


## Prend des troncs de la forêt sur terrain plat et place l'ennemi juste derrière.
func _tester_arbre() -> void:
	await _charger()
	var troncs: Array[Vector3] = []
	for forme: CollisionShape3D in _scene.get_node("ForestFar").find_children("*", "CollisionShape3D", true, false):
		var p := forme.global_position
		if absf(_sol(p).y) < 0.2 and p.length() < 70.0:
			troncs.append(Vector3(p.x, 0.0, p.z))
	troncs.sort_custom(func(a, b): return a.length() < b.length())
	for i in [0, 10, 20]:
		var tronc := troncs[i]
		var axe := tronc.normalized()
		await _tester_poursuite("derrière l'arbre (%.1f / %.1f)" % [tronc.x, tronc.z],
			tronc + axe * 3.0, tronc - axe * 3.0, 20.0)


## Temps passé dans le script des 4 ennemis, image par image.
func _mesurer_cout() -> void:
	await _charger()
	_joueur.global_position = _sol(Vector3(80, 0, -24))
	var departs := [Vector3(80, 0, -36), Vector3(75, 0, -37), Vector3(85, 0, -36), Vector3(90, 0, -37)]
	for i in 4:
		_ennemis[i].global_position = _sol(departs[i])
		_ennemis[i].poste = _ennemis[i].global_position
		_ennemis[i].set_physics_process(false)
	var total := 0
	var pire := 0
	var images := 600
	for n in images:
		await physics_frame
		var debut := Time.get_ticks_usec()
		for e in _ennemis:
			e._physics_process(IMAGE)
		var duree := Time.get_ticks_usec() - debut
		total += duree
		pire = maxi(pire, duree)
	print("     coût des 4 ennemis en poursuite : moyenne %.3f ms par image, pire %.3f ms (%d images)" % [
		total / 1000.0 / images, pire / 1000.0, images])
