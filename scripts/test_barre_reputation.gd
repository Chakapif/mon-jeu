extends SceneTree
## =============================================================================
## test_barre_reputation.gd — La réputation sous la barre d'expérience
## =============================================================================
##   godot --headless --path . -s res://scripts/test_barre_reputation.gd

const QUETE := "quete_squelettes"

var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== La barre de réputation ===")
	root.size = Vector2i(1280, 720)
	var scene: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(scene)
	await _images(5)
	var donnees := root.get_node("Joueur")
	var xp: ProgressBar = scene.get_node("Hud/Racine/BarreExperience")
	var barre: ProgressBar = xp.get_node("BarreReputation")

	_verifier(barre.value == 0 and barre.max_value == 10 and barre.etiquette.text == "Étranger 0/10",
		"au départ : « %s »" % barre.etiquette.text)
	_rendre(donnees)
	_verifier(barre.value == 1 and barre.etiquette.text == "Inconnu 1/10",
		"une quête rendue, aussitôt : « %s »" % barre.etiquette.text)
	var sauvee: Dictionary = donnees.vers_dictionnaire()
	for i in 10:
		_rendre(donnees)
	_verifier(barre.value == 10 and barre.ratio == 1.0 and barre.etiquette.text == "Héros 10/10",
		"au-delà de dix : pleine, « %s »" % barre.etiquette.text)
	donnees.charger_dictionnaire(sauvee)
	_verifier(barre.value == 1 and barre.etiquette.text == "Inconnu 1/10",
		"après un chargement : « %s »" % barre.etiquette.text)

	for taille in [Vector2i(1280, 720), Vector2i(960, 540), Vector2i(800, 720)]:
		root.size = taille
		await _images(5)
		var rect := barre.get_global_rect()
		_verifier(root.get_visible_rect().encloses(rect), "%s : dans l'écran %s" % [taille, rect])
		_verifier(is_equal_approx(rect.size.x, xp.size.x) and rect.size.y < xp.size.y
			and rect.position.y >= xp.get_global_rect().end.y
			and barre.etiquette.size.y <= rect.size.y + 1.0,
			"%s : sous l'expérience, même largeur, plus fine (%s, texte %s)" % [taille, rect.size, barre.etiquette.size])
		var genes: Array[String] = []
		for chemin in ["Hud/Racine/BarreSorts", "Hud/Racine/BarreActions", "Hud/Racine/MessageNiveau"]:
			var autre: Control = scene.get_node(chemin)
			if autre.get_global_rect().intersects(rect) or autre.get_global_rect().intersects(xp.get_global_rect()):
				genes.append(chemin)
		for cadre: Control in root.find_children("Haut", "VBoxContainer", true, false):
			if cadre.get_global_rect().intersects(rect):
				genes.append("cadre de cible")
		_verifier(genes.is_empty(), "%s : ne recouvre rien %s" % [taille, genes])
	scene.free()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _rendre(donnees: Node) -> void:
	donnees.quetes.accepter(QUETE)
	for i in 10:
		donnees.quetes.noter_mort("squelette")
	donnees.quetes.rendre(QUETE, donnees.personnage)


func _images(n: int) -> void:
	for i in n:
		await process_frame


func _verifier(ok: bool, texte: String) -> void:
	print("[OK] " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1
