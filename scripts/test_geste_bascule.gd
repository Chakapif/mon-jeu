extends SceneTree
## Tests headless du geste « bascule » :
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_geste_bascule.gd
## On tombe si aucune dalle n'est au-dessus, pas sinon ; un trou reste au même
## endroit après deux retournements ; un trou de 4 m se saute avec le vrai héros.

const Cartes := preload("res://scripts/cartes.gd")
const Dalle := preload("res://scripts/gestes/dalle.gd")

var _echecs := 0
var _joueur: CharacterBody3D
var _gestes: Node
var _geste: Node3D
var _messages: Array = []


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, intitule: String) -> void:
	if not condition:
		_echecs += 1
	print(("[OK]    " if condition else "[ECHEC] ") + intitule)


func _images(n: int) -> void:
	for i in n:
		await physics_frame


func _touche(code: Key, appui: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.pressed = appui
	Input.parse_input_event(e)
	Input.flush_buffered_events()


func _lancer_le_geste() -> void:
	_gestes.lancer("bascule")
	_geste = _gestes.get_child(-1)
	_geste.message.connect(func(texte: String) -> void: _messages.append(texte))
	# Rien ne part tout seul : chaque essai demande sa bascule ou son rayon.
	_geste._avant_bascule = 1000.0
	_geste._avant_rayon = 1000.0
	await _images(20)


func _poser(point: Vector3) -> void:
	_joueur.global_position = point + Vector3.UP * 0.1
	_joueur.velocity = Vector3.ZERO


## Une bascule complète, jusqu'à ce que le joueur ait retouché le sol ou soit tombé.
func _basculer() -> void:
	_messages.clear()
	var fois: int = _geste.dalles.fois
	_geste._avant_bascule = 0.05
	while _geste.dalles.fois == fois:
		await _images(1)
	_geste._avant_bascule = 1000.0
	for i in 240:
		await _images(1)
		if _geste.etat == _geste.Etat.CALME:
			break
	await _images(5)


func _sol_sous(point: Vector3) -> bool:
	return not _joueur.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(
		point + Vector3.UP * 2.0, point + Vector3.DOWN * 3.0, 1, [_joueur.get_rid()])).is_empty()


# Un point de la dalle du bas, au centre d'une case, couvert ou non par celle du haut.
func _place(couvert: bool) -> Vector3:
	for p in _geste.dalles.bas.places():
		var monde: Vector3 = _geste.dalles.bas.to_global(p)
		if _geste.dalles.entoure(_geste.dalles.bas, p) and _geste.dalles.couvert(monde) == couvert \
				and _geste.dalles.entoure(_geste.dalles.haut, _geste.dalles.haut.to_local(monde)) == couvert and p.length() < 20.0:
			return monde
	return Vector3.INF


