extends SceneTree
## =============================================================================
## test_boss_final_barriere.gd — La barrière du Sorcier : sa taille, son signal, son éclatement
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_boss_final_barriere.gd
## La barrière seule, sans combat. Sans écran, on ne juge pas l'image.

const Barriere := preload("res://scripts/boss_final/ossature/barriere_neant.gd")
const RocheTaillee := preload("res://scripts/boss_final/decor/roche_taillee.gd")
const HAUTEUR := 6.0

var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


# Une forme fermée, qu'on voit de dehors : chaque arête sert à deux triangles, en sens contraires.
func _tester_les_eclats() -> void:
	print("\n=== Les éclats de roche ===")
	var formes := {}
	for graine in 12:
		var points: PackedVector3Array = RocheTaillee.maille(graine, 0.24).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var normales: PackedVector3Array = RocheTaillee.maille(graine, 0.24).surface_get_arrays(0)[Mesh.ARRAY_NORMAL]
		var aretes := {}
		var envers := 0
		for i in range(0, points.size(), 3):
			var dehors := (points[i + 2] - points[i]).cross(points[i + 1] - points[i])
			envers += int(dehors.dot(normales[i]) <= 0.0 or dehors.dot(points[i]) <= 0.0)
			for j in 3:
				aretes[[_arrondi(points[i + j]), _arrondi(points[i + (j + 1) % 3])]] = true
		var ouvertes := aretes.keys().filter(func(arete: Array) -> bool: return not aretes.has([arete[1], arete[0]]))
		formes[points.size()] = true
		if envers > 0 or not ouvertes.is_empty() or points.size() < 60:
			_verifier(false, "l'éclat %d : %d triangles à l'envers, %d arêtes ouvertes, %d points" % [graine, envers, ouvertes.size(), points.size()])
	_verifier(formes.size() > 3, "douze éclats fermés, de formes différentes")


func _arrondi(point: Vector3) -> Vector3i:
	return Vector3i((point * 5000.0).round())


func _lancer() -> void:
	_tester_les_eclats()
	var scene := Node3D.new()
	root.add_child(scene)
	current_scene = scene
	var barriere := Barriere.new()
	current_scene.add_child(barriere)
	_verifier(not barriere.visible and not barriere.a_parer, "au début, rien")

	print("\n=== Elle se dresse ===")
	barriere.dresser(HAUTEUR)
	_verifier(barriere.visible and not barriere.a_parer, "on la voit, et il n'y a rien à parer")
	await _secondes(0.6)
	_verifier(is_equal_approx(barriere._coque.scale.x, HAUTEUR * 0.75), "à la taille du corps en une demi-seconde (%.2f m de rayon)" % barriere._coque.scale.x)
	_verifier(is_equal_approx(barriere._coque.position.y, HAUTEUR / 2.0), "autour de son milieu")
	_verifier(barriere.find_children("*", "CollisionObject3D", true, false).is_empty(), "elle n'arrête personne")
	var eclats: int = barriere._coque.get_children().filter(func(image: Node) -> bool: return image is MultiMeshInstance3D) \
		.reduce(func(somme: int, image: MultiMeshInstance3D) -> int: return somme + image.multimesh.instance_count, 0)
	_verifier(eclats == int(ReglagesBossFinal.lire("decor")["barriere"]["eclats"]), "%d éclats tournent autour" % eclats)
	var avant: float = barriere._tourne
	await _secondes(0.5)
	_verifier(barriere._tourne > avant, "ils tournent")

	print("\n=== Elle devient à parer ===")
	barriere.jaunir(1.0)
	_verifier(barriere.a_parer, "le signal part tout de suite")
	await _secondes(0.2)
	_verifier(is_equal_approx(barriere._voile.get_shader_parameter("sacre"), 1.0) and is_equal_approx(barriere._eclat.get_shader_parameter("sacre"), 1.0),
		"en deux dixièmes, elle est toute dorée")
	await _secondes(0.9)
	_verifier(barriere.a_parer and absf(barriere._coque.scale.x - HAUTEUR * 0.75 * 1.15) < 0.01, "elle gonfle pendant une seconde, et le reste")

	print("\n=== Elle éclate ===")
	var nombre := current_scene.get_child_count()
	barriere.eclater(30.0)
	_verifier(not barriere.visible and not barriere.a_parer, "elle n'est plus là, et il n'y a plus rien à parer")
	_verifier(current_scene.get_child_count() == nombre + 1, "ses éclats volent")
	await _secondes(0.34)
	var reste: Node3D = current_scene.get_node("Eclatement")
	var coque: Node3D = reste.get_child(0)
	var lots := coque.find_children("*", "MultiMeshInstance3D", true, false)
	var eclat: ShaderMaterial = lots[0].material_override
	var projetes := 0
	for lot: MultiMeshInstance3D in lots:
		projetes += lot.multimesh.instance_count
	_verifier(projetes == eclats + int(ReglagesBossFinal.lire("decor")["barriere"]["eclats_projetes"]), "%d éclats partent, ceux qui tournaient compris" % projetes)
	# Les plus rapides : la même formule que dans barriere_eclat.gdshader.
	var vague: float = coque.global_basis.get_scale().x * (1.0 + float(eclat.get_shader_parameter("souffle")) * (float(eclat.get_shader_parameter("portee")) - 1.0))
	_verifier(vague > 28.0 and vague <= 30.01, "la vague atteint le bord de la dalle en un tiers de seconde (%.1f m)" % vague)
	_verifier(is_equal_approx(barriere._voile.get_shader_parameter("sacre"), 1.0) and is_zero_approx(barriere._voile.get_shader_parameter("souffle")), "la barrière garde sa propre matière")
	_verifier(is_equal_approx(barriere._eclat.get_shader_parameter("sacre"), 1.0) and is_zero_approx(barriere._eclat.get_shader_parameter("souffle")), "ses éclats aussi")
	await _secondes(1.0)
	_verifier(current_scene.get_child_count() == nombre, "puis il n'en reste rien")

	print("\n=== Au tour suivant ===")
	barriere.dresser(HAUTEUR * 1.5)
	_verifier(barriere.visible and not barriere.a_parer and is_zero_approx(barriere._voile.get_shader_parameter("sacre")), "elle repart noire et violette")
	await _secondes(0.6)
	_verifier(is_equal_approx(barriere._coque.scale.x, HAUTEUR * 1.5 * 0.75), "plus grande, comme lui")
	barriere.jaunir(1.0)
	barriere.effacer()
	_verifier(not barriere.visible and not barriere.a_parer, "retirée sans éclat, il n'y a rien à parer")

	print("\nTOUT EST OK" if _echecs == 0 else "\n%d ÉCHEC(S)" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _secondes(duree: float) -> void:
	await create_timer(duree, false, true).timeout
