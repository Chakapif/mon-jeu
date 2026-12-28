extends SceneTree
## =============================================================================
## test_plaisirs.gd — Le coup de foule et les flèches des trois derniers
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_plaisirs.gd
## Chacun seul, avec de faux ennemis. La danse et le canon se testent dans la carte.

const Assaut := preload("res://scripts/assaut.gd")
const CoupDeFoule := preload("res://scripts/coup_de_foule.gd")
const Fleches := preload("res://scripts/fleches_des_derniers.gd")

var _echecs := 0
var _ultime := false
var _ennemis: Array[Node3D] = []


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _images(n: int) -> void:
	for i in n:
		await process_frame


func _lancer() -> void:
	Catalogue.choisir_reglages("essai+jeanzantest")
	root.size = Vector2i(1280, 720)
	for i in 30:
		var ennemi := Node3D.new()
		root.add_child(ennemi)
		_ennemis.append(ennemi)
	await _le_coup_de_foule()
	await _les_fleches()
	Engine.time_scale = 1.0
	print("\n%s" % ("TOUT EST BON" if _echecs == 0 else "%d ÉCHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _frapper(foule: Node, combien: int, depuis := 0) -> void:
	for i in combien:
		foule.sur_coup(_ennemis[depuis + i])


func _le_coup_de_foule() -> void:
	print("\n-- Coup de foule --")
	var assaut := Assaut.new()
	var foule: CanvasLayer = CoupDeFoule.new(assaut, func() -> bool: return _ultime)
	root.add_child(foule)
	await _images(2)
	_verifier(foule.is_in_group("impact"), "il écoute les coups comme les autres effets")
	_frapper(foule, 9)
	_frapper(foule, 9)
	await _images(3)
	_verifier(Engine.time_scale == 1.0 and assaut.meilleure_foule == 0, "9 ennemis, frappés deux fois : rien")
	await _images(30)
	_frapper(foule, 6)
	await _images(6)
	_frapper(foule, 6, 6)
	await _images(2)
	_verifier(Engine.time_scale == 0.25 and "12" in foule.texte(), "6 puis 6 autres en 0,1 s : un coup de foule de 12")
	await _images(12)
	_verifier(Engine.time_scale == 0.25, "le ralenti tient")
	await _images(6)
	_verifier(Engine.time_scale == 1.0, "et finit après 0,25 s réelle")
	_verifier(assaut.meilleure_foule == 12, "gardé pour le bilan")
	_frapper(foule, 20)
	await _images(3)
	_verifier(Engine.time_scale == 1.0 and assaut.meilleure_foule == 12, "un second dans les 3 s : rien")
	await _images(200)
	_verifier(foule.texte() == "", "le nombre s'est effacé")
	_ultime = true
	_frapper(foule, 14)
	await _images(20)
	_verifier(assaut.meilleure_foule == 14, "un coup ultime en déclenche un")
	await _images(200)
	_frapper(foule, 18)
	await _images(3)
	_verifier(Engine.time_scale == 1.0 and assaut.meilleure_foule == 14, "mais un seul, tant qu'il dure")
	_ultime = false
	await _images(5)
	_frapper(foule, 11)
	await _images(3)
	paused = true
	await _images(2)
	_verifier(Engine.time_scale == 1.0, "une pause ou une carte au milieu du ralenti : la vitesse revient")
	paused = false
	await _images(220)
	_frapper(foule, 10)
	await _images(2)
	var avant := Engine.time_scale
	foule.queue_free()
	await _images(2)
	_verifier(avant == 0.25 and Engine.time_scale == 1.0, "carte quittée au milieu du ralenti : la vitesse revient")
	foule = CoupDeFoule.new(assaut, func() -> bool: return false)
	root.add_child(foule)
	Engine.time_scale = 4.0
	_frapper(foule, 12)
	await _images(3)
	_verifier(Engine.time_scale == 4.0, "un test qui accélère le jeu n'est pas dérangé")
	Engine.time_scale = 1.0
	foule.queue_free()
	Assaut.reglages()["plaisirs"]["coup_de_foule"]["actif"] = false
	foule = CoupDeFoule.new(assaut, func() -> bool: return false)
	root.add_child(foule)
	_frapper(foule, 20)
	await _images(3)
	_verifier(Engine.time_scale == 1.0 and foule.texte() == "", "interrupteur éteint : rien")
	Assaut.reglages()["plaisirs"]["coup_de_foule"]["actif"] = true
	foule.queue_free()
	await _images(2)


func _les_fleches() -> void:
	print("\n-- Les trois derniers --")
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.look_at_from_position(Vector3(0.0, 6.0, 10.0), Vector3.ZERO)
	camera.make_current()
	var restants: Array[Node3D] = []
	var heros := Node3D.new()
	root.add_child(heros)
	var fleches: CanvasLayer = Fleches.new(func() -> Array: return restants, heros)
	root.add_child(fleches)
	await _images(2)
	for i in 4:
		_ennemis[i].global_position = Vector3(i, 0.0, 0.0)
		restants.append(_ennemis[i])
	await _images(2)
	_verifier(fleches.reperes().is_empty(), "quatre ennemis restants : rien")
	restants.pop_back()
	await _images(2)
	_verifier(fleches.reperes().size() == 3 and not fleches.reperes().any(func(r: Dictionary) -> bool: return r["dehors"]),
		"trois, à l'écran : un triangle sur chacun")
	# Devant, derrière, à gauche, à droite : la flèche est toujours du bon côté.
	for cas in [[Vector3(80.0, 0.0, 0.0), "x", 1.0, "à droite"], [Vector3(-80.0, 0.0, 0.0), "x", -1.0, "à gauche"],
			[Vector3(30.0, 0.0, 60.0), "x", 1.0, "derrière, à droite"], [Vector3(-30.0, 0.0, 60.0), "x", -1.0, "derrière, à gauche"],
			[Vector3(0.0, 0.0, 60.0), "y", 1.0, "juste derrière : en bas"]]:
		restants.assign([_ennemis[0]])
		_ennemis[0].global_position = cas[0]
		await _images(2)
		var repere: Dictionary = fleches.reperes()[0]
		var ecart: Vector2 = repere["place"] - Vector2(640, 360)
		_verifier(repere["dehors"] and ecart[cas[1]] * cas[2] > 100.0, "%s (%s)" % [cas[3], repere["place"].round()])
	# Rien ne recouvre la minimap, la barre des sorts ni les barres de vie.
	var genes := []
	for i in 72:
		_ennemis[0].global_position = Vector3(0.0, 0.0, 10.0) + Vector3(90.0, 0.0, 0.0).rotated(Vector3.UP, TAU * i / 72.0)
		await process_frame
		await process_frame
		var ou: Vector2 = fleches.reperes()[0]["place"]
		if Rect2(1080, 0, 200, 260).has_point(ou) or Rect2(390, 580, 890, 140).has_point(ou) or Rect2(0, 0, 250, 75).has_point(ou):
			genes.append([i * 5, ou.round(), fleches.reperes()[0]["dehors"]])
	_verifier(genes.is_empty(), "72 directions : jamais sur la minimap, les sorts ni les barres %s" % [genes])
	_ennemis[0].global_position = Vector3(0.0, 0.0, -34.0)
	await _images(2)
	_verifier(fleches.reperes()[0]["metres"] == 34, "la distance, depuis le héros (%d m)" % fleches.reperes()[0]["metres"])
	restants.clear()
	await _images(2)
	_verifier(fleches.reperes().is_empty(), "vague finie : plus rien")
	restants.assign([_ennemis[5]])
	_ennemis[5].free()
	_ennemis.remove_at(5)
	await _images(2)
	_verifier(fleches.reperes().is_empty(), "un ennemi retiré du jeu : aucune erreur")
	fleches.queue_free()
