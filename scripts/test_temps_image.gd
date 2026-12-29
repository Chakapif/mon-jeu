extends SceneTree
## =============================================================================
## test_temps_image.gd — Carte graphique et processeur, séparés dans le journal
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_temps_image.gd
## Avec un écran (sans --headless), il vérifie aussi que Godot chronomètre vraiment la carte.

const Temps := preload("res://scripts/temps_image.gd")

var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	_echecs += int(not condition)


func _lancer() -> void:
	print("=== Les temps d'une image ===")
	_le_resume()
	await _dans_le_journal()
	print("\n%s" % ("TOUT EST OK" if _echecs == 0 else "%d ECHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _le_resume() -> void:
	var temps := Temps.new()
	root.add_child(temps)
	_verifier(temps.ligne() == "", "sans image, rien à dire")
	temps._tour = 1.0 / 60.0
	temps._compter([10.0, 4.0, 2.0, 1.0], 0.0167)
	temps._compter([20.0, 6.0, 4.0, 0.0], 0.0333)
	var ligne: String = temps.ligne()
	_verifier(ligne.begins_with("carte=15.0/20.0ms dessin=5.0/6.0ms scripts=3.0/4.0ms physique=0.5/1.0ms retards=1/2 vue=") and "memoire=" in ligne,
		"moyenne, pire, et l'image qui a manqué son tour : %s" % ligne)
	_verifier(temps.ligne() == "", "puis il repart de zéro")
	temps.free()


# Un script lent de 5 ms à chaque image : il se voit dans « scripts », pas dans « physique ».
func _dans_le_journal() -> void:
	var journal: Node = load("res://scripts/debug_log.gd").new()
	journal.nb_logs_a_conserver = 0  # n'efface aucun ancien fichier
	journal.verbosite = "normal"
	journal.categories_actives = ["perf"] as Array[String]
	journal.intervalle_instantane = 0.2
	root.add_child(journal)
	var lent := func() -> void: OS.delay_msec(5)
	process_frame.connect(lent)
	for i in 60:
		await process_frame
	process_frame.disconnect(lent)
	var fichier: String = journal._chemin_fichier if "_chemin_fichier" in journal else ""
	_verifier(fichier != "", "le journal a son fichier")
	journal._instantane_performance()
	var lignes := Array(FileAccess.get_file_as_string(fichier).split("\n")).filter(
		func(l: String) -> bool: return "[PERF] carte=" in l)
	_verifier(lignes.size() >= 1, "une ligne à côté des images par seconde (%d)" % lignes.size())
	if not lignes.is_empty():
		var vus := RegEx.create_from_string("(\\w+)=([\\d.]+)/([\\d.]+)").search_all(lignes[0])
		var moyennes := {}
		for v in vus:
			moyennes[v.get_string(1)] = v.get_string(2).to_float()
		print("    ", lignes[0])
		_verifier(moyennes["physique"] < 5.0, "la physique n'est pas accusée (%.1f ms)" % moyennes["physique"])
		if DisplayServer.get_name() != "headless":
			_verifier(moyennes["scripts"] >= 4.9, "le script lent se voit (%.1f ms)" % moyennes["scripts"])
			_verifier(moyennes["carte"] > 0.0 and moyennes["dessin"] > 0.0, "la carte est chronométrée (%.2f ms)" % moyennes["carte"])
	journal.free()
