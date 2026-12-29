extends SceneTree
## =============================================================================
## test_boss_final_sol.gd — La matière des dalles du Néant, et leurs bords
## =============================================================================
##   godot --headless --path . -s res://scripts/test_boss_final_sol.gd
## Une dalle seule, puis deux, sans carte ni combat. Sans écran, on ne juge pas l'image.

const Dalle := preload("res://scripts/gestes/dalle.gd")
const DeuxDalles := preload("res://scripts/gestes/deux_dalles.gd")
const SolNeant := preload("res://scripts/boss_final/decor/sol_neant.gd")
const RocheTaillee := preload("res://scripts/boss_final/decor/roche_taillee.gd")
const FEU := Color("#ff6a1f")

var _echecs := 0
## La taille du vrai combat.
var _rayon := float(ReglagesBossFinal.lire("sorcier")["terrain"]["rayon_dalle_m"])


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
	var nue := _poser_une_dalle()
	var dalle := _poser_une_dalle()
	var sol: Node = SolNeant.habiller_une(dalle)
	await _images(3)
	print("\n=== La dalle ===")
	_verifier(is_equal_approx(dalle.surface(), nue.surface()) and _formes(dalle) == _formes(nue), "même sol et même collision qu'une dalle nue")
	var matieres := _matieres_de(dalle)
	_verifier(matieres.size() == 1 and matieres[0] is ShaderMaterial, "une seule matière pour toute la dalle")
	var manquent: Array = SolNeant.IMAGES.keys().filter(func(nom: String) -> bool: return matieres[0].get_shader_parameter(nom) == null)
	_verifier(manquent.is_empty(), "toutes ses images %s" % [manquent])
	_tester_la_taille(dalle, _rayon)
	var grande := _poser_une_dalle(_rayon * 1.4)
	SolNeant.habiller_une(grande)
	_tester_la_taille(grande, _rayon * 1.4)
	var grains := float(grande.get_node("Poussiere").amount) / float(dalle.get_node("Poussiere").amount)
	_verifier(absf(grains - 1.4) < 0.05, "une dalle plus grande perd autant de poussière par mètre de bord (%.2f fois plus)" % grains)
	grande.queue_free()

	print("\n=== Le secteur d'un esprit ===")
	var case := Vector2i(2, 2)
	dalle.peindre(case, FEU)
	var peinte: ShaderMaterial = dalle._images[case].material_override
	_verifier(peinte != matieres[0] and peinte.get_shader_parameter("element") == FEU, "la pierre prend sa couleur")
	_verifier(peinte.get_shader_parameter("couleur_bord") == matieres[0].get_shader_parameter("couleur_bord"), "le bord des trous reste violet")
	dalle.peindre(case, Color.BLACK)
	_verifier(dalle._images[case].material_override == matieres[0], "puis elle redevient comme avant")

	print("\n=== Un trou ===")
	var bords: SubViewport = sol._bords
	var poussiere: CPUParticles3D = dalle.get_node("Poussiere")
	var avant := poussiere.emission_points.size()
	var vu: Array = bords._vu.duplicate()
	dalle.effacer(Dalle.rectangle(Vector3.ZERO, Vector3.BACK, 6.0, 6.0))
	await _images(3)
	_verifier(bords._vu != vu, "l'image des bords est refaite")
	_verifier(poussiere.emission_points.size() > avant, "la poussière tombe aussi de ce trou (%d places, puis %d)" % [avant, poussiere.emission_points.size()])
	var au_dessus := Array(poussiere.emission_points).filter(func(point: Vector3) -> bool: return dalle.porte(point))
	_verifier(au_dessus.is_empty(), "jamais au milieu du sol")
	vu = bords._vu.duplicate()
	await _images(5)
	_verifier(bords._vu == vu and bords.render_target_update_mode != SubViewport.UPDATE_ALWAYS, "rien n'est refait tant que le sol ne change pas")
	dalle.cacher_autour(Vector3(15, 0, 15), 4.0)
	await _images(3)
	_verifier(bords._vu != vu, "une case cachée compte comme un trou")

	dalle.queue_free()
	await _images(2)
	_verifier(not is_instance_valid(sol) and not is_instance_valid(poussiere), "tout part avec la dalle")
	await _tester_l_abri()
	print("\n%s" % ("TOUT EST OK" if _echecs == 0 else "%d ECHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


# L'image des bords couvre toute la dalle, et le bruit de son bord tient dans sa portée.
func _tester_la_taille(dalle: Dalle, rayon: float) -> void:
	var matiere: ShaderMaterial = _matieres_de(dalle)[0]
	var etendue: float = matiere.get_shader_parameter("etendue")
	_verifier(etendue > 2.0 * rayon and etendue < 2.0 * rayon + 3.0, "dalle de %.0f m : l'image des bords la couvre (%.0f m)" % [2.0 * rayon, etendue])
	_verifier(float(matiere.get_shader_parameter("portee_bord")) > float(matiere.get_shader_parameter("effrite_m")), "et voit le vide d'assez loin pour l'effritement")


func _tester_l_abri() -> void:
	print("\n=== L'abri avant une bascule ===")
	var reglages: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://scripts/bdd/data/gestes/bascule.json"))
	reglages["etoiles"] = 0
	var dalles := DeuxDalles.new(reglages)
	root.add_child(dalles)
	dalles.eclairer()
	_verifier(dalles._lueur.material_override is StandardMaterial3D, "sans ce sol, la lueur du geste d'essai ne change pas")
	dalles.eteindre()
	SolNeant.habiller(dalles)
	for tour in 2:
		dalles.eclairer()
		for i in 3:
			await physics_frame
		var lueur: ShaderMaterial = dalles._lueur.material_override
		var dessous: Node = dalles.bas.get_node("SolNeant")
		var dessus: Node = dalles.haut.get_node("SolNeant")
		_verifier(lueur.get_shader_parameter("bords") == dessous._bords.get_texture() and lueur.get_shader_parameter("dessus") == dessus._bords.get_texture(),
			"%d bascule : la bonne dalle en bas, la bonne au-dessus" % tour)
		_verifier(lueur.get_shader_parameter("force") != null, "elle bat")
		var ici := Vector3(7, 0, 4)       # le même endroit, vu de chaque dalle
		var en_face: Vector3 = dalles.haut.to_local(dalles.bas.to_global(ici))
		_verifier(is_equal_approx(en_face.x, ici.x) and is_equal_approx(en_face.z, -ici.z), "celle du haut est à l'envers, comme le dessin le croit")
		dalles.basculer([], Vector3.FORWARD)
		dalles.finir_le_tour()
	dalles.queue_free()
	await _images(2)


func _poser_une_dalle(rayon := _rayon) -> Dalle:
	var dalle := Dalle.new()
	root.add_child(dalle)
	dalle.remplir(rayon)
	return dalle


func _formes(dalle: Dalle) -> int:
	var total := 0
	for proprietaire in dalle.get_shape_owners():
		total += dalle.shape_owner_get_shape_count(proprietaire)
	return total


func _matieres_de(dalle: Dalle) -> Array:
	var vues := []
	for case: Vector2i in dalle.cases():
		var matiere: Material = dalle._images[case].material_override
		if matiere not in vues:
			vues.append(matiere)
	return vues


func _images(n: int) -> void:
	for i in n:
		await process_frame
