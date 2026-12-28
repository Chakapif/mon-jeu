extends SceneTree
## =============================================================================
## test_tireurs_essai.gd — Carte d'essai : les tireurs tirent de loin
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_tireurs_essai.gd
##
## Arbalétrier et mages : ils tirent à 18 m sans s'approcher, reculent si on les
## serre, et ne réveillent personne autour. La carte de jeu garde ses valeurs.

const Cartes := preload("res://scripts/cartes.gd")
const TIREURS := ["squelette_arbaletrier", "squelette_mage_feu", "squelette_mage_foudre"]
const SOL := Vector3(0.0, 300.0, 0.0)  # plateforme d'essai, loin du relief

var _echecs := 0
var _scene: Node
var _joueur: CharacterBody3D
var _coups := 0
var _pv := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Les tireurs, de loin ===")
	await _ouvrir("jeu")
	for id in TIREURS:
		var p := Catalogue.obtenir_pnj(id)
		_verifier(p["portee_attaque"] == 12.0 and p["distance_min"] == 6.0 and p["distance_detection"] == 15.0
			and p["attaque"]["portee"] == 15.0, "carte de jeu, %s : valeurs inchangées" % id)
	await _ouvrir("essai")
	for id in TIREURS:
		var p := Catalogue.obtenir_pnj(id)
		_verifier(p["attaque"]["portee"] >= p["portee_attaque"] + 3.0 and p["distance_detection"] > p["portee_attaque"]
			and p["distance_min"] == 5.0,
			"%s : voit à %.0f m, tire à %.0f m, recule sous %.0f m, tir de %.0f m" % [id, p["distance_detection"],
			p["portee_attaque"], p["distance_min"], p["attaque"]["portee"]])
	_postes_voisins()
	_plateforme()
	for id in TIREURS:
		await _de_loin(id)
		await _serre(id)
		await _hors_de_vue(id)
	await _voisins()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _ouvrir(carte: String) -> void:
	var chemin: String = Cartes.CARTES[carte]["scene"]
	change_scene_to_file(chemin)
	while current_scene == null or current_scene.scene_file_path != chemin:
		await process_frame
	_scene = current_scene
	await _images(5)
	for nom in ["EvenementManche", "Essais/IlesVolantes", "Essais/DragonVolant", "Essais/BossDragon", "Ennemis"]:
		var noeud := _scene.get_node_or_null(nom)
		if noeud != null:
			noeud.free()
	_scene.get_node("BulleEnnemis").process_mode = Node.PROCESS_MODE_DISABLED
	_joueur = _scene.get_node("Player")


func _plateforme() -> void:
	var corps := StaticBody3D.new()
	var forme := CollisionShape3D.new()
	var boite := BoxShape3D.new()
	boite.size = Vector3(60.0, 1.0, 120.0)
	forme.shape = boite
	corps.add_child(forme)
	corps.position = SOL + Vector3(0.0, -0.5, 0.0)
	_scene.add_child(corps)
	var personnage: Personnage = root.get_node("Joueur").personnage
	personnage.definir_pv_max(1000000)
	personnage.definir_pv(1000000)
	_pv = 1000000
	personnage.pv_change.connect(func(pv: int, _max: int) -> void:
		_coups += int(pv < _pv)
		_pv = pv)


func _poser(id: String, ecart: Vector3) -> Node3D:
	_joueur.global_position = SOL + Vector3.UP * 0.1
	_joueur.velocity = Vector3.ZERO
	# Guéri : sans armure, les coups de tout le test finiraient par le tuer.
	root.get_node("Joueur").personnage.definir_pv(1000000)
	var e: Node3D = load("res://scenes/ennemi.tscn").instantiate()
	e.id_pnj = id
	e.position = SOL + ecart + Vector3.UP * 0.05
	_scene.add_child(e)
	e.reapparition = 0.0
	return e


func _retirer(liste: Array) -> void:
	for e in liste:
		e.free()
	call_group("projectiles_ennemis", "queue_free")
	await _images(5)


