extends SceneTree
## =============================================================================
## test_arbres_arretent.gd — Un arbre arrête les tirs et les personnages
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_arbres_arretent.gd
##
## Chaque attaque est jouée deux fois sur le même terrain dégagé : sans arbre
## (elle doit blesser, sinon le test ne prouve rien), puis avec un arbre de la
## forêt posé entre le tireur et sa cible (elle ne doit plus blesser).

const Explosion := preload("res://scripts/explosion.gd")
## Terrain plat et dégagé : le passage entre le départ et la porte.
const ICI := Vector3(24.0, 0.05, -4.0)
const AXE := Vector3(0.986, 0.0, -0.164)

var _scene: Node3D
var _joueur: CharacterBody3D
var _combat: Node
var _arbre: Node3D
var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Les arbres arrêtent les tirs ===")
	for avec_arbre in [false, true]:
		print("-- %s arbre" % ("avec un" if avec_arbre else "sans"))
		await _charger(avec_arbre)
		for id in ["lancer_poignards", "boule_de_feu"]:
			for guide in [false, true]:
				await _tir_du_joueur(id, guide, avec_arbre)
		await _explosion(avec_arbre)
		await _vue_du_joueur(avec_arbre)
		for id in ["squelette_arbaletrier", "squelette_mage_feu", "squelette_mage_foudre"]:
			await _tir_ennemi(id, avec_arbre)
		if avec_arbre:
			await _marche()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _charger(avec_arbre: bool) -> void:
	if _scene != null:
		_scene.free()
	_scene = load("res://scenes/main.tscn").instantiate()
	_scene.get_node("BulleEnnemis").free()
	for e in _scene.get_node("Ennemis").get_children():
		e.free()
	_arbre = null
	if avec_arbre:
		_arbre = _scene.get_node("DecorsForest/Tree_25").duplicate()
		_arbre.name = "ArbreDeTest"
		_arbre.position = ICI + AXE * 5.0
	root.add_child(_scene)
	if _arbre != null:
		_scene.add_child(_arbre)
	_joueur = _scene.get_node("Player")
	_combat = _joueur.get_node("CombatJoueur")
	await _images(10)


func _placer_joueur() -> void:
	call_group("projectiles_ennemis", "queue_free")
	call_group("projectiles_joueur", "queue_free")
	_joueur.global_position = ICI
	_joueur.velocity = Vector3.ZERO
	root.get_node("Joueur").personnage.restaurer_tout()
	await _images(5)


## Un ennemi immobile, à 9 m du joueur : de l'autre côté de l'arbre.
func _poser(id: String) -> Node3D:
	var e: Node3D = load("res://scenes/ennemi.tscn").instantiate()
	e.id_pnj = id
	e.position = ICI + AXE * 9.0
	_scene.get_node("Ennemis").add_child(e)
	# Pas process_mode : il retirerait aussi le corps de la physique.
	e.set_physics_process(false)
	e.reapparition = 0.0
	await _images(3)
	return e


## Poignard ou boule de feu, tirés par le code du jeu ; « guide » : le tir suit
## la cible désignée.
func _tir_du_joueur(id: String, guide: bool, avec_arbre: bool) -> void:
	await _placer_joueur()
	var e := await _poser("squelette_guerrier")
	var pv: int = e.personnage.obtenir_pv()
	_combat._en_cours = Catalogue.obtenir_capacite(id).duplicate()
	_combat._cible = e
	_combat._cible_designee = guide
	_combat._tirer()
	await _images(90)
	_juger("%s%s" % [id, " guidé" if guide else ""], e.personnage.obtenir_pv() < pv, avec_arbre)
	e.free()


## La boule éclate du côté du joueur : le souffle ne passe pas le tronc.
func _explosion(avec_arbre: bool) -> void:
	await _placer_joueur()
	var e := await _poser("squelette_guerrier")
	var pv: int = e.personnage.obtenir_pv()
	Explosion.declencher(_scene, ICI + AXE * 2.0 + Vector3.UP, 8.0, 10, "ennemis")
	await _images(3)
	_juger("explosion", e.personnage.obtenir_pv() < pv, avec_arbre)
	e.free()


## « Pas de vue » du ciblage, visée automatique et foudre.
func _vue_du_joueur(avec_arbre: bool) -> void:
	await _placer_joueur()
	var e := await _poser("squelette_guerrier")
	var capacite: Dictionary = Catalogue.obtenir_capacite("lancer_poignards")
	var refus: String = _combat._refus_de_visee(e, capacite)
	_verifier(refus == ("Pas de vue" if avec_arbre else ""), "cible désignée : « %s »" % refus)
	_verifier(_combat._peut_viser(e, capacite) != avec_arbre,
		"visée automatique : %s" % ("cible ignorée" if avec_arbre else "cible prise"))
	var pv: int = e.personnage.obtenir_pv()
	_combat._en_cours = Catalogue.obtenir_capacite("foudre").duplicate()
	_combat._cible = e
	_combat._cible_designee = true
	_combat._tourner_vers(e.global_position - _joueur.global_position)
	_combat._foudroyer()
	await _images(3)
	_juger("foudre", e.personnage.obtenir_pv() < pv, avec_arbre)
	e.free()


## Flèche et sorts des squelettes.
func _tir_ennemi(id: String, avec_arbre: bool) -> void:
	await _placer_joueur()
	var e := await _poser(id)
	e._cible = _joueur
	_verifier(e._voit_sa_cible() != avec_arbre,
		"%s : %s le joueur" % [id, "ne voit pas" if avec_arbre else "voit"])
	var pv: int = _combat.stats.pv_courants
	e._tirer()
	await _images(90)
	_juger("tir de %s" % id, _combat.stats.pv_courants < pv, avec_arbre)
	e.free()


func _marche() -> void:
	await _placer_joueur()
	var e := await _poser("squelette_guerrier")
	_verifier(_joueur.test_move(_joueur.global_transform, AXE * 8.0), "le joueur bute sur l'arbre")
	_verifier(e.test_move(e.global_transform, -AXE * 8.0), "un squelette bute sur l'arbre")
	e.free()


func _juger(nom: String, blesse: bool, avec_arbre: bool) -> void:
	_verifier(blesse != avec_arbre, "%s : %s" % [nom, "blesse" if blesse else "arrêté"])


func _images(nombre: int) -> void:
	for i in nombre:
		await physics_frame


func _verifier(ok: bool, texte: String) -> void:
	print("  [OK] " if ok else "  [ECHEC] ", texte)
	if not ok:
		_echecs += 1
