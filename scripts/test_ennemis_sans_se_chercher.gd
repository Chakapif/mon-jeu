extends SceneTree
## =============================================================================
## test_ennemis_sans_se_chercher.gd — Les ennemis se traversent sans se regarder
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_ennemis_sans_se_chercher.gd
## Leur masque ignore leur couche (calques.gd), au lieu d'une exclusion par paire. Rien ne
## doit changer : ils se traversent, un marchand et un mur les arrêtent, un tir les touche.
## Et un ennemi disparu ne reste pas dans la liste du héros.

const Cartes := preload("res://scripts/cartes.gd")
const Calques := preload("res://scripts/calques.gd")
const Apparition := preload("res://scripts/apparition.gd")
const Projectile := preload("res://scripts/projectile.gd")
const DALLE := Vector3(0, 300, 0)  # dans le ciel : rien d'autre ne gêne
const SORTES := ["squelette_guerrier", "gobelin_voleur", "elephant_guerre", "infernal"]

var _echecs := 0
var _joueur: CharacterBody3D


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("[OK]    " if condition else "[ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _lancer() -> void:
	print("=== Les ennemis se traversent sans se chercher ===")
	root.get_node("Sauvegarde").actif = false
	for carte: String in ["jeu", "essai"]:
		Catalogue.choisir_reglages(Cartes.CARTES[carte]["reglages"])
		change_scene_to_file(Cartes.CARTES[carte]["scene"])
		while current_scene == null or current_scene.scene_file_path != Cartes.CARTES[carte]["scene"]:
			await process_frame
		await _images(10)
		_joueur = current_scene.get_node("Player")
		_joueur.set_physics_process(false)
		_joueur.global_position = DALLE + Vector3(0, 0.1, 25)
		_boite(DALLE + Vector3.DOWN * 0.5, Vector3(80, 1, 80))
		await _images(2)
		print("-- Carte « %s » --" % carte)
		await _se_traversent()
		await _arretes()
	_les_masques()
	await _heros_sans_les_disparus()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _boite(centre: Vector3, taille: Vector3) -> StaticBody3D:
	var corps := StaticBody3D.new()
	var forme := CollisionShape3D.new()
	forme.shape = BoxShape3D.new()
	forme.shape.size = taille
	corps.add_child(forme)
	corps.position = centre
	current_scene.add_child(corps)
	return corps


# Sans son script de combat : c'est le test qui le fait avancer.
func _poser(id: String, ou: Vector3) -> CharacterBody3D:
	var ennemi := Apparition.creer(id)
	ennemi.position = DALLE + ou + Vector3.UP * 0.05
	ennemi.set_meta("poste_bulle", true)
	current_scene.add_child(ennemi)
	ennemi.set_physics_process(false)
	return ennemi


# Mètres parcourus vers +X en une seconde, à 5 m/s.
func _pousser(corps: CharacterBody3D) -> float:
	var depart := corps.global_position.x
	for i in 60:
		corps.velocity = Vector3(5.0, 0.0, 0.0)
		corps.move_and_slide()
		await physics_frame
	return corps.global_position.x - depart


func _se_traversent() -> void:
	var fixes: Array[Node] = []
	for i in 3:
		fixes.append(_poser("squelette_guerrier", Vector3(1.0 + i, 0, 0)))
	var marcheur := _poser("squelette_guerrier", Vector3(-1, 0, 0))
	await _images(2)
	var fait := await _pousser(marcheur)
	_verifier(fait > 4.8, "un squelette en traverse trois : %.1f m en 1 s" % fait)
	var tir := PhysicsRayQueryParameters3D.create(DALLE + Vector3(1, 1, 5), DALLE + Vector3(1, 1, -5), Projectile.MASQUE_JOUEUR)
	var touche := current_scene.get_world_3d().direct_space_state.intersect_ray(tir)
	_verifier(touche.get("collider") == fixes[0], "un tir du héros touche toujours un ennemi")
	for corps in fixes + [marcheur]:
		corps.queue_free()
	await _images(2)


func _arretes() -> void:
	var amis := get_nodes_in_group("pnj_amicaux")
	_verifier(not amis.is_empty() and amis.all(func(a: Node) -> bool:
		return not a is PhysicsBody3D or a.collision_layer & Calques.PERSONNAGES != 0 and a.collision_layer & Calques.AMICAUX != 0),
		"%d amicaux sur les deux couches" % amis.size())
	var ami: CharacterBody3D = load("res://scenes/pnj.tscn").instantiate()
	ami.set_script(null)
	ami.collision_layer = load("res://scenes/pnj_amical.tscn").instantiate().collision_layer
	ami.position = DALLE + Vector3(2, 0.05, 10)
	current_scene.add_child(ami)
	var mur := _boite(DALLE + Vector3(2.5, 1.5, 14), Vector3(1, 3, 4))
	for lieu: Array in [["un amical", 10.0], ["un mur", 14.0]]:
		var marcheur := _poser("squelette_guerrier", Vector3(0, 0, lieu[1]))
		await _images(2)
		var fait := await _pousser(marcheur)
		_verifier(fait < 2.0, "%s arrête un squelette : %.1f m en 1 s" % [lieu[0], fait])
		marcheur.queue_free()
	ami.queue_free()
	mur.queue_free()
	await _images(2)


func _les_masques() -> void:
	for id: String in SORTES:
		var ennemi := Apparition.creer(id)
		_verifier(ennemi.collision_layer == Calques.PERSONNAGES and ennemi.collision_mask & Calques.PERSONNAGES == 0
			and ennemi.collision_mask & Calques.AMICAUX != 0 and ennemi.collision_mask & Calques.DECOR != 0,
			"%s : couche %d, masque %d" % [id, ennemi.collision_layer, ennemi.collision_mask])
		ennemi.free()


func _heros_sans_les_disparus() -> void:
	var avant := _joueur.get_collision_exceptions().size()
	var corps: Array[Node] = []
	for i in 10:
		corps.append(_poser("squelette_guerrier", Vector3(-20.0 + i, 0, -10)))
	await _images(5)
	var pendant := _joueur.get_collision_exceptions().size()
	_verifier(pendant == avant + 10, "le héros traverse les dix nouveaux : %d puis %d" % [avant, pendant])
	_verifier(corps.all(func(c: PhysicsBody3D) -> bool: return c.get_collision_exceptions().size() <= 1),
		"un ennemi n'exclut plus que le héros")
	for un in corps:
		un.queue_free()
	await _images(5)
	_verifier(_joueur.get_collision_exceptions().size() == avant, "disparus, il les oublie : %d" % _joueur.get_collision_exceptions().size())


func _images(nombre: int) -> void:
	for i in nombre:
		await physics_frame