func _lancer() -> void:
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	await _images(60)
	_joueur = current_scene.get_node("Player")
	_gestes = current_scene.get_node("GestesBoss")
	_tester_la_dalle()
	await _tester_la_bascule()
	await _tester_les_trous()
	await _tester_le_saut()
	await _tester_l_essai_entier()
	print("\n%s" % ("TOUT EST OK" if _echecs == 0 else "%d ECHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _tester_la_dalle() -> void:
	print("\n-- La dalle --")
	var dalle := Dalle.new()
	dalle.remplir(25.0)
	root.add_child(dalle)
	var pleine := dalle.surface()
	_verifier(absf(pleine - PI * 625.0) < 10.0, "disque de 50 m : %.0f m²" % pleine)
	var debut := Time.get_ticks_usec()
	var efface: float = dalle.effacer(Dalle.rectangle(Vector3(3.3, 0.0, 1.7), Vector3(1.0, 0.0, 0.4), 4.0, 20.0))
	var duree := (Time.get_ticks_usec() - debut) / 1000.0
	_verifier(absf(efface - 80.0) < 0.5 and absf(pleine - efface - dalle.surface()) < 0.3,
		"un rayon de 4 m sur 20 m efface 80 m² (%.1f), pas un de plus, en %.1f ms" % [efface, duree])
	_verifier(not dalle.porte(Vector3(3.3, 0.0, 1.7)) and dalle.porte(Vector3(3.3, 0.0, 5.0)), "trou au milieu, sol à côté")
	_verifier(dalle.effacer(Dalle.rectangle(Vector3(3.3, 0.0, 1.7), Vector3(1.0, 0.0, 0.4), 4.0, 20.0)) < 0.1,
		"le même rayon au même endroit n'efface plus rien")
	# Les faces : dessus vers le haut, et rien de travers.
	var tableaux: Array = dalle._images[Vector2i(0, 0)].mesh.surface_get_arrays(0)
	var normales := {}
	for n: Vector3 in tableaux[Mesh.ARRAY_NORMAL]:
		normales[signi(roundi(n.y))] = true
		if n.length() < 0.9:
			normales["nulle"] = true
	_verifier(normales.has(1) and normales.has(-1) and normales.has(0) and not normales.has("nulle"), "l'image a ses faces")
	for i in 30:
		dalle.effacer(Dalle.rectangle(Vector3(randf_range(-20, 20), 0, randf_range(-20, 20)),
			Vector3.RIGHT.rotated(Vector3.UP, randf() * TAU), 4.0, 20.0))
	var morceaux := 0
	for case in dalle._cases:
		morceaux += dalle._cases[case].size()
	_verifier(morceaux < 700, "après 31 rayons : %d morceaux, %.0f m² de sol" % [morceaux, dalle.surface()])
	dalle.free()


func _tester_la_bascule() -> void:
	print("\n-- La bascule --")
	await _lancer_le_geste()
	var couverture: float = _geste.dalles.haut.surface() / _geste.dalles.bas.surface()
	_verifier(absf(couverture - 2.0 / 3.0) < 0.03, "la dalle du haut couvre deux tiers (%.0f %%)" % (couverture * 100.0))
	var violet := 0.0
	for morceau in _geste.dalles.bas.en_face_de(_geste.dalles.haut):
		violet += Dalle.aire(morceau)
	_verifier(absf(violet - _geste.dalles.haut.surface()) < 2.0, "tout ce qui est couvert luit, rien d'autre")
	_geste._avant_bascule = 2.4
	await _images(2)
	_verifier(_geste.dalles.eclaire(), "le violet s'allume 2,5 s avant")

	var place := _place(true)
	_poser(place)
	await _images(3)
	var dessus: Vector3 = _geste.dalles.haut.to_local(_joueur.global_position) * Vector3(1, 0, 1)
	var ancienne: Node3D = _geste.dalles.haut
	var vie: int = root.get_node("Joueur").personnage.obtenir_pv()
	await _basculer()
	_verifier(root.get_node("Joueur").personnage.obtenir_pv() == vie and _gestes._retours == 0,
		"le demi-tour ne blesse pas, où que l'on soit sur la dalle (%d points de vie sur %d)" % [root.get_node("Joueur").personnage.obtenir_pv(), vie])
	_verifier(_geste.dalles.bas == ancienne and _joueur.is_on_floor() and _messages.is_empty(), "sous une dalle : on se pose dessus")
	var arrivee: Vector3 = _geste.dalles.bas.to_local(_joueur.global_position) * Vector3(1, 0, 1)
	_verifier(arrivee.distance_to(dessus) < 0.3, "à l'endroit qui était au-dessus de soi (%.2f m)" % arrivee.distance_to(dessus))
	_verifier(absf(_joueur.global_position.y - 600.0) < 0.2 and _joueur.global_basis.y.y > 0.999, "la gravité n'a pas changé")

	# Retour sur la dalle entière, puis une place que rien ne couvre.
	_poser(_place(true))
	await _images(3)
	await _basculer()
	_poser(_place(false))
	await _images(3)
	await _basculer()
	_verifier(_messages == [_geste.reglages["phrase_chute"]], "rien au-dessus : on tombe, une phrase %s" % [_messages])
	await _images(20)
	_verifier(_joueur.is_on_floor() and _gestes.en_cours(), "et on revient au départ, l'essai continue")


func _tester_les_trous() -> void:
	print("\n-- Les trous --")
	await _lancer_le_geste()
	_poser(_place(true) if _place(true) != Vector3.INF else _geste.dalles.place_sure(_geste.global_position))
	await _images(3)
	var visee: Dalle = _geste.dalles.bas
	var trou: Vector3 = visee.to_local(_joueur.global_position) * Vector3(1, 0, 1)
	_geste._avant_rayon = 0.0
	await _images(2)
	_verifier(_geste.dalles.rayon_annonce(), "le rayon s'annonce en rouge là où est le joueur")
	# Il s'écarte.
	var a_cote := trou + trou.normalized().cross(Vector3.UP) * 4.0 if trou.length() > 1.0 else trou + Vector3(4, 0, 4)
	await _images(100)
	_verifier(visee.porte(trou), "le sol est encore là 1,6 s après")
	_poser(visee.to_global(a_cote))
	await _images(60)
	_verifier(not visee.porte(trou) and not _geste.dalles.rayon_annonce(), "puis il s'efface")
	_verifier(not _sol_sous(visee.to_global(trou)) and _sol_sous(visee.to_global(a_cote)), "vrai trou, vrai sol à côté")
	var surface := visee.surface()
	for angle in [0.7, -1.9]:
		_joueur.camera_rig.rotation.y = angle  # l'axe suit le regard : jamais le même
		_poser(_geste.dalles.place_sure(_geste.global_position))
		await _images(3)
		await _basculer()
	_verifier(_geste.dalles.bas == visee and not _sol_sous(visee.to_global(trou)) and _sol_sous(visee.to_global(a_cote)),
		"après deux retournements, le trou est au même endroit de la dalle")
	_verifier(is_equal_approx(visee.surface(), surface) and absf(visee.to_global(trou).y - 600.0) < 0.01, "ni plus grand, ni de travers")
	_joueur.get_node("CombatJoueur").tuer(true)
	await _images(5)
	_verifier(visee.surface() == surface and _sol_sous(_joueur.global_position), "mourir ne rend pas le sol, on revient à côté du trou")


func _tester_le_saut() -> void:
	print("\n-- Sauter un trou de 4 m --")
	await _lancer_le_geste()
	var dalle: Dalle = _geste.dalles.bas
	dalle.effacer(Dalle.rectangle(Vector3.ZERO, Vector3.RIGHT, 4.0, 20.0))  # de z = -2 à z = 2
	for saute in [true, false]:
		_messages.clear()
		_joueur.cap = 0.0  # vers +Z
		_joueur.camera_rig.rotation.y = PI
		_poser(dalle.to_global(Vector3(0.0, 0.0, -8.0)))
		await _images(10)
		_touche(KEY_W, true)
		var a_saute := false
		for i in 150:
			await _images(1)
			var z := dalle.to_local(_joueur.global_position).z
			if saute and not a_saute and z > -2.6:
				a_saute = true
				_touche(KEY_SPACE, true)
				await _images(2)
				_touche(KEY_SPACE, false)
			if z > 2.2 or not _messages.is_empty():
				break
		_touche(KEY_W, false)
		await _images(50)
		var passe: bool = _messages.is_empty() and dalle.to_local(_joueur.global_position).z > 2.0 and _joueur.is_on_floor()
		_verifier(passe == saute, "en sautant : on passe" if saute else "sans sauter : on tombe")


func _tester_l_essai_entier() -> void:
	print("\n-- Les horloges --")
	_gestes.lancer("bascule")
	_geste = _gestes.get_child(-1)
	var vus := {"violet": [], "rouge": [], "ensemble": 0}
	var avant := {"violet": false, "rouge": false}
	for i in 65 * 60:
		await _images(1)
		if i % 10 == 0 and _geste.etat == _geste.Etat.CALME:
			_poser(_geste.dalles.place_sure(_geste.global_position))  # il ne tombe pas : on ne regarde que le rythme
		for nom in avant:
			var montre: bool = _geste.dalles.eclaire() if nom == "violet" else _geste.dalles.rayon_annonce()
			if montre and not avant[nom]:
				vus[nom].append(snappedf(i / 60.0, 0.1))
			avant[nom] = montre
	print("        violet à %s, rouge à %s" % [vus["violet"], vus["rouge"]])
	_verifier(vus["violet"].size() == 2 and absf(vus["violet"][0] - 27.5) < 0.2 and absf(vus["violet"][1] - 57.5) < 0.2,
		"le violet 2,5 s avant chaque demi-minute")
	_verifier(vus["rouge"].size() == 3 and absf(vus["rouge"][0] - 20.0) < 0.2, "un rayon toutes les 20 s")
	_verifier(vus["rouge"].all(func(t: float) -> bool: return fposmod(t, 30.0) < 26.6 and fposmod(t, 30.0) > 1.3),
		"jamais un rayon pendant une bascule")
	_geste.reglages["duree_essai_s"] = 1.0
	await _images(5)
	_verifier(not _gestes.en_cours() and _joueur.global_position.y < 100.0, "au bout du temps, l'essai finit et le joueur rentre")
