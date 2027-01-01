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
	_une_image_qui_traine()
	_un_fichier_lu_en_jeu()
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


# Une image qui traîne laisse une ligne, une par seconde au plus ; les autres, rien.
func _une_image_qui_traine() -> void:
	var lignes: Array[String] = []
	var ecouter := func(ligne: String) -> void:
		if ligne.contains("[lenteur] "):
			lignes.append(ligne)
	root.get_node("Debug").ligne_notee.connect(ecouter)
	var temps := Temps.new()
	root.add_child(temps)
	var lenteur: Node = temps._lenteur
	for i in 3:
		lenteur.regarder([19.0, 5.0, 3.0, 4.0], 0.033, 2)
	_verifier(lignes.is_empty(), "33 ms : rien au journal")
	var tir := Node.new()
	tir.add_to_group("projectiles_joueur")
	root.add_child(tir)
	for i in 4:
		lenteur.regarder([20.0, 28.0, 38.0, 96.0], 0.162, 8, 41.0)
	_verifier(lignes.size() == 1, "quatre images de 162 ms de suite : une seule ligne")
	if not lignes.is_empty():
		print("    ", lignes[0])
		_verifier(lignes[0].contains("image 162 ms : carte 20, dessin 28, scripts 38, physique 96 en 8 pas, affichage 41 ;")
			and lignes[0].contains(" 1 tirs,") and lignes[0].contains("calcul témoin ") and not lignes[0].contains("inconnu"),
			"elle dit les temps, ce qui vivait et le calcul témoin")
	OS.delay_msec(1100)  # en temps réel : avec --fixed-fps, un minuteur du jeu va plus vite
	lignes.clear()
	lenteur.regarder([20.0, 28.0, 38.0, 96.0], 0.162, 8)
	_verifier(lignes.size() == 1 and lignes[0].contains("4 image(s) lente(s)"), "une seconde après, la suivante compte celles d'avant")
	var debut := Time.get_ticks_usec()
	lenteur._temoin()
	var duree := (Time.get_ticks_usec() - debut) / 1000.0
	_verifier(duree < 5.0, "le calcul témoin coûte %.2f ms, une fois toutes les %d s" % [duree, lenteur.TEMOIN_S])
	root.get_node("Debug").ligne_notee.disconnect(ecouter)
	tir.free()
	temps.free()


# Un fichier lu pour la première fois se nomme ; déjà en mémoire, non.
func _un_fichier_lu_en_jeu() -> void:
	var lignes: Array[String] = []
	var ecouter := func(ligne: String) -> void:
		if ligne.contains("[disque] "):
			lignes.append(ligne)
	root.get_node("Debug").ligne_notee.connect(ecouter)
	var temps := Temps.new()
	root.add_child(temps)
	var son := "res://assets/sons/os/os_0.ogg"
	var garde := load(son)
	temps._lenteur.regarder([1.0, 1.0, 1.0, 1.0], 0.016, 1)
	_verifier(garde != null and lignes.is_empty(), "un fichier lu vite : rien au journal %s" % [lignes])
	var autre := load("res://assets/sons/os/os_1.ogg")
	OS.delay_msec(80)  # un disque lent
	temps._lenteur.regarder([1.0, 1.0, 1.0, 1.0], 0.1, 1)
	_verifier(autre != null and lignes.size() == 1 and lignes[0].contains("os_1.ogg "), "un fichier lu lentement est nommé : %s" % [lignes])
	lignes.clear()
	garde = load(son)
	OS.delay_msec(80)
	temps._lenteur.regarder([1.0, 1.0, 1.0, 1.0], 0.1, 1)
	_verifier(lignes.is_empty(), "déjà en mémoire, il ne se lit plus %s" % [lignes])
	# Le dernier fichier lu ne porte pas le dessin qui suit.
	var dernier := load("res://assets/sons/os/os_2.ogg")
	temps._dessin_commence()
	OS.delay_msec(120)  # le dessin d'une matière jamais vue
	temps._dessin_fini()
	_verifier(temps._affichage >= 119.0, "l'arrêt est compté dans « affichage » (%.0f ms)" % temps._affichage)
	temps._lenteur.regarder([1.0, 1.0, 1.0, 1.0], 0.13, 1, temps._affichage)
	_verifier(dernier != null and lignes.is_empty(), "et pas au fichier lu juste avant : %s" % [lignes])
	root.get_node("Debug").ligne_notee.disconnect(ecouter)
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
