extends SceneTree
## =============================================================================
## test_journal_des_portails.gd — Chaque portail allumé ou éteint a sa ligne, avec sa raison
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_journal_des_portails.gd
## Une arche d'esprit, un passage du Néant et un portail de foudre : ouvert, fermé, brisé, endormi,
## retiré encore allumé. La raison : qui l'a demandé.

const Arche := preload("res://scripts/boss_final/decor/arche.gd")
const Passage := preload("res://scripts/boss_final/ossature/passage.gd")
const PortailFoudre := preload("res://scripts/portail_foudre.gd")

var _echecs := 0
var _lignes: Array[String] = []


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("[OK]    " if condition else "[ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _secondes(duree: float) -> void:
	await create_timer(duree).timeout


func _note(morceaux: Array) -> bool:
	return _lignes.any(func(ligne: String) -> bool: return morceaux.all(func(m: String) -> bool: return m in ligne))


func _lancer() -> void:
	print("=== Le journal des portails ===")
	root.get_node("Debug").ligne_notee.connect(func(ligne: String) -> void:
		if ligne.begins_with("[portail]"):
			_lignes.append(ligne))
	var socle := Node3D.new()
	socle.name = "Dalle"
	root.add_child(socle)
	var allumage := float(ReglagesBossFinal.lire("decor")["arches"]["allumage_s"])

	var arche := Arche.new()
	arche.name = "Arche_eau"
	arche.lieu = "eau"
	socle.add_child(arche)
	await process_frame
	arche.ouvrir()
	await _secondes(allumage + 0.3)
	arche.fermer()
	await _secondes(1.0)
	_verifier(_note(["s'ouvre", "Dalle/Arche_eau", "test_journal_des_portails.gd"]), "arche ouverte : laquelle, où, et qui l'a demandé")
	_verifier(_note(["se ferme", "Dalle/Arche_eau", "test_journal_des_portails.gd"]), "arche fermée : laquelle, où, et qui l'a demandé")
	arche.ouvrir()
	arche.fermer()
	_verifier(_note(["ne se ferme pas", "Dalle/Arche_eau"]), "éteinte dans l'image où elle s'allume : le journal dit qu'elle reste allumée")

	var passage := Passage.new()
	passage.name = "PortailNoir"
	socle.add_child(passage)
	passage.ouvrir()
	await _secondes(1.0)
	passage.briser(0.3)
	await _secondes(0.6)
	_verifier(_note(["Dalle/PortailNoir", "se brise"]), "passage brisé")

	var foudre := PortailFoudre.new()
	foudre.name = "Foudre"
	socle.add_child(foudre)
	foudre.ouvrir()
	foudre.endormi = true
	foudre.endormi = false
	await process_frame
	foudre.queue_free()
	await process_frame
	_verifier(_note(["s'ouvre", "Dalle/Foudre"]) and _note(["Foudre", "endormi"]) and _note(["Foudre", "réveillé"]),
		"portail de foudre : allumé, endormi, réveillé")
	_verifier(_note(["Dalle/Foudre", "retiré encore allumé"]), "retiré sans s'éteindre : écrit aussi")
	for ligne in _lignes:
		print("        " + ligne)

	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)
