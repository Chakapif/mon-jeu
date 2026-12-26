extends SceneTree
## =============================================================================
## test_combat.gd — Vérifie le combat dans la vraie scène, sans fenêtre
## =============================================================================
##   godot --headless --path . -s res://scripts/test_combat.gd
##
## Le joueur est piloté par debug_agent.gd ; le clic gauche est un vrai
## évènement souris injecté dans le moteur. Code de sortie 1 si un test échoue.

const AGENT := preload("res://scripts/debug_agent.gd")
const PORTE := Vector3(60.0, 0.0, -10.0)

var _scene: Node
var _agent: Node
var _joueur: CharacterBody3D
var _combat: Node
var _ennemis: Array[Node] = []
var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Tests du combat ===")
	await _charger()
	_tester_placement()
	await _tester_detection_et_degats_recus()
	await _tester_attaque_et_mort()
	await _tester_quatre_contre_un()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _charger() -> void:
	if _scene != null:
		_scene.free()
		_agent.free()
	_scene = load("res://scenes/main.tscn").instantiate()
	root.add_child(_scene)
	_agent = AGENT.new()
	root.add_child(_agent)
	_joueur = _scene.get_node("Player")
	_combat = _joueur.get_node("CombatJoueur")
	_ennemis.assign(_scene.get_node("Ennemis").get_children())
	await _attendre(1.0)


