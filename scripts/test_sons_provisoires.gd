extends SceneTree
## Les sons provisoires : posés là où leur système est allumé, retirés ailleurs, sans jamais
## remplacer un évènement de sons.json.
##   godot --headless --audio-driver Dummy --path . -s res://scripts/test_sons_provisoires.gd

var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	var sons := root.get_node("Sons")
	var table: Dictionary = sons._lire_table()
	var communs: Array = table["evenements"].keys()
	var provisoires: Dictionary = table["provisoires"]
	_verifier(provisoires.keys().all(func(n: String) -> bool: return n not in communs),
		"aucun nom provisoire n'existe déjà dans sons.json")
	for nom: String in provisoires:
		var fiche: Dictionary = provisoires[nom]
		_verifier(fiche.get("provisoire") == true, "%s porte la marque « provisoire »" % nom)
		for chemin: String in fiche.get("fichiers", []):
			_verifier(ResourceLoader.exists(chemin), "%s existe" % chemin)

	table["evenements"] = {"connu": {"fichiers": []}}
	table["provisoires"] = {"connu": {"fichiers": [], "provisoire": true},
		"neuf": {"fichiers": ["res://assets/sons/os/os_0.ogg"], "provisoire": true}}
	Catalogue.choisir_reglages("essai+jeanzantest")
	sons.charger_table(table)
	await process_frame
	_verifier(not Catalogue.systeme_actif("sons_provisoires"), "éteints sur Jeanzantest")
	_verifier(not sons.evenements.has("neuf"), "Jeanzantest garde ses sons")
	Catalogue.choisir_reglages("essai")
	await process_frame
	await process_frame
	_verifier(sons.evenements.has("neuf"), "la carte d'essai reçoit l'évènement vide")
	_verifier(not sons.evenements["connu"].has("provisoire"), "un évènement de sons.json ne change pas")
	_verifier(sons.jouer("neuf") != null, "il se joue")
	Catalogue.choisir_reglages("")
	await process_frame
	await process_frame
	_verifier(sons.evenements.keys() == ["connu"], "retirés en quittant la carte")
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _verifier(ok: bool, texte: String) -> void:
	print("[OK] " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1
