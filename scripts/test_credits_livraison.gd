extends SceneTree
## =============================================================================
## test_credits_livraison.gd — Échap > Crédits : tous les auteurs, les licences, le code
## =============================================================================
##   godot --headless --path . -s res://scripts/test_credits_livraison.gd
## scripts/livraison/credits.gd lit assets/CREDITS.md et assets/icones/CREDITS.md.

const Credits := preload("res://scripts/livraison/credits.gd")

var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	var texte := Credits.texte()
	_verifier(Credits.DEPOT in texte and "AGPL" in texte, "le lien vers le code et la licence du jeu")
	_verifier("Godot" in texte and "MIT" in texte, "Godot et sa licence")
	for source: Array in Credits.SOURCES:
		var md := FileAccess.get_file_as_string(source[1])
		var rangs := 0
		var manquants := []
		var i_auteur := -1
		for l: String in md.split("\n"):
			if not l.begins_with("| ") or Credits._separation(l):
				continue
			var cases := Array(l.trim_prefix("|").trim_suffix("|").split("|")).map(func(c: String) -> String: return c.strip_edges())
			if "Auteur" in cases:
				i_auteur = cases.find("Auteur")
				continue
			rangs += 1
			var auteur := Credits._propre(cases[i_auteur]) if i_auteur >= 0 and i_auteur < cases.size() else ""
			if auteur.length() > 2 and not auteur.begins_with("voir ") and not auteur.begins_with("ceux ") \
					and not auteur.ends_with(" de") and not auteur in ["nous", "le projet"] and not auteur.left(12) in texte:
				manquants.append(auteur)
		_verifier(rangs > 5 and manquants.is_empty(), "%s : %d lignes, auteurs absents des crédits : %s" % [source[1], rangs, manquants.slice(0, 5)])
	var dossiers := []
	for d in DirAccess.get_directories_at("res://assets"):
		if RegEx.create_from_string("(^|[\\s(«])" + d + "/").search(texte) != null:
			dossiers.append(d)
	_verifier(dossiers.is_empty(), "aucun de nos dossiers nommé dans les crédits : %s" % [dossiers])
	_verifier(texte.count("[b]") == 1, "une seule liste, sans rubrique (un seul titre en gras)")
	var lignes := Array(Credits.auteurs())
	var tries := lignes.duplicate()
	tries.sort_custom(func(a: String, b: String) -> bool: return a.split(" — ")[0].to_lower() < b.split(" — ")[0].to_lower())
	_verifier(lignes.size() > 30 and lignes.map(func(l: String) -> String: return l.split(" — ")[0]) == tries.map(func(l: String) -> String: return l.split(" — ")[0]), "rangée par auteur (%d auteurs)" % lignes.size())
	_verifier(not "[" in Credits.texte_brut(), "le texte brut n'a plus de BBCode")
	_verifier("The Dark Mod team" in texte, "la ligne qui suit du texte, après le tableau, compte aussi")
	_verifier("Lorc" in texte and "Delapouite" in texte, "les auteurs des icônes")
	_verifier("voix de synthèse" in texte, "les voix faites par une machine sont dites")

	var fenetre := Credits.ouvrir(root)
	await process_frame
	var bouton := fenetre.find_child("Fermer", true, false) as Button
	_verifier(fenetre.find_child("Texte", true, false) is RichTextLabel and bouton != null, "la fenêtre s'ouvre, avec son texte et Fermer")
	bouton.pressed.emit()
	await process_frame
	_verifier(not is_instance_valid(fenetre), "Fermer la ferme")

	print("\n%s : %d échec(s)" % ["ECHEC" if _echecs else "OK", _echecs])
	quit(1 if _echecs > 0 else 0)


func _verifier(condition: bool, intitule: String) -> void:
	print(("[OK]    " if condition else "[ECHEC] ") + intitule)
	if not condition:
		_echecs += 1