func _verifier(ok: bool, texte: String) -> void:
	print("[OK] " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _attendre(duree: float) -> void:
	await _agent._executer_commande({"commande": "attendre", "duree": duree})


func _teleporter(position: Vector3) -> void:
	await _agent._executer_commande(
		{"commande": "teleporter", "x": position.x, "y": position.y, "z": position.z})


func _distance(a: Node3D, b: Node3D) -> float:
	return Vector2(a.global_position.x - b.global_position.x,
		a.global_position.z - b.global_position.z).length()


## Hauteur du TERRAIN sous un point (on traverse les arbres et les décors).
func _hauteur_sol(point: Vector3) -> float:
	var requete := PhysicsRayQueryParameters3D.create(
		Vector3(point.x, 100.0, point.z), Vector3(point.x, -50.0, point.z), 1)
	var exclus: Array[RID] = []
	for i in 20:
		requete.exclude = exclus
		var touche := root.world_3d.direct_space_state.intersect_ray(requete)
		if touche.is_empty():
			break
		if _scene.get_node("Terrain").is_ancestor_of(touche.collider):
			return touche.position.y
		exclus.append(touche.rid)
	return NAN


func _tester_placement() -> void:
	var axe := Vector3(PORTE.x, 0.0, PORTE.z).normalized()  # spawn -> porte
	var droite := axe.cross(Vector3.UP)
	var nb_droite := 0
	_verifier(_ennemis.size() == 4, "quatre ennemis : %d" % _ennemis.size())
	for e in _ennemis:
		var p: Vector3 = e.global_position
		var sol := _hauteur_sol(p)
		var dedans := p.x >= 56.22 and p.x <= 123.78 and absf(p.z) <= 33.78
		var cote := (p - PORTE).dot(droite)
		nb_droite += 1 if cote > 0.0 else 0
		var d_porte := Vector2(p.x - PORTE.x, p.z - PORTE.z).length()
		_verifier(not dedans and absf(p.y - sol) < 0.1 and e.is_on_floor()
			and absf(d_porte - 20.0) < 0.1,
			"%s x=%.2f y=%.3f z=%.2f | sol=%.3f | porte à %.2f m | %s de %.2f m | hors enceinte=%s" % [
			e.name, p.x, p.y, p.z, sol, d_porte, "droite" if cote > 0.0 else "gauche",
			absf(cote), not dedans])
	_verifier(nb_droite == 2, "deux de chaque côté : %d à droite" % nb_droite)


func _isoler(ennemi: Node) -> void:
	for e in _ennemis:
		if e != ennemi:
			e.process_mode = Node.PROCESS_MODE_DISABLED


func _tester_detection_et_degats_recus() -> void:
	await _charger()
	var e: Node3D = _scene.get_node("Ennemis/BarbareDroite2")
	_isoler(e)
	var depart := e.global_position

	await _teleporter(depart + Vector3(0.0, 1.0, 17.0))
	await _attendre(1.5)
	_verifier(e.global_position.distance_to(depart) < 0.01 and e.etat == e.Etat.REPOS,
		"à %.2f m : immobile (déplacement %.3f m)" % [
		_distance(e, _joueur), e.global_position.distance_to(depart)])

	# Le joueur marche vers l'ennemi (touche "avancer" réelle).
	_agent._executer_commande({"commande": "avancer", "duree": 0.6})
	var derniere_au_repos := 0.0
	while e.etat == e.Etat.REPOS and _distance(e, _joueur) > 5.0:
		derniere_au_repos = _distance(e, _joueur)
		await physics_frame
	_verifier(e.etat == e.Etat.POURSUITE and absf(_distance(e, _joueur) - 15.0) < 0.2,
		"déclenchement : encore au repos à %.3f m, poursuite à %.3f m" % [
		derniere_au_repos, _distance(e, _joueur)])
	await _attendre(0.8)

	var pv_avant: int = _combat.stats.pv_courants
	var temps := 0.0
	while _combat.stats.pv_courants == pv_avant and temps < 10.0:
		await physics_frame
		temps += 1.0 / 60.0
	_verifier(_combat.stats.pv_courants == pv_avant - e.degats,
		"l'ennemi l'atteint (parcouru %.2f m, distance finale %.2f m, anim %s) : PV joueur %d -> %d" % [
		e.global_position.distance_to(depart), _distance(e, _joueur),
		e.lecteur.current_animation, pv_avant, _combat.stats.pv_courants])
	var interfaces := root.find_children("*", "CanvasLayer", true, false).filter(
		func(n): return n.has_method("definir_stats_vitales"))
	_verifier(interfaces.size() == 1
		and int(interfaces[0].barre_pv.value) == _combat.stats.pv_courants,
		"barre de vie : %d / %d (%d interface)" % [interfaces[0].barre_pv.value,
		interfaces[0].barre_pv.max_value, interfaces.size()])


func _cliquer() -> void:
	for appuye in [true, false]:
		var clic := InputEventMouseButton.new()
		clic.button_index = MOUSE_BUTTON_LEFT
		clic.pressed = appuye
		clic.position = Vector2(640, 360)
		Input.parse_input_event(clic)
		await process_frame


func _tester_attaque_et_mort() -> void:
	await _charger()
	var e: CharacterBody3D = _scene.get_node("Ennemis/BarbareDroite2")
	_isoler(e)

	await _teleporter(e.global_position + Vector3(0.0, 0.0, 5.0))
	await _cliquer()
	await _attendre(0.3)
	_verifier(e.personnage.obtenir_pv() == e.pv_max,
		"clic à %.2f m, hors portée : PV ennemi %d" % [_distance(e, _joueur), e.personnage.obtenir_pv()])
	var lecteur: AnimationPlayer = _joueur.get_node("AnimationPlayer")
	await _attendre(0.8)
	await _cliquer()
	var pendant := lecteur.current_animation
	await _attendre(1.0)
	_verifier(pendant == "combat/Hit_A" and lecteur.current_animation == "kaykit/Idle_A",
		"animation du joueur : %s pendant le coup, %s ensuite" % [pendant, lecteur.current_animation])
	await _attendre(1.5)  # l'ennemi arrive au contact

	var clics := 1  # le clic du test d'animation compte déjà
	while e.est_vivant() and clics < 10:
		var avant: int = e.personnage.obtenir_pv()
		await _cliquer()
		clics += 1
		await _attendre(0.3)
		_verifier(e.personnage.obtenir_pv() == maxi(avant - _combat.degats, 0),
			"clic gauche n°%d : PV ennemi %d -> %d (anim %s)" % [
			clics, avant, e.personnage.obtenir_pv(), e.lecteur.current_animation])
		await _attendre(0.5)
	_verifier(not e.est_vivant() and e.etat == e.Etat.MORT and e.collision.disabled,
		"mort après %d clics : état MORT, collision désactivée=%s, anim %s" % [
		clics, e.collision.disabled, e.lecteur.assigned_animation])

	var corps := e.global_position
	var pv_joueur: int = _combat.stats.pv_courants
	await _teleporter(corps + Vector3(0.0, 0.2, 4.0))
	await _attendre(2.0)
	_verifier(e.global_position.distance_to(corps) < 0.001 and _combat.stats.pv_courants == pv_joueur,
		"mort : déplacement %.4f m en 2 s, PV joueur %d -> %d" % [
		e.global_position.distance_to(corps), pv_joueur, _combat.stats.pv_courants])
	await _agent._executer_commande({"commande": "avancer", "duree": 1.6})
	_verifier(_joueur.global_position.z < corps.z - 1.0,
		"le joueur traverse le corps : z corps=%.2f, z joueur=%.2f" % [corps.z, _joueur.global_position.z])


## Mesure d'équilibrage : le joueur reste sur place et clique sans arrêt.
func _tester_quatre_contre_un() -> void:
	await _charger()
	await _teleporter(Vector3(44.0, 1.0, -7.0))
	var temps := 0.0
	while temps < 40.0 and _combat.est_vivant() \
			and _ennemis.any(func(e): return e.est_vivant()):
		await _cliquer()
		await _attendre(0.1)
		temps += 0.12
	var vivants := _ennemis.filter(func(e): return e.est_vivant()).size()
	_verifier(vivants == 0 and _combat.est_vivant(),
		"quatre à la fois, sans bouger : %d survivant(s) après ~%.0f s, PV joueur %d / %d" % [
		vivants, temps, _combat.stats.pv_courants, _combat.stats.pv_max])
