extends SceneTree
## =============================================================================
## test_combat.gd — Vérifie le combat dans la vraie scène, sans fenêtre
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_combat.gd
##
## Le joueur est piloté par debug_agent.gd ; la touche 1 et les clics sont de
## vrais évènements injectés dans le moteur. Code de sortie 1 si un test échoue.

const AGENT := preload("res://scripts/debug_agent.gd")
const PORTE := Vector3(60.0, 0.0, -10.0)

var _scene: Node
var _agent: Node
var _joueur: CharacterBody3D
var _combat: Node
var _ennemis: Array[Node] = []
var _echecs := 0
var _morts := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Tests du combat ===")
	await _charger()
	_tester_placement()
	await _tester_detection_et_degats_recus()
	await _tester_attaque_et_mort()
	await _tester_mana()
	await _tester_clics_interface()
	await _tester_mort_du_joueur()
	await _tester_quatre_contre_un()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _charger() -> void:
	if _scene != null:
		_scene.free()
		_agent.free()
	# L'autoload "Joueur" survit au rechargement de la scène : on le remet à neuf.
	_personnage().restaurer_tout()
	_scene = load("res://scenes/main.tscn").instantiate()
	root.add_child(_scene)
	_agent = AGENT.new()
	_agent.ecouter_tcp = false
	root.add_child(_agent)
	_joueur = _scene.get_node("Player")
	_combat = _joueur.get_node("CombatJoueur")
	_ennemis.assign(_scene.get_node("Ennemis").get_children())
	for e in _ennemis:
		e.reapparition = 0.0  # ces tests gardent les corps sous la main
	await _attendre(1.0)
	_combat.stats.pv_change.connect(func(pv, _max): _morts += 1 if pv <= 0 else 0)


func _personnage() -> Personnage:
	return root.get_node("Joueur").personnage


func _interface() -> Node:
	return _scene.get_node("Hud")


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
	var e: Node3D = _scene.get_node("Ennemis/SqueletteDroite2")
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

	var composants := _joueur.get_children().filter(func(n): return n is StatsVitales)
	_verifier(composants.size() == 1 and composants[0].name == "StatsVitales",
		"StatsVitales sur le joueur : %d (%s)" % [
		composants.size(), composants[0].get_script().resource_path.get_file()])
	var pv_avant: int = _combat.stats.pv_courants
	print("     avant le coup : modèle %d, composant %d, barre %d" % [
		_personnage().obtenir_pv(), pv_avant, _interface().barre_pv.value])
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
		"après le coup : modèle %d, barre %d / %d (%d interface)" % [_personnage().obtenir_pv(),
		interfaces[0].barre_pv.value, interfaces[0].barre_pv.max_value, interfaces.size()])


func _cliquer(position := Vector2(640, 360)) -> void:
	for appuye in [true, false]:
		var clic := InputEventMouseButton.new()
		clic.button_index = MOUSE_BUTTON_LEFT
		clic.pressed = appuye
		clic.position = root.get_final_transform() * position
		Input.parse_input_event(clic)
		await process_frame


## Touche 1 : la première case de la barre, le coup rapide.
func _attaquer() -> void:
	for appuye in [true, false]:
		var touche := InputEventKey.new()
		touche.physical_keycode = KEY_1
		touche.pressed = appuye
		Input.parse_input_event(touche)
		await process_frame


