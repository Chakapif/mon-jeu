extends SceneTree
## =============================================================================
## mesure_grand_monde.gd — Ce que coûte l'ouverture du grand monde, morceau par morceau
## =============================================================================
##   godot --headless --path . -s res://outils/mesure_grand_monde.gd
## Lit à froid chaque ressource de la scène et chaque preload de main.gd, l'un après l'autre,
## et écrit les plus longs ; puis la scène entière, son instance et son _ready. Rien n'est écrit
## sur le disque.

const SCENE := "res://scenes/grand_monde/grand_monde.tscn"
const SOURCES := ["res://scenes/grand_monde/grand_monde.tscn", "res://scripts/main.gd", "res://scripts/grand_monde/grand_monde.gd"]


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	root.get_node("Sauvegarde").actif = false
	var debut := Time.get_ticks_msec()
	var t0 := Time.get_ticks_usec()
	Catalogue.choisir_reglages("essai+mondes/grand_monde")
	Catalogue.systeme_actif("longue_vue")  # relit toutes les données
	print("MESURE : données (Catalogue) relues, %.0f ms" % ((Time.get_ticks_usec() - t0) / 1000.0))
	t0 = Time.get_ticks_usec()
	root.get_node("Joueur").relire_donnees()
	print("MESURE : héros relu (Joueur.relire_donnees), %.0f ms" % ((Time.get_ticks_usec() - t0) / 1000.0))
	var durees := {}
	var motif := RegEx.create_from_string("(?:preload\\(|path=)\"(res://[^\"]+)\"")
	for source: String in SOURCES:
		for trouve in motif.search_all(FileAccess.get_file_as_string(source)):
			var chemin := trouve.get_string(1)
			if durees.has(chemin) or ResourceLoader.has_cached(chemin):
				continue
			var t := Time.get_ticks_usec()
			load(chemin)
			durees[chemin] = (Time.get_ticks_usec() - t) / 1000.0
	var tous := durees.keys()
	tous.sort_custom(func(a: String, b: String) -> bool: return durees[a] > durees[b])
	var somme := 0.0
	for chemin: String in durees:
		somme += durees[chemin]
	print("MESURE : %d morceaux lus à froid en %.0f ms ; les plus longs :" % [durees.size(), somme])
	for chemin: String in tous.slice(0, 20):
		print("MESURE   %7.1f ms  %s" % [durees[chemin], chemin])
	var t := Time.get_ticks_usec()
	var paquet: PackedScene = load(SCENE)
	print("MESURE : le reste de la scène, %.0f ms" % ((Time.get_ticks_usec() - t) / 1000.0))
	t = Time.get_ticks_usec()
	var carte := paquet.instantiate()
	print("MESURE : instance, %.0f ms" % ((Time.get_ticks_usec() - t) / 1000.0))
	var arrivees := []
	carte.child_entered_tree.connect(func(n: Node) -> void: arrivees.append([Time.get_ticks_usec(), n.name]))
	t = Time.get_ticks_usec()
	root.add_child(carte)
	current_scene = carte
	var fin := Time.get_ticks_usec()
	print("MESURE : entrée dans l'arbre et _ready, %.0f ms" % ((fin - t) / 1000.0))
	# Le temps entre deux nœuds ajoutés par _ready (main.gd) : ce que coûte celui qui suit.
	var ecarts := []
	for i in range(1, arrivees.size()):
		ecarts.append([(arrivees[i][0] - arrivees[i - 1][0]) / 1000.0, "avant %s" % arrivees[i][1]])
	ecarts.append([(fin - arrivees[-1][0]) / 1000.0, "après %s" % arrivees[-1][1]] if not arrivees.is_empty() else [0.0, "?"])
	ecarts.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	for e: Array in ecarts.slice(0, 15):
		print("MESURE   %7.1f ms  %s" % e)
	for i in 3:
		await process_frame
	print("MESURE : en tout, %d ms" % (Time.get_ticks_msec() - debut))
	quit(0)
