extends SceneTree
## =============================================================================
## test_prendre_les_lances.gd — Une lance, une torche : faciles à viser, F les prend aussi
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_prendre_les_lances.gd
## Un sol, le vrai héros, une lance de fer plantée. Un clic sur le haut du manche la vise ;
## F la prend ; un essai raté (trop loin, mains prises, visée à côté) dit pourquoi au journal.

const ObjetPorte := preload("res://scripts/lieux/objet_porte.gd")
const Porteur := preload("res://scripts/lieux/porteur.gd")
const ToucheFouiller := preload("res://scripts/touche_fouiller.gd")
const Calques := preload("res://scripts/calques.gd")

var _heros: CharacterBody3D
var _echecs := 0
var _lignes: Array[String] = []


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print("[OK]    " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _lancer() -> void:
	root.get_node("Sauvegarde").actif = false
	root.get_node("Debug").ligne_notee.connect(func(ligne: String) -> void: _lignes.append(ligne))
	var monde := Node3D.new()
	root.add_child(monde)
	current_scene = monde
	var sol := StaticBody3D.new()
	sol.collision_layer = Calques.DECOR
	var forme := CollisionShape3D.new()
	forme.shape = BoxShape3D.new()
	forme.shape.size = Vector3(80, 1, 80)
	forme.position.y = -0.5
	sol.add_child(forme)
	monde.add_child(sol)
	_heros = load("res://scenes/player.tscn").instantiate()
	monde.add_child(_heros)
	var lance := ObjetPorte.creer("lance_orage", MeshInstance3D.new())
	var torche := ObjetPorte.creer("torche", MeshInstance3D.new())
	monde.add_child(lance)
	monde.add_child(torche)
	lance.se_poser(Vector3(0, 0, 1.5))
	torche.se_poser(Vector3(30, 0, 0))
	await _images(30)

	print("-- la boîte à cliquer --")
	for objet: Node3D in [lance, torche]:
		var boite: Vector3 = ((objet.zone.find_children("*", "CollisionShape3D", false, false)[0] as CollisionShape3D).shape as BoxShape3D).size
		_verifier(boite.x >= 1.2 and boite.y >= 1.5, "%s : une boîte de %s m, plus grande que l'objet fin" % [objet.sorte, boite])
		_verifier(_lignes.any(func(l: String) -> bool: return objet.sorte in l and "zone de" in l), "%s : au journal, avec sa zone" % objet.sorte)
	var boite_lance := (lance.zone.find_children("*", "CollisionShape3D", false, false)[0] as CollisionShape3D).shape as BoxShape3D
	var haut_du_manche := lance.global_position + Vector3.UP * (boite_lance.size.y - 0.6)
	var rayon := PhysicsRayQueryParameters3D.create(haut_du_manche + Vector3(0, 0, 6), haut_du_manche - Vector3(0, 0, 6), Calques.CLIC_PNJ)
	rayon.collide_with_areas = true
	var touche: Object = monde.get_world_3d().direct_space_state.intersect_ray(rayon).get("collider")
	_verifier(touche == lance.zone, "un clic sur le haut du manche, à %.1f m du sol, la vise" % haut_du_manche.y)

	print("-- F --")
	var porteur := Porteur.de(_heros)
	_heros.global_position = Vector3(0, 0.05, 0)
	await _images(5)
	_verifier(lance.zone.a_portee(), "contre elle, elle est à portée")
	await _appuyer_f()
	_verifier(porteur.porte() == lance, "F la prend")
	await _images(3)
	_verifier(porteur.consigne.visible and porteur.consigne.text == "F : la planter près du gardien",
		"lance en main, au-dessus du héros : « %s »" % porteur.consigne.text)
	_verifier(_lignes.any(func(l: String) -> bool: return "consigne en main" in l), "la consigne au journal")
	_lignes.clear()
	_verifier(not porteur.prendre(torche), "une lance en main, la torche ne se prend pas")
	_verifier(porteur.refus.begins_with("déjà") and _lignes.any(func(l: String) -> bool: return "pas pris" in l and "déjà" in l),
		"la raison au journal : %s" % porteur.refus)
	porteur.poser()
	await _images(30)
	_verifier(not porteur.consigne.visible, "posée, la consigne s'en va")
	_lignes.clear()
	_heros.global_position = Vector3(26, 0.05, 0)
	await _images(5)
	await _appuyer_f()
	_verifier(porteur.porte() == null and _lignes.any(func(l: String) -> bool: return "torche" in l and "trop loin" in l),
		"F trop loin de la torche : rien, et « trop loin » au journal")
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


# La vraie touche : _shortcut_input ne reçoit pas une InputEventAction.
func _appuyer_f() -> void:
	for presse: bool in [true, false]:
		var touche: InputEvent = InputMap.action_get_events("fouiller")[0].duplicate()
		touche.pressed = presse
		Input.parse_input_event(touche)
		for i in 6:
			await process_frame


func _images(nombre: int) -> void:
	for i in nombre:
		await physics_frame
