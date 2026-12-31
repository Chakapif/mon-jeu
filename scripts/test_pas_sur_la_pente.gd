extends SceneTree
## =============================================================================
## test_pas_sur_la_pente.gd — Un ennemi monte et descend une pente sans se cogner au sol
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_pas_sur_la_pente.gd
## Lancé à plat contre une pente, move_and_slide() la heurte et recommence trois fois : 0,6 ms par pas
## au lieu de 0,07 (mesuré au grand siège, sur la montée du parvis). ennemi.gd, « _faire_son_pas », suit
## maintenant le sol. Le témoin est l'ancien pas. Même vitesse, même arrivée, un seul contact par pas.
## Code 1 si échec.

const PENTE_DEG := 29.0
const LONG_M := 24.0
const VITESSE := 5.6

var _echecs := 0
var _ennemi: CharacterBody3D


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print("[OK]    " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _hauteur(z: float) -> float:
	return clampf(z, 0.0, LONG_M / 2.0) * tan(deg_to_rad(PENTE_DEG))


# Du plat, une pente de 12 m, du plat ; le même sol que les mondes (HeightMapShape3D, une case par mètre).
func _poser_le_sol() -> void:
	var sol := StaticBody3D.new()
	var forme := HeightMapShape3D.new()
	forme.map_width = 41
	forme.map_depth = 81
	var h := PackedFloat32Array()
	for z in 81:
		for x in 41:
			h.append(_hauteur(z - 40.0))
	forme.map_data = h
	var ici := CollisionShape3D.new()
	ici.shape = forme
	sol.add_child(ici)
	root.add_child(sol)


func _lancer() -> void:
	Catalogue.choisir_reglages("essai")
	_poser_le_sol()
	_ennemi = load("res://scenes/ennemi.tscn").instantiate()
	_ennemi.id_pnj = "squelette_guerrier"
	_ennemi.position = Vector3(0.3, 0.2, -4.0)
	root.add_child(_ennemi)
	_ennemi.set_physics_process(false)
	for i in 5:
		await physics_frame
	for trajet: Array in [["en montant", -4.0, 16.0], ["en descendant", 16.0, -4.0], ["sur le plat", -18.0, -6.0]]:
		var temoin := _aller(trajet[1], trajet[2], true)
		var neuf := _aller(trajet[1], trajet[2], false)
		_verifier(neuf["arrive"] and temoin["arrive"], "%s : arrivé (%s ; le témoin %s)" % [trajet[0], neuf["ou"], temoin["ou"]])
		_verifier(absf(neuf["pas"] - temoin["pas"]) <= maxf(3.0, temoin["pas"] * 0.04), "%s : aussi vite qu'avant, %d pas contre %d" % [trajet[0], neuf["pas"], temoin["pas"]])
		_verifier(neuf["chocs"] <= 1.3, "%s : %.1f contact par pas, %.1f avant" % [trajet[0], neuf["chocs"], temoin["chocs"]])
		_verifier(neuf["decolle"] <= maxf(0.12, temoin["decolle"] + 0.02), "%s : les pieds au sol, à %.2f m au plus, %.2f avant" % [trajet[0], neuf["decolle"], temoin["decolle"]])
	print("--- %d echec(s)" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _aller(de: float, a: float, ancien: bool) -> Dictionary:
	_ennemi.global_position = Vector3(0.3, _hauteur(de) + 0.05, de)
	_ennemi.velocity = Vector3.ZERO
	for i in 4:
		_ennemi.velocity = Vector3(0.0, -0.5, 0.0)
		_ennemi.move_and_slide()
	var sens := signf(a - de)
	var chocs := 0
	var pas := 0
	var decolle := 0.0
	while pas < 900 and (a - _ennemi.global_position.z) * sens > 0.0:
		var y := 0.0 if _ennemi.is_on_floor() else _ennemi.velocity.y - 9.8 / 60.0
		_ennemi.velocity = Vector3(0.0, y, VITESSE * sens)
		if ancien:
			_ennemi.move_and_slide()
		else:
			_ennemi._faire_son_pas()
		pas += 1
		chocs += _ennemi.get_slide_collision_count()
		decolle = maxf(decolle, _ennemi.global_position.y - _hauteur(_ennemi.global_position.z))
	return {"pas": pas, "chocs": chocs / float(pas), "arrive": pas < 900, "ou": _ennemi.global_position.snappedf(0.1), "decolle": decolle}
