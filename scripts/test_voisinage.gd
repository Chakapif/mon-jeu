extends SceneTree
## Test automatique : l'écart entre ennemis (voisinage.gd). Se lance avec :
##   godot --headless -s res://scripts/test_voisinage.gd
## Ranger la foule par cases doit donner la même poussée que comparer chacun à tous.

var echecs := 0


class Faux extends Node3D:
	var vivant := true
	func est_vivant() -> bool:
		return vivant


func _initialize() -> void:
	_go()


func verifier(condition: bool, texte: String) -> void:
	print("  [%s] %s" % ["OK" if condition else "ECHEC", texte])
	if not condition:
		echecs += 1


# La règle d'origine, chacun comparé à tous.
func _comparer_a_tous(ennemi: Node3D, foule: Array, ecart_voulu: float) -> Vector3:
	var poussee := Vector3.ZERO
	for voisin: Faux in foule:
		if voisin == ennemi or not voisin.est_vivant():
			continue
		var ecart := ennemi.global_position - voisin.global_position
		ecart.y = 0.0
		var distance := ecart.length()
		if distance >= ecart_voulu:
			continue
		if distance < 0.01:
			ecart = Vector3.RIGHT.rotated(Vector3.UP, float(ennemi.get_instance_id() % 628) / 100.0)
		poussee += ecart.normalized() * (1.0 - distance / ecart_voulu)
	return poussee


func _go() -> void:
	await process_frame
	var voisinage: GDScript = load("res://scripts/voisinage.gd")
	verifier(voisinage != null, "voisinage.gd existe")
	if voisinage == null:
		quit(1)
		return
	var hasard := RandomNumberGenerator.new()
	hasard.seed = 5
	var foule := []
	for i in 150:
		var faux := Faux.new()
		faux.vivant = i % 10 != 0
		root.add_child(faux)
		faux.add_to_group("ennemis")
		# De part et d'autre de zéro, à deux hauteurs.
		faux.global_position = Vector3(hasard.randf_range(-6.0, 6.0), float(i % 2) * 3.0, hasard.randf_range(-6.0, 6.0))
		foule.append(faux)
	# À l'écart : dans la foule, les autres voisins peuvent annuler leur poussée.
	foule[1].global_position = Vector3(20.0, 0.0, -3.0)
	foule[2].global_position = Vector3(20.0, 0.0, -3.0)
	await physics_frame
	verifier(_pareil(voisinage, foule), "150 ennemis serrés, 15 morts, 2 au même endroit : même poussée qu'avant")
	verifier(voisinage.poussee(foule[1], 1.0).length() > 0.5, "deux ennemis au même endroit se séparent")

	for faux: Faux in foule:
		faux.global_position += Vector3(hasard.randf_range(-2.0, 2.0), 0.0, 40.0)
	await physics_frame
	verifier(_pareil(voisinage, foule), "la foule bouge : les cases suivent au pas suivant")

	foule[3].vivant = false
	foule[4].remove_from_group("ennemis")
	foule[4].free()
	foule.remove_at(4)
	await physics_frame
	verifier(_pareil(voisinage, foule), "un mort et un disparu ne poussent plus")

	var seul := Faux.new()
	root.add_child(seul)
	seul.global_position = Vector3(500.0, 0.0, 500.0)
	verifier(voisinage.poussee(seul, 1.0) == Vector3.ZERO, "seul, rien ne le pousse")

	print("\n%s" % ("TOUT EST OK" if echecs == 0 else "%d ECHEC(S)" % echecs))
	quit(mini(echecs, 1))


func _pareil(voisinage: GDScript, foule: Array) -> bool:
	for faux: Faux in foule:
		if faux.vivant and voisinage.poussee(faux, 1.0).distance_to(_comparer_a_tous(faux, foule, 1.0)) > 0.0005:
			print("    écart sur %s : %s au lieu de %s" % [faux.global_position, voisinage.poussee(faux, 1.0), _comparer_a_tous(faux, foule, 1.0)])
			return false
	return true
