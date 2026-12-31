extends SceneTree
## =============================================================================
## test_ouverture.gd — Aucun coup ne porte tant que la carte n'a pas fini de s'ouvrir
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_ouverture.gd
## Le héros seul : protégé, un coup et une part de vie ne lui font rien et sont comptés ; ensuite
## ils portent. La fin : vingt images régulières de suite, une longue recommence le compte.
## Sans fenêtre, la protection s'en va aussitôt : les autres tests ne changent pas.

const Ouverture := preload("res://scripts/ouverture.gd")

var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print("[OK]    " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _lancer() -> void:
	print("=== L'ouverture de la carte ===")
	Catalogue.choisir_reglages("essai")
	var joueur := root.get_node("Joueur")
	joueur.reinitialiser()
	var monde := Node3D.new()
	root.add_child(monde)
	var heros: Node3D = load("res://scenes/player.tscn").instantiate()
	monde.add_child(heros)
	await physics_frame
	var combat := heros.get_node("CombatJoueur")
	var garde := Node.new()
	var code := GDScript.new()
	code.source_code = "extends Node\nvar coups := 0\n"
	code.reload()
	garde.set_script(code)
	garde.add_to_group(Ouverture.GROUPE)
	monde.add_child(garde)
	var vie: int = joueur.personnage.obtenir_pv()
	combat.recevoir_degats(20)
	combat.recevoir_part_de_vie(0.2)
	_verifier(joueur.personnage.obtenir_pv() == vie and garde.coups == 2,
		"la carte s'ouvre : deux coups arrêtés, vie %d sur %d" % [joueur.personnage.obtenir_pv(), vie])
	garde.free()
	combat.recevoir_degats(20)
	_verifier(joueur.personnage.obtenir_pv() < vie, "ouverte : le coup porte, vie %d sur %d" % [joueur.personnage.obtenir_pv(), vie])

	var ouverture := Ouverture.new()
	var finie := false
	for i in Ouverture.CALMES - 1:
		finie = finie or ouverture.avancer(16)
	_verifier(not finie, "pas finie avant %d images régulières" % Ouverture.CALMES)
	_verifier(not ouverture.avancer(3000) and not ouverture.avancer(16), "une image de 3 s : le compte recommence")
	for i in Ouverture.CALMES - 1:
		finie = ouverture.avancer(40)
	_verifier(finie, "%d images régulières de suite : finie" % Ouverture.CALMES)
	monde.add_child(ouverture)
	await process_frame
	await process_frame
	_verifier(get_first_node_in_group(Ouverture.GROUPE) == null, "sans fenêtre : partie aussitôt")
	monde.free()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)