func _tester_attaque_et_mort() -> void:
	await _charger()
	var e: CharacterBody3D = _scene.get_node("Ennemis/SqueletteDroite2")
	_isoler(e)

	await _teleporter(e.global_position + Vector3(0.0, 0.0, 5.0))
	await _attaquer()
	await _attendre(0.7)
	_verifier(e.personnage.obtenir_pv() == e.pv_max,
		"touche 1 à %.2f m, hors portée : PV ennemi %d" % [_distance(e, _joueur), e.personnage.obtenir_pv()])
	var lecteur: AnimationPlayer = _joueur.get_node("AnimationPlayer")
	await _attendre(0.8)
	await _attaquer()
	var pendant := lecteur.current_animation
	await _attendre(1.3)
	_verifier(pendant == "combat/1H_Melee_Attack_Chop" and lecteur.current_animation == "kaykit/Idle_A",
		"animation du joueur : %s pendant le coup, %s ensuite" % [pendant, lecteur.current_animation])
	await _attendre(1.5)  # l'ennemi arrive au contact

	var coups := 1  # le coup du test d'animation compte déjà
	while e.est_vivant() and coups < 10:
		var avant: int = e.personnage.obtenir_pv()
		var mana_avant := _personnage().obtenir_mana()
		await _attaquer()
		_verifier(_personnage().obtenir_mana() == mana_avant - 10
			and int(_interface().barre_mana.value) == mana_avant - 10,
			"mana %d -> %d, barre %d" % [
			mana_avant, _personnage().obtenir_mana(), _interface().barre_mana.value])
		coups += 1
		await _attendre(0.7)
		_verifier(e.personnage.obtenir_pv() == maxi(avant - Catalogue.obtenir_capacite("coup_rapide")["degats"], 0),
			"coup n°%d : PV ennemi %d -> %d (anim %s)" % [
			coups, avant, e.personnage.obtenir_pv(), e.lecteur.current_animation])
		await _attendre(0.1)
	_verifier(not e.est_vivant() and e.etat == e.Etat.MORT and e.collision.disabled,
		"mort après %d coups : état MORT, collision désactivée=%s, anim %s" % [
		coups, e.collision.disabled, e.lecteur.assigned_animation])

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


func _tester_mana() -> void:
	await _charger()
	var e: Node3D = _scene.get_node("Ennemis/SqueletteDroite2")
	_isoler(e)
	e.process_mode = Node.PROCESS_MODE_DISABLED
	await _teleporter(e.global_position + Vector3(0.0, 0.0, 1.5))
	var lecteur: AnimationPlayer = _joueur.get_node("AnimationPlayer")

	_personnage().definir_mana(9)
	await _attaquer()
	var animation := lecteur.current_animation
	await _attendre(0.7)
	_verifier(_personnage().obtenir_mana() == 9 and e.personnage.obtenir_pv() == e.pv_max
		and not animation.begins_with("combat/"),
		"9 de mana, attaque refusée : mana %d, PV ennemi %d, animation %s" % [
		_personnage().obtenir_mana(), e.personnage.obtenir_pv(), animation])
	_personnage().definir_mana(10)
	await _attaquer()
	await _attendre(0.7)
	_verifier(_personnage().obtenir_mana() == 0 and e.personnage.obtenir_pv() == e.pv_max - 25,
		"10 de mana, attaque acceptée : mana %d, PV ennemi %d" % [
		_personnage().obtenir_mana(), e.personnage.obtenir_pv()])

	await _attendre(3.6)  # 4 s après le coup payé
	var a_4s := _personnage().obtenir_mana()
	await _attendre(3.0)  # 7 s après
	_verifier(a_4s == 0 and absi(_personnage().obtenir_mana() - 10) <= 1,
		"régénération : mana %d à 4 s, %d à 7 s" % [a_4s, _personnage().obtenir_mana()])
	await _attaquer()
	await _attendre(0.7)
	var apres_coup := _personnage().obtenir_mana()
	await _attendre(3.0)
	_verifier(_personnage().obtenir_mana() == apres_coup,
		"un coup relance l'attente : mana %d, toujours %d 3 s plus tard" % [
		apres_coup, _personnage().obtenir_mana()])


func _tester_clics_interface() -> void:
	await _charger()
	var hud := _interface()
	var cibles: Array[Control] = [hud.bouton_journal, hud.bouton_sac, hud.bouton_profil,
		hud.barre_pv, hud.barre_mana]
	cibles.append_array(hud.emplacements_sorts)
	for cible in cibles:
		var mana := _personnage().obtenir_mana()
		var ouvert_avant: Panel = hud.panneau_ouvert
		await _cliquer(cible.get_global_rect().get_center())
		await _attendre(0.8)
		# Une case de la barre paie sa capacité, le reste ne coûte rien.
		var cout := 0
		if cible is EmplacementSort:
			var id: String = _personnage().sorts.obtenir_barre()[cible.index_emplacement]
			cout = Catalogue.obtenir_capacite(id)["cout_mana"]
		var detail := ""
		if cible in [hud.bouton_journal, hud.bouton_sac, hud.bouton_profil]:
			detail = ", panneau ouvert=%s" % (hud.panneau_ouvert != ouvert_avant)
		_verifier(_personnage().obtenir_mana() == mana - cout and not detail.ends_with("false"),
			"clic sur %s : mana %d -> %d%s" % [
			cible.name, mana, _personnage().obtenir_mana(), detail])
	var avant := _personnage().obtenir_mana()
	await _cliquer(Vector2(200, 360))
	await _attendre(0.1)
	_verifier(_personnage().obtenir_mana() == avant,
		"clic hors interface : aucune attaque, mana %d -> %d" % [avant, _personnage().obtenir_mana()])
	await _attaquer()
	_verifier(_personnage().obtenir_mana() == avant - 10,
		"témoin, touche 1 au même moment : mana %d -> %d" % [avant, _personnage().obtenir_mana()])


