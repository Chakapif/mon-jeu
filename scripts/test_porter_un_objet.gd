extends SceneTree
## =============================================================================
## test_porter_un_objet.gd — Un objet dans la main du bouclier : pris, posé, lancé, lâché
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_porter_un_objet.gd
## Un sol, un mur, le vrai héros, aucun lieu. Code 1 si échec.

const ObjetPorte := preload("res://scripts/lieux/objet_porte.gd")
const Porteur := preload("res://scripts/lieux/porteur.gd")
const Calques := preload("res://scripts/calques.gd")

var _heros: CharacterBody3D
var _combat: Node
var _porteur: Node
var _objet: Node3D
var _echecs := 0


## Là où un lieu attend l'objet.
class Support extends Node3D:
	var recu: Node3D

	func _ready() -> void:
		add_to_group(Porteur.SUPPORTS)

	func accepte(objet: Node3D) -> bool:
		return objet.sorte == "couronne"

	func place() -> Vector3:
		return global_position + Vector3.UP

	func recevoir(objet: Node3D) -> void:
		recu = objet
		objet.porteur.poser(place())


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print("[OK]    " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _lancer() -> void:
	root.get_node("Sauvegarde").actif = false
	await _preparer()
	await _tester_prendre()
	await _tester_lancer()
	await _tester_mur()
	await _tester_poser()
	await _tester_mort()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _preparer() -> void:
	var monde := Node3D.new()
	root.add_child(monde)
	current_scene = monde
	monde.add_child(_bloc(Vector3(80, 1, 80), Vector3(0, -0.5, 0)))
	monde.add_child(_bloc(Vector3(8, 6, 0.5), Vector3(0, 3, -5)))
	_heros = load("res://scenes/player.tscn").instantiate()
	monde.add_child(_heros)
	_combat = _heros.get_node("CombatJoueur")
	_objet = ObjetPorte.creer("couronne", MeshInstance3D.new())
	monde.add_child(_objet)
	_objet.se_poser(Vector3(0, 0, 1))
	await _images(30)


func _bloc(taille: Vector3, ou: Vector3) -> StaticBody3D:
	var corps := StaticBody3D.new()
	corps.collision_layer = Calques.DECOR
	var forme := CollisionShape3D.new()
	forme.shape = BoxShape3D.new()
	forme.shape.size = taille
	corps.add_child(forme)
	corps.position = ou
	return corps


func _images(nombre: int) -> void:
	for i in nombre:
		await physics_frame


func _attendre(quoi: Callable, secondes: float) -> bool:
	for i in roundi(secondes * 60.0):
		if quoi.call():
			return true
		await physics_frame
	return false


func _tourner(vers: Vector3) -> void:
	_heros.cap = atan2(vers.x, vers.z)


func _tester_prendre() -> void:
	print("-- prendre --")
	_verifier(_heros.get_node_or_null("Porteur") == null, "rien ne se porte : pas de porteur")
	_verifier(_combat.lancer("blocage") and _combat.bouclier_leve(), "le bouclier se lève")
	_porteur = Porteur.de(_heros)
	_verifier(Porteur.de(_heros) == _porteur, "un seul porteur par héros")
	_verifier(not _porteur.prendre(_objet), "bouclier levé, il n'a pas la main libre")
	_combat._bouclier = 0.0
	_combat._recharges.clear()
	await _images(2)
	_objet.zone.clic_droit()
	_verifier(_porteur.porte() == _objet and _objet.porteur == _porteur and not _objet.libre(), "un clic droit la met dans sa main")
	await _images(2)
	_verifier(_objet.global_position.distance_to(_heros.global_position) < 2.2, "elle suit sa main")
	_verifier(_combat.lancer("coup_puissant") or _combat.en_action(), "l'arme reste libre")
	await _attendre(_combat.mains_libres, 3.0)


func _tester_lancer() -> void:
	print("-- lancer --")
	_tourner(Vector3.BACK)
	var vu := []
	_porteur.lance.connect(func(_o: Node3D, arrivee: Vector3) -> void: vu.append(arrivee))
	_verifier(_combat.lancer("blocage") and not _combat.bouclier_leve(), "la touche du bouclier lance, elle ne protège plus")
	_verifier(_porteur.porte() == null and _objet.en_vol and vu.size() == 1, "elle vole, et on sait où elle tombera")
	_verifier(await _attendre(_objet.libre, 3.0), "elle retombe")
	var loin := _objet.global_position.distance_to(_heros.global_position)
	_verifier(absf(loin - float(_objet.fiche["lancer_m"])) < 1.0, "à %.1f m, %.1f m voulus" % [loin, _objet.fiche["lancer_m"]])
	_verifier(not vu.is_empty() and _objet.global_position.distance_to(vu[0]) < 0.2, "là où c'était annoncé")
	_verifier(_combat.recharge_restante("blocage") <= 0.0, "le bouclier n'a rien perdu")
	await _attendre(_combat.mains_libres, 3.0)
	_verifier(_combat.lancer("blocage") and _combat.bouclier_leve(), "la main libre, il se lève de nouveau")
	_combat._bouclier = 0.0


func _tester_mur() -> void:
	print("-- contre un mur --")
	_objet.se_poser(_heros.global_position + Vector3.FORWARD)
	_tourner(Vector3.FORWARD)
	await _attendre(_combat.mains_libres, 3.0)
	_verifier(_porteur.prendre(_objet) and _porteur.lancer(Vector3(0, 0, -12)), "lancée vers le mur")
	_verifier(await _attendre(_objet.libre, 3.0), "elle retombe")
	_verifier(_objet.global_position.z > -5.0 and _objet.global_position.y < 0.3, "à son pied, sans le traverser : %s" % _objet.global_position)


func _tester_poser() -> void:
	print("-- poser --")
	_objet.se_poser(_heros.global_position + Vector3.BACK)
	await _attendre(_combat.mains_libres, 3.0)
	_porteur.prendre(_objet)
	_verifier(_porteur.support_a_portee() == null, "aucun support ici")
	_porteur.poser()
	_verifier(_objet.libre() and _objet.global_position.distance_to(_heros.global_position) < 1.2, "à ses pieds")
	var support := Support.new()
	support.position = Vector3(1.5, 0, 0)
	current_scene.add_child(support)
	_porteur.prendre(_objet)
	_verifier(_porteur.support_a_portee() == support, "le support à portée la réclame")
	var touche: InputEventKey = InputMap.action_get_events("fouiller").filter(
		func(e: InputEvent) -> bool: return e is InputEventKey)[0].duplicate()
	touche.pressed = true
	Input.parse_input_event(touche)
	await _images(3)
	_verifier(support.recu == _objet and _objet.libre(), "F la pose dessus")
	support.queue_free()


func _tester_mort() -> void:
	print("-- arrachée, ou mort --")
	_objet.se_poser(_heros.global_position + Vector3.BACK)
	_porteur.prendre(_objet)
	_porteur.lacher(Vector3.BACK * 2.0)
	_verifier(_porteur.porte() == null and await _attendre(_objet.libre, 2.0), "un ennemi la lui arrache : elle tombe plus loin")
	_objet.se_poser(_heros.global_position + Vector3.BACK)
	await _attendre(_combat.mains_libres, 3.0)
	_porteur.prendre(_objet)
	_combat.tuer(true, "test")
	_verifier(await _attendre(_objet.libre, 2.0), "mort, il la lâche")
	_objet.prenable = false
	_verifier(not _porteur.prendre(_objet), "interdite par le lieu, elle ne se prend pas")