func _distance(e: Node3D) -> float:
	var ecart := e.global_position - _joueur.global_position
	return Vector2(ecart.x, ecart.z).length()


func _de_loin(id: String) -> void:
	var e := _poser(id, Vector3(0.0, 0.0, 18.0))
	_coups = 0
	var plus_pres := INF
	for i in 480:
		await physics_frame
		plus_pres = minf(plus_pres, _distance(e))
	_verifier(_coups >= 2 and plus_pres > 17.5, "%s à 18 m : %d coup(s) au but en 8 s, jamais à moins de %.1f m" % [
		id, _coups, plus_pres])
	await _retirer([e])


## Serré à 3 m, il recule jusqu'à sa distance ; à 7 m, il tire sans bouger.
func _serre(id: String) -> void:
	var e := _poser(id, Vector3(0.0, 0.0, 3.0))
	await _images(600)
	var recul := _distance(e)
	_verifier(absf(recul - e.distance_min) < 0.5, "%s à 3 m : il recule jusqu'à %.1f m" % [id, recul])
	await _retirer([e])
	e = _poser(id, Vector3(0.0, 0.0, 7.0))
	_coups = 0
	await _images(480)
	_verifier(_coups >= 2 and absf(_distance(e) - 7.0) < 0.3, "%s à 7 m : il ne recule pas (%.1f m, %d coup(s))" % [
		id, _distance(e), _coups])
	await _retirer([e])


func _hors_de_vue(id: String) -> void:
	var vue: float = Catalogue.obtenir_pnj(id)["distance_detection"]
	var e := _poser(id, Vector3(0.0, 0.0, vue + 1.0))
	await _images(120)
	_verifier(e.etat == e.Etat.REPOS, "%s à %.0f m : il ne bouge pas" % [id, vue + 1.0])
	await _retirer([e])


## Un tireur qui se bat ne réveille ni le guerrier à côté, ni l'autre groupe.
func _voisins() -> void:
	var tireur := _poser(TIREURS[0], Vector3(0.0, 0.0, 18.0))
	var guerrier := _poser("squelette_guerrier", Vector3(3.0, 0.0, 18.0))
	var autre := _poser(TIREURS[0], Vector3(-3.0, 0.0, 45.0))
	var autre_mage := _poser(TIREURS[1], Vector3(3.0, 0.0, 45.0))
	_coups = 0
	await _images(480)
	_verifier(_coups >= 2 and tireur.etat == tireur.Etat.ATTAQUE, "le tireur se bat (%d coups)" % _coups)
	_verifier([guerrier, autre, autre_mage].all(func(e): return e.etat == e.Etat.REPOS),
		"le guerrier d'à côté et l'autre groupe restent au repos")
	await _retirer([tireur, guerrier, autre, autre_mage])


## Sur la vraie carte : à 18 m d'un tireur, dans toutes les directions, aucun
## ennemi d'un autre groupe (à plus de 10 m de lui) ne voit le joueur.
func _postes_voisins() -> void:
	var postes: Array = _scene.get_node("BulleEnnemis").obtenir_postes()
	var tireurs := 0
	var fautes := {}
	for poste in postes:
		if not poste["id_pnj"] in TIREURS:
			continue
		tireurs += 1
		for i in 72:
			var ici: Vector3 = poste["position"] + Vector3.BACK.rotated(Vector3.UP, i * TAU / 72.0) * 18.0
			for autre in postes:
				var vue: float = Catalogue.obtenir_pnj(autre["id_pnj"])["distance_detection"]
				if _a_plat(autre["position"], poste["position"]) > 10.0 and _a_plat(autre["position"], ici) <= vue:
					fautes["%s / %s" % [poste["position"], autre["position"]]] = true
	_verifier(tireurs > 0 and fautes.is_empty(), "%d tireurs sur la carte : aucun autre groupe réveillé à 18 m %s" % [
		tireurs, fautes.keys()])


func _a_plat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _images(n: int) -> void:
	for i in n:
		await physics_frame


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1