func _tester_mort_du_joueur() -> void:
	await _charger()
	var spawn: Vector3 = _scene.get_node("SpawnPoint").global_position
	var e: CharacterBody3D = _scene.get_node("Ennemis/SqueletteDroite2")
	_isoler(e)
	_personnage().definir_pv(6)
	_personnage().definir_mana(500)
	_morts = 0
	await _teleporter(e.global_position + Vector3(0.0, 0.2, 1.4))
	var temps := 0.0
	while _morts == 0 and temps < 6.0:
		await physics_frame
		temps += 1.0 / 60.0
	await _attendre(0.5)
	var ecart := Vector2(_joueur.global_position.x - spawn.x, _joueur.global_position.z - spawn.z).length()
	_verifier(_morts == 1 and ecart < 0.1 and _personnage().obtenir_pv() == 100
		and _personnage().obtenir_mana() == 1000 and int(_interface().barre_pv.value) == 100,
		"mort à 6 PV : retour en (%.2f, %.2f, %.2f), PV %d, mana %d, barre %d" % [
		_joueur.global_position.x, _joueur.global_position.y, _joueur.global_position.z,
		_personnage().obtenir_pv(), _personnage().obtenir_mana(), _interface().barre_pv.value])
	var poste := e.global_position
	await _attendre(3.0)
	_verifier(e.etat == e.Etat.REPOS and e.global_position.distance_to(poste) < 0.05,
		"le barbare ne le suit pas jusqu'au spawn : déplacement %.2f m en 3 s, état %s" % [
		e.global_position.distance_to(poste), e.Etat.keys()[e.etat]])

	await _teleporter(e.global_position + Vector3(0.0, 0.2, 1.4))
	var pv: int = e.personnage.obtenir_pv()
	await _attaquer()
	await _attendre(0.7)
	_verifier(e.personnage.obtenir_pv() == pv - 25 and _personnage().obtenir_mana() == 990,
		"après le retour, nouvelle attaque : PV ennemi %d -> %d, mana %d" % [
		pv, e.personnage.obtenir_pv(), _personnage().obtenir_mana()])


## Mesure d'équilibrage : le joueur marche vers l'ennemi le plus proche (les
## tireurs reculent, il faut aller les chercher) et attaque sans arrêt.
func _tester_quatre_contre_un() -> void:
	await _charger()
	await _teleporter(Vector3(34.0, 1.0, -8.0))
	_morts = 0
	var temps := 0.0
	var depuis_coup := 1.0
	# Un corps disparaît au bout de quelques secondes : on teste sa présence.
	var en_vie := func(e): return is_instance_valid(e) and e.est_vivant()
	var restants := _ennemis.filter(en_vie)
	while temps < 60.0 and _morts == 0 and not restants.is_empty():
		var cible: Node3D = restants[0]
		for e in restants:
			if _distance(e, _joueur) < _distance(cible, _joueur):
				cible = e
		var vers: Vector3 = cible.global_position - _joueur.global_position
		vers.y = 0.0
		if vers.length() > 2.0:
			_joueur.global_position += vers.normalized() * 5.0 / 60.0
		await physics_frame
		temps += 1.0 / 60.0
		depuis_coup += 1.0 / 60.0
		if depuis_coup >= 0.12:
			depuis_coup = 0.0
			await _attaquer()
		restants = _ennemis.filter(en_vie)
	_verifier(restants.is_empty() and _morts == 0,
		"quatre à la fois : %d survivant(s) après %.1f s, PV joueur %d / %d" % [
		restants.size(), temps, _combat.stats.pv_courants, _combat.stats.pv_max])
