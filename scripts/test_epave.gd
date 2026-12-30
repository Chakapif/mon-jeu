extends SceneTree
## =============================================================================
## test_epave.gd — L'épave du nord-ouest, dans la vraie carte d'essai
## =============================================================================
##   godot --headless --path . -s res://scripts/test_epave.gd
##
## Elle est posée là où ses réglages le disent, arrête le héros, et le fusil tombé dedans
## se prend avec F depuis le point d'arrivée de sa fiche : la façon de jouer « soldat »
## commence. Rendue, le fusil reparaît. Sur la carte de jeu, rien.

const Cartes := preload("res://scripts/cartes.gd")
const FICHE := "res://scripts/bdd/data/fiches_essais/epave.json"

var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("[OK]    " if condition else "[ECHEC] ") + texte)
	_echecs += int(not condition)


func _physique(n: int) -> void:
	for i in n:
		await physics_frame


func _lancer() -> void:
	print("=== L'épave ===")
	Catalogue.choisir_reglages("essai")
	var carte: Node = (load(Cartes.CARTES["essai"]["scene"]) as PackedScene).instantiate()
	root.add_child(carte)
	current_scene = carte
	await _physique(20)
	var epave: Node3D = carte.get_node_or_null("Essais/Epave")
	_verifier(epave != null, "posée sous Essais")
	if epave == null:
		quit(1)
		return
	var reglages: Dictionary = epave.reglages
	var place := Vector3(reglages["place"][0], reglages["place"][1], reglages["place"][2])
	_verifier(epave.global_position.distance_to(place) < 0.01, "à la place de ses réglages %s" % place)
	for piece: String in ["Coque", "Verre", "Terre", "Sol", "Debris", "Feux"]:
		_verifier(epave.find_child(piece, true, false) is MeshInstance3D, "le modèle a sa pièce « %s »" % piece)
	_verifier(epave.get_node("Corps").get_child_count() == epave.DURES.size(), "la coque, la coupole et la terre arrêtent le héros")

	# Un rayon tombé sur la coupole s'arrête sur elle, pas sur l'herbe.
	var espace := epave.get_world_3d().direct_space_state
	var dessus := epave.global_position + Vector3.UP * 10.0
	var rayon := PhysicsRayQueryParameters3D.create(dessus, dessus + Vector3.DOWN * 20.0, 1)
	var touche := espace.intersect_ray(rayon)
	_verifier(not touche.is_empty() and touche["collider"] == epave.get_node("Corps"), "le dessus de l'épave est dur")

	var joueur: CharacterBody3D = carte.get_node("Player")
	var facons: Node = carte.get_node_or_null("FaconsDeJouer")
	_verifier(facons != null, "les façons de jouer sont là")
	_verifier(epave.fusil.visible and epave.zone.texte.call() == "prendre le fusil", "le fusil est dans l'épave")

	# Loin : rien. Au point d'arrivée de la fiche : à portée.
	joueur.global_position = place + Vector3(30, 1, 30)
	await _physique(5)
	_verifier(not epave.zone.a_portee(), "loin, il n'est pas à portée")
	var lieu: Array = JSON.parse_string(FileAccess.get_file_as_string(FICHE))["lieu"]
	joueur.global_position = Vector3(lieu[0], lieu[1], lieu[2])
	joueur.velocity = Vector3.ZERO
	await _physique(30)
	print("        du héros au fusil : %.2f m" % joueur.global_position.distance_to(epave.zone.global_position))
	_verifier(epave.zone.a_portee(), "depuis le point d'arrivée de la fiche, il est à portée")

	# F le prend.
	for enfonce: bool in [true, false]:
		var e := InputEventKey.new()
		e.keycode = KEY_F
		e.physical_keycode = KEY_F
		e.pressed = enfonce
		root.push_input(e)
		await process_frame
	await _physique(3)
	_verifier(facons != null and facons.en_cours == "soldat", "F : la façon « soldat » commence (%s)" % (facons.en_cours if facons else "?"))
	_verifier(not epave.fusil.visible and epave.zone.texte.call() == "", "le fusil n'est plus dans l'épave")
	if facons != null:
		facons.rendre("test")
	await _physique(3)
	_verifier(epave.fusil.visible, "le héros revenu, le fusil reparaît")

	carte.queue_free()
	await _physique(3)

	print("\n-- Carte de jeu --")
	Catalogue.choisir_reglages("")
	_verifier(not Catalogue.systeme_actif("epave"), "le système est éteint sur la carte de jeu")

	print("\n%s" % ("TOUT EST OK" if _echecs == 0 else "%d ECHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)
