extends SceneTree
## =============================================================================
## test_herbe_sous_les_maisons.gd — Aucun brin d'herbe ne traverse un plancher
## =============================================================================
##   godot --headless --path . -s res://scripts/test_herbe_sous_les_maisons.gd
## Le masque de l'herbe est lu comme dans le shader : adouci, puis comparé au seuil le plus
## bas où une touffe pousse.

const Maison := preload("res://scripts/maison.gd")
const Plan := preload("res://scripts/plan_maison.gd")
const Cartes := preload("res://scripts/cartes.gd")
const SEUIL := 0.15  # herbe_lande.gdshader : step(0.15 + ..., m.g)

var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print("[OK]    " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _images(n: int) -> void:
	for i in n:
		await process_frame


func _herbe() -> Node3D:
	return get_first_node_in_group("herbe_lande")


func _image() -> Image:
	var image: Image = (_herbe()._matiere_herbe.get_shader_parameter("masque") as Texture2D).get_image()
	if image.is_compressed():
		image.decompress()
	return image


# Lu entre les points, comme la carte graphique.
func _g(image: Image, x: float, z: float) -> float:
	var zone: Array = _herbe().reglages["zone"]
	var p := Vector2((x - zone[0]) / zone[2] * image.get_width() - 0.5, (z - zone[1]) / zone[3] * image.get_height() - 0.5)
	var de := Vector2i(p.floor())
	var part := p - Vector2(de)
	var lire := func(dx: int, dy: int) -> float: return image.get_pixel(clampi(de.x + dx, 0, image.get_width() - 1), clampi(de.y + dy, 0, image.get_height() - 1)).g
	return lerpf(lerpf(lire.call(0, 0), lire.call(1, 0), part.x), lerpf(lire.call(0, 1), lire.call(1, 1), part.x), part.y)


# Le plus d'herbe trouvé dans ces cases, tous les 25 cm.
func _plus_haut(image: Image, cases: Array) -> float:
	var trouve := 0.0
	for case: Vector2i in cases:
		for i in 12:
			for j in 12:
				trouve = maxf(trouve, _g(image, (case.x + i / 11.0) * Plan.CASE, (case.y + j / 11.0) * Plan.CASE))
	return trouve


func _cases(milieu: Vector2i) -> Array:
	var cases := []
	for i in range(-1, 2):
		for j in range(-1, 2):
			cases.append(milieu + Vector2i(i, j))
	return cases


# Un coin d'herbe bien fourni.
func _un_pre(image: Image) -> Vector2i:
	for x in range(-70, 71, 4):
		for z in range(-70, 71, 4):
			if _cases(Vector2i(x, z)).all(func(c: Vector2i) -> bool: return _g(image, (c.x + 0.5) * Plan.CASE, (c.y + 0.5) * Plan.CASE) > 0.8):
				return Vector2i(x, z)
	return Vector2i(999, 999)


func _lancer() -> void:
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	await _images(60)
	var avant := _image()
	_verifier(avant.get_width() > 100, "le masque se lit : %s" % avant.get_size())
	var milieu := _un_pre(avant)
	var cases := _cases(milieu)
	_verifier(_plus_haut(avant, cases) > 0.8, "témoin : de l'herbe en %s" % (Vector2(milieu) * Plan.CASE))
	var au_sol: Variant = _herbe()._habilles[0].material_override.get_shader_parameter("masque")

	print("\n-- Une maison posée --")
	var maison := Maison.new()
	for case: Vector2i in cases:
		maison.plan.pieces[Plan.sol(case)] = {"piece": "sol", "tour": 0, "y": 5.0, "bas": 4.0}
	var debut := Time.get_ticks_usec()
	current_scene.add_child(maison)
	var duree := (Time.get_ticks_usec() - debut) / 1000.0
	await _images(3)
	_verifier(_plus_haut(_image(), cases) < SEUIL, "plus un brin dedans (au plus %.2f, il en faut %.2f)" % [_plus_haut(_image(), cases), SEUIL])
	var loin := Vector2(milieu) * Plan.CASE + Vector2.ONE * Plan.CASE * 0.5 + Vector2(8.0, 0.0)
	_verifier(is_equal_approx(_g(_image(), loin.x, loin.y), _g(avant, loin.x, loin.y)), "à quatre mètres du mur, l'herbe n'a pas changé")
	_verifier(_herbe()._habilles[0].material_override.get_shader_parameter("masque") == au_sol, "le sol garde son masque")
	print("        pose et masque : %.0f ms" % duree)

	print("\n-- Elle grandit, puis s'en va --")
	var plus := milieu + Vector2i(2, 0)
	maison.plan.pieces[Plan.sol(plus)] = {"piece": "sol", "tour": 0, "y": 5.0, "bas": 4.0}
	maison.redessiner()
	_verifier(_plus_haut(_image(), [plus]) < SEUIL, "une case de plus : l'herbe s'efface aussi dessous")
	maison.queue_free()
	await _images(3)
	_verifier(_image().get_data() == avant.get_data(), "maison enlevée : l'herbe est revenue, point pour point")

	print("\n-- La maison construite avec H --")
	var construction: Node = current_scene.get_node("Construction")
	construction.maison.plan.pieces[Plan.sol(milieu)] = {"piece": "sol", "tour": 0, "y": 5.0, "bas": 4.0}
	construction.maison.redessiner()
	_verifier(_plus_haut(_image(), [milieu]) < SEUIL, "plus un brin dans la sienne")
	construction.maison.plan.pieces.clear()
	construction.maison.redessiner()
	_verifier(_image().get_data() == avant.get_data(), "reprise : l'herbe est revenue")
	change_scene_to_file(Cartes.CARTES["jeu"]["scene"])
	await _images(30)
	_verifier(_herbe() == null, "la carte de jeu n'a pas cette herbe : rien ne change")
	print("\n=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)
