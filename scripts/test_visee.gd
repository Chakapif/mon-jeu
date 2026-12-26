extends SceneTree
## =============================================================================
## test_visee.gd — Visée du poignard : dénivelé et ennemi masqué (issue #72)
## =============================================================================
##   godot --headless --path . -s res://scripts/test_visee.gd
##
## Le joueur et les ennemis sont placés sur une plateforme en plein ciel, pour
## que le relief et les arbres de la carte ne faussent rien. Code de sortie 1 si
## un test échoue.

const ALTITUDE := 60.0

var _scene: Node
var _joueur: CharacterBody3D
var _combat: Node
var _ennemis: Array = []
var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Tests de la visée ===")
	var degats: int = Catalogue.obtenir_capacite("lancer_poignards")["degats"]

	for hauteur in [3.0, -3.0]:
		await _charger()
		var ennemi := _placer(0, Vector3(0.0, hauteur, -10.0))
		var avant: int = await _lancer_sur("lancer_poignards", ennemi)
		_verifier(_pv(ennemi) == avant - degats,
			"poignard, ennemi à 10 m et %+.0f m de hauteur : PV %d -> %d" % [hauteur, avant, _pv(ennemi)])

	await _charger()
	var cache := _placer(0, Vector3(-4.0, 0.0, -8.6))
	var visible := _placer(1, Vector3(0.0, 0.0, -10.0))
	_tronc(Vector3(-2.0, 0.0, -4.3))
	var pv_cache := _pv(cache)
	var avant: int = await _lancer_sur("lancer_poignards", visible)
	_verifier(_pv(visible) == avant - degats and _pv(cache) == pv_cache,
		"ennemi proche masqué par un tronc : le visible %d -> %d, le masqué %d -> %d" % [
		avant, _pv(visible), pv_cache, _pv(cache)])

	# La mêlée garde sa limite de hauteur.
	await _charger()
	var perche := _placer(0, Vector3(0.0, 2.1, -1.0))
	avant = await _lancer_sur("coup_rapide", perche)
	_verifier(_pv(perche) == avant,
		"coup rapide, ennemi 2,1 m plus haut : PV %d -> %d" % [avant, _pv(perche)])

	# Un coup dans le vide coûte sa mana : c'est voulu.
	await _charger()
	var loin := _placer(0, Vector3(0.0, 0.0, -20.0))
	var mana := _personnage().obtenir_mana()
	avant = await _lancer_sur("lancer_poignards", loin)
	var cout: int = Catalogue.obtenir_capacite("lancer_poignards")["cout_mana"]
	_verifier(_pv(loin) == avant and _personnage().obtenir_mana() == mana - cout,
		"hors de portée : PV %d -> %d, mana %d -> %d" % [
		avant, _pv(loin), mana, _personnage().obtenir_mana()])

	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


## Scène neuve : le joueur sur la plateforme, les ennemis immobiles et au loin.
func _charger() -> void:
	if _scene != null:
		_scene.free()
	_personnage().restaurer_tout()
	_scene = load("res://scenes/main.tscn").instantiate()
	root.add_child(_scene)
	# Sans la bulle : les squelettes écartés au loin doivent rester en scène.
	_scene.get_node("BulleEnnemis").set_physics_process(false)
	_joueur = _scene.get_node("Player")
	_combat = _joueur.get_node("CombatJoueur")
	await _attendre(0.5)
	_bloc(Vector3(4.0, 1.0, 4.0), Vector3(_joueur.global_position.x, ALTITUDE - 0.5,
		_joueur.global_position.z))
	_joueur.global_position.y = ALTITUDE + 0.05
	await _attendre(0.5)
	_ennemis = get_nodes_in_group("ennemis")
	for i in _ennemis.size():
		_ennemis[i].set_physics_process(false)
		_ennemis[i].global_position = _joueur.global_position + Vector3(80.0 + 3.0 * i, 0.0, 80.0)
	await _attendre(0.1)


## Place l'ennemi [param index] par rapport au joueur (-Z = devant).
func _placer(index: int, ecart: Vector3) -> CharacterBody3D:
	var ennemi: CharacterBody3D = _ennemis[index]
	ennemi.global_position = _joueur.global_position + ecart
	return ennemi


func _tronc(ecart: Vector3) -> void:
	_bloc(Vector3(0.8, 5.0, 0.8), _joueur.global_position + ecart + Vector3(0.0, 2.0, 0.0))


func _bloc(taille: Vector3, position: Vector3) -> void:
	var corps := StaticBody3D.new()
	var forme := CollisionShape3D.new()
	var boite := BoxShape3D.new()
	boite.size = taille
	forme.shape = boite
	corps.add_child(forme)
	_scene.add_child(corps)
	corps.global_position = position


## Lance la capacité et attend son effet. Renvoie les PV de [param ennemi] avant.
func _lancer_sur(id: String, ennemi: Node) -> int:
	await _attendre(0.1)
	var avant := _pv(ennemi)
	_verifier(_combat.lancer(id), "%s part" % id)
	await _attendre(2.0)
	return avant


func _personnage() -> Personnage:
	return root.get_node("Joueur").personnage


func _pv(ennemi: Node) -> int:
	return ennemi.personnage.obtenir_pv()


func _verifier(ok: bool, texte: String) -> void:
	print("[OK] " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


## Temps de JEU (images physiques), indépendant de la vitesse de la machine.
func _attendre(duree: float) -> void:
	for i in roundi(duree * Engine.physics_ticks_per_second):
		await physics_frame
	await process_frame
