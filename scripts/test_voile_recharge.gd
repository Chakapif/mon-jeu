extends SceneTree
## =============================================================================
## test_voile_recharge.gd — Voile de recharge des cases de la barre
## =============================================================================
##   godot --headless --path . -s res://scripts/test_voile_recharge.gd
##
## Le temps restant est donné à la main : début, milieu, presque fini, fini.
## Six cases sont essayées, en copiant celles de la scène s'il en manque.

const NOMBRE_CASES := 6
const DUREE := 4.0

var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Tests du voile de recharge ===")
	var hud: CanvasLayer = load("res://scenes/hud.tscn").instantiate()
	root.add_child(hud)
	await process_frame
	var cases: Array = hud.emplacements_sorts.duplicate()
	var rangee: Node = cases[0].get_parent()
	var modele: Node = load("res://scenes/hud.tscn").instantiate()
	while cases.size() < NOMBRE_CASES:
		var copie: EmplacementSort = modele.get_node("Racine/BarreSorts/EmplacementSort1").duplicate()
		copie.index_emplacement = cases.size()
		rangee.add_child(copie)
		cases.append(copie)
	modele.free()
	await process_frame

	for i in NOMBRE_CASES:
		var case: EmplacementSort = cases[i]
		case.definir_sort({"nom": "Essai", "cout_mana": 12, "temps_recharge": DUREE,
			"temps_recharge_restant": 0.0})
		var pret := not case.voile.visible and case.etiquette_recharge.text == ""
		var etapes := []
		for etape in [[DUREE, 1.0, "4s"], [DUREE / 2.0, 0.5, "2s"], [0.1, 0.025, "1s"]]:
			case.definir_recharge(etape[0])
			etapes.append(case.voile.visible and is_equal_approx(case.voile.ratio, etape[1])
				and case.etiquette_recharge.text == etape[2]
				and case.etiquette_info.text == "12 mana" and case.etiquette_info.visible)
		case.definir_recharge(0.0)
		var fini := not case.voile.visible and case.etiquette_recharge.text == ""
		_verifier(pret and not etapes.has(false) and fini,
			"case %d : prête %s, début/milieu/fin %s, disparu %s" % [i + 1, pret, etapes, fini])
		_verifier(case.voile.size == case.size and case.voile.mouse_filter == Control.MOUSE_FILTER_IGNORE
			and case.voile.get_index() < case.etiquette_info.get_index(),
			"case %d : le voile couvre la case, sous les textes, sans prendre les clics" % [i + 1])

	# Une case copiée pendant une recharge ne garde pas le voile de son modèle.
	cases[0].definir_recharge(DUREE)
	var double: EmplacementSort = cases[0].duplicate()
	rangee.add_child(double)
	await process_frame
	var voiles := double.get_children().filter(func(n): return n is TextureProgressBar)
	var comptes := double.get_children().filter(func(n): return n is Label and n.text == "4s")
	_verifier(voiles == [double.voile] and not double.voile.visible and comptes.is_empty(),
		"copie d'une case en recharge : %d voile, %d compte restant" % [voiles.size(), comptes.size()])

	hud.free()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _verifier(ok: bool, texte: String) -> void:
	print("[OK] " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1
