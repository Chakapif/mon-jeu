extends SceneTree
## =============================================================================
## test_elephant_chemin.gd — L'éléphant suit le calcul de chemin commun
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_elephant_chemin.gd
## Système « elephant_chemin_commun », sur la carte d'essai. Une dalle dans le ciel, un
## gros bloc entre l'éléphant et le héros : il en fait le tour et charge, avec bien moins
## de calculs de route qu'avant.

const Cartes := preload("res://scripts/cartes.gd")
const Apparition := preload("res://scripts/apparition.gd")
const SYSTEME := "elephant_chemin_commun"
const DALLE := Vector3(0, 80, 0)
const TAILLE_DALLE := Vector3(70, 1, 70)
const BLOC := Vector3(10, 6, 4)
const LUI := Vector3(0, 0.1, -20)
const HEROS := Vector3(0, 0.05, 20)
const LIMITE_S := 40.0


## La vraie carte des chemins, et le nombre de routes qu'on lui demande.
class Compteur extends Node:
	var vraie: Node
	var routes := 0
	func chemin(de: Vector3, a: Vector3) -> PackedVector3Array:
		routes += 1
		return vraie.chemin(de, a)
	func est_prete() -> bool:
		return vraie.est_prete()
	func par_un_passage(route: PackedVector3Array) -> bool:
		return vraie.par_un_passage(route)


var _echecs := 0
var _scene: Node3D
var _joueur: CharacterBody3D
var _elephant: CharacterBody3D
var _compteur := Compteur.new()


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("[OK]    " if condition else "[ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _lancer() -> void:
	print("=== L'éléphant et le chemin commun ===")
	for carte: String in ["jeu", "jeanzantest"]:
		Catalogue.choisir_reglages(Cartes.CARTES[carte]["reglages"])
		_verifier(not Catalogue.systeme_actif(SYSTEME), "carte « %s » : éteint" % carte)
	await _ouvrir()
	_verifier(Catalogue.systeme_actif(SYSTEME), "carte d'essai : allumé")

	var commun := await _faire_le_tour()
	_verifier(_elephant._route_commune, "sa route est celle de tous les ennemis")
	_verifier(commun["duree_s"] > 0.0, "il fait le tour du bloc et annonce sa charge en %.1f s, %d routes calculées" % [
		commun["duree_s"], commun["routes"]])
	_la_route_et_son_but()
	await _apres_une_charge()

	Catalogue.forcer_systeme(SYSTEME, false)
	var avant := await _faire_le_tour()
	_verifier(not _elephant._route_commune, "éteint : sa conduite d'avant")
	_verifier(commun["routes"] * 3 <= avant["routes"], "routes calculées : %d, contre %d avant" % [
		commun["routes"], avant["routes"]])
	_verifier(avant["duree_s"] <= 0.0 or commun["duree_s"] <= avant["duree_s"] * 1.25,
		"aussi vite qu'avant : %.1f s, contre %.1f s" % [commun["duree_s"], avant["duree_s"]])
	_elephant.free()
	_compteur.free()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


# La dalle et le bloc sont là avant que la carte des chemins lise le décor.
func _ouvrir() -> void:
	_scene = load(Cartes.CARTES["essai"]["scene"]).instantiate()
	for nom: String in ["EvenementManche", "DragonVolant", "BossDragon", "BulleEnnemis", "Ennemis"]:
		var noeud := _scene.find_child(nom, true, false)
		if noeud != null:
			noeud.free()
	_boite(DALLE + Vector3.DOWN * 0.5, TAILLE_DALLE)
	_boite(DALLE + Vector3.UP * BLOC.y / 2.0, BLOC)
	root.add_child(_scene)
	current_scene = _scene
	await _images(10)
	_joueur = _scene.get_node("Player")
	_joueur.set_physics_process(false)  # c'est le test qui le place
	root.get_node("Joueur").personnage.invulnerable = true
	for ennemi in get_nodes_in_group("ennemis"):
		ennemi.process_mode = Node.PROCESS_MODE_DISABLED


func _boite(centre: Vector3, taille: Vector3) -> void:
	var corps := StaticBody3D.new()
	var forme := CollisionShape3D.new()
	forme.shape = BoxShape3D.new()
	forme.shape.size = taille
	corps.add_child(forme)
	corps.position = centre
	_scene.add_child(corps)


func _faire_le_tour() -> Dictionary:
	if is_instance_valid(_elephant):
		_elephant.free()
	_joueur.global_position = DALLE + HEROS
	_joueur.velocity = Vector3.ZERO
	_elephant = Apparition.creer("elephant_guerre")
	_elephant.position = DALLE + LUI
	_elephant.set_meta("poste_bulle", true)  # il ne revient pas
	_scene.add_child(_elephant)
	for archer: Node in _elephant.equipage:
		archer.free()
	_elephant.equipage.clear()
	_compteur.vraie = _elephant._navigation
	_elephant._navigation = _compteur
	var images := 0
	while not _compteur.est_prete() and images < 60 * 120:
		await physics_frame
		images += 1
	_verifier(_compteur.est_prete(), "la carte des chemins des gros est prête")
	_compteur.routes = 0
	_elephant._changer_etat(_elephant.Etat.POURSUITE)
	for image in roundi(LIMITE_S * 60.0):
		if _elephant.charge == _elephant.Charge.ANNONCE:
			return {"duree_s": image / 60.0, "routes": _compteur.routes}
		await physics_frame
	return {"duree_s": 0.0, "routes": _compteur.routes}


# « Un chemin mène au héros » ne vaut que pour une route faite vers lui.
func _la_route_et_son_but() -> void:
	var ici: Vector3 = _joueur.global_position
	_elephant.route.refaire()
	_elephant.route.direction(0.0, ici)
	_verifier(_elephant.route.mene_a(ici, 5.0), "la route faite vers le héros mène au héros")
	_verifier(not _elephant.route.mene_a(ici + Vector3(-40.0, 0.0, -40.0), 5.0),
		"elle ne compte pas pour un autre but")


func _apres_une_charge() -> void:
	_elephant.route._age = 0.0
	_elephant.charge = _elephant.Charge.SONNE
	_elephant._temps = 0.01
	_elephant._poursuivre_la_charge(0.02)
	_verifier(_elephant.charge == _elephant.Charge.AUCUNE and _elephant.route._age == INF,
		"sonné puis debout : sa route est à refaire")
	await physics_frame


func _images(nombre: int) -> void:
	for i in nombre:
		await physics_frame
