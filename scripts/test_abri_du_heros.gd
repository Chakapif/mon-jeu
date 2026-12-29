extends SceneTree
## Test automatique : le héros est-il à l'abri ? (abri_du_heros.gd). Se lance avec :
##   godot --headless -s res://scripts/test_abri_du_heros.gd
## Une seule question par pas de physique pour toute la foule, et toujours la bonne réponse.

var echecs := 0


class Faux extends Node3D:
	var rayon := 5.0
	var questions := 0
	func porte(point: Vector3) -> bool:
		questions += 1
		return global_position.distance_to(point) < rayon


func _initialize() -> void:
	_go()


func verifier(condition: bool, texte: String) -> void:
	print("  [%s] %s" % ["OK" if condition else "ECHEC", texte])
	if not condition:
		echecs += 1


func _poser(groupe: String, ou: Vector3) -> Faux:
	var faux := Faux.new()
	faux.add_to_group(groupe)
	root.add_child(faux)
	faux.global_position = ou
	return faux


func _go() -> void:
	await process_frame
	var abri: GDScript = load("res://scripts/abri_du_heros.gd")
	var heros := Node3D.new()
	root.add_child(heros)
	await physics_frame
	verifier(not abri.sur_les_iles(heros) and abri.batiments(heros).is_empty(), "aucune île, aucun bâtiment : dehors")
	await physics_frame
	var iles := _poser("iles_volantes", Vector3(100, 0, 0))
	var tour := _poser("batiments_ouverts", Vector3.ZERO)
	var donjon := _poser("batiments_ouverts", Vector3(3, 0, 0))
	var loin := _poser("batiments_ouverts", Vector3(50, 0, 0))
	for i in 20:
		abri.sur_les_iles(heros)
		abri.batiments(heros)
	verifier(iles.questions == 1 and tour.questions == 1 and loin.questions == 1, "vingt ennemis, une seule question chacun (%d, %d, %d)" % [
		iles.questions, tour.questions, loin.questions])
	verifier(abri.batiments(heros) == [tour, donjon], "les deux bâtiments où il est, dans l'ordre")
	heros.global_position = Vector3(50, 0, 0)
	verifier(abri.batiments(heros) == [loin] and not abri.sur_les_iles(heros), "il a bougé dans le même pas : nouvelle réponse")
	heros.global_position = Vector3(100, 0, 0)
	verifier(abri.sur_les_iles(heros) and abri.batiments(heros).is_empty(), "sur les îles, dans aucun bâtiment")
	iles.rayon = 0.0
	loin.rayon = 60.0
	await physics_frame
	verifier(not abri.sur_les_iles(heros) and abri.batiments(heros) == [loin], "au pas suivant, la question est reposée")
	# Une autre carte, le héros au même endroit et dans le même pas.
	loin.free()
	iles.free()
	var autre := Node3D.new()
	root.add_child(autre)
	autre.global_position = heros.global_position
	heros.free()
	var ailleurs := _poser("iles_volantes", Vector3(100, 0, 0))
	verifier(abri.batiments(autre).is_empty() and abri.sur_les_iles(autre), "une autre carte : rien ne reste de la précédente")
	ailleurs.free()
	verifier(not abri.sur_les_iles(autre), "les îles parties : il est au sol")
	print("\n%s" % ("TOUT EST OK" if echecs == 0 else "%d ECHEC(S)" % echecs))
	quit(1 if echecs > 0 else 0)
