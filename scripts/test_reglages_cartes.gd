extends SceneTree
## =============================================================================
## test_reglages_cartes.gd — Réglages par carte, et les règles des deux cartes
## =============================================================================
##   godot --headless --path . -s res://scripts/test_reglages_cartes.gd
## Règles : les mécanismes sont communs, une carte ne contient que ce qui est
## posé, ce qui est activé et ses réglages différents ; rien n'existe en double.

const Cartes := preload("res://scripts/cartes.gd")
const DONNEES := "res://scripts/bdd/data/"

var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _ouvrir(chemin: String) -> void:
	change_scene_to_file(chemin)
	for i in 600:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == chemin:
			break
	for i in 5:
		await process_frame


# Le sort que le joueur tient en main : relu quand les réglages changent.
func _sort_du_joueur() -> Object:
	return root.get_node("Joueur").personnage.sorts.obtenir_sort("foudre")


func _lancer() -> void:
	print("\n-- Réglages --")
	var commune := float(Catalogue.obtenir_capacite("foudre")["portee"])
	_verifier(not Catalogue.systeme_actif("bois") and Catalogue.reglage("hauteur_abandon") == 0.0,
		"données communes : ni bois ni hauteur d'abandon")
	var avant := _sort_du_joueur()
	await _ouvrir(Cartes.CARTES["essai"]["scene"])
	_verifier(Catalogue.obtenir_capacite("foudre")["portee"] == 20.0, "carte d'essai : foudre à 20 m")
	_verifier(_sort_du_joueur() != avant, "les capacités du joueur sont relues")
	_verifier(Catalogue.systeme_actif("bois") and Catalogue.reglage("hauteur_abandon") == 5.0,
		"carte d'essai : bois allumé, abandon à 5 m")
	_verifier(Catalogue.lister_erreurs().is_empty(), "différences valides %s" % [Catalogue.lister_erreurs()])
	await _ouvrir(Cartes.CARTES["jeu"]["scene"])
	_verifier(Catalogue.obtenir_capacite("foudre")["portee"] == commune
		and not Catalogue.systeme_actif("bois") and Catalogue.reglage("hauteur_abandon") == 0.0,
		"carte de jeu : rien de l'essai")
	await _ouvrir(Cartes.CARTES["essai"]["scene"])
	await _ouvrir(Cartes.ACCUEIL)
	_verifier(Catalogue.obtenir_capacite("foudre")["portee"] == commune, "accueil : données communes")

	print("\n-- Règles --")
	for carte in Cartes.CARTES.values():
		if carte["reglages"] != "":
			_controler_differences(DONNEES + carte["reglages"] + "/")
	var communs: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DONNEES + "systemes.json"))
	var essais: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DONNEES + "essai/systemes.json"))
	# Tant que le panneau d'essai ne sait pas le rallumer, rien du jeu n'est éteint.
	_verifier(essais.keys().all(func(nom) -> bool: return essais[nom] == true or communs.get(nom) != true),
		"tout système de la carte de jeu est aussi sur la carte d'essai")
	_verifier(_fichiers("res://scenes/essais", ["gd", "cs", "gdshader"]).is_empty(),
		"aucun mécanisme dans scenes/essais/")
	var motif := RegEx.create_from_string("(==|!=)\\s*\"(essai|jeu)\"|\"(essai|jeu)\"\\s*(==|!=)")
	var fautifs := _fichiers("res://scripts", ["gd"]).filter(func(f: String) -> bool:
		return not f.get_file().begins_with("test_") and motif.search(FileAccess.get_file_as_string(f)) != null)
	_verifier(fautifs.is_empty(), "aucun script commun ne teste le nom de la carte %s" % [fautifs])
	var vus := {}
	var doubles: Array = []
	for f in _fichiers("res://scripts", ["gd"]) + _fichiers("res://scenes", ["tscn", "gd"]):
		var empreinte := FileAccess.get_md5(f)
		if vus.has(empreinte):
			doubles.append([vus[empreinte], f])
		vus[empreinte] = f
	_verifier(doubles.is_empty(), "aucun script ni scène en double %s" % [doubles])
	# essai.tscn hérite : hors de la racine, elle n'écrit que sous Essais.
	var noeud := RegEx.create_from_string("\\[node name=\"([^\"]+)\"([^\\]]*)\\]")
	var parent := RegEx.create_from_string("parent=\"([^\"]*)\"")
	var repetes: Array = []
	for trouve in noeud.search_all(FileAccess.get_file_as_string(Cartes.CARTES["essai"]["scene"])):
		var p := parent.search(trouve.get_string(2))
		if p == null:
			continue  # la racine héritée
		var chez := p.get_string(1)
		if not (chez == "." and trouve.get_string(1) == "Essais") and not chez.begins_with("Essais"):
			repetes.append(trouve.get_string(1))
	_verifier(repetes.is_empty(), "essai.tscn ne répète aucun nœud de main.tscn %s" % [repetes])

	print("\n%s" % ("TOUT EST OK" if _echecs == 0 else "%d ECHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


# Chaque différence vise une valeur commune et la change vraiment.
func _controler_differences(dossier: String) -> void:
	for fichier in _fichiers(dossier, ["json"]):
		var ici = JSON.parse_string(FileAccess.get_file_as_string(fichier))
		var commun = JSON.parse_string(FileAccess.get_file_as_string(DONNEES + fichier.get_file()))
		var inutiles: Array = []
		if ici is Array and commun is Array:
			for difference in ici:
				var origine: Array = commun.filter(func(e) -> bool: return e.get("id") == difference.get("id"))
				for cle in difference:
					if cle != "id" and (origine.is_empty() or _egal(origine[0].get(cle), difference[cle])):
						inutiles.append("%s.%s" % [difference.get("id"), cle])
		elif ici is Dictionary and commun is Dictionary:
			for cle in ici:
				if not commun.has(cle) or _egal(commun[cle], ici[cle]):
					inutiles.append(cle)
		else:
			inutiles.append("forme différente du fichier commun")
		_verifier(inutiles.is_empty(), "%s : que des différences %s" % [fichier.get_file(), inutiles])


func _egal(a, b) -> bool:
	return typeof(a) == typeof(b) and a == b


func _fichiers(dossier: String, extensions: Array) -> Array:
	var resultat: Array = []
	for nom in DirAccess.get_files_at(dossier):
		if nom.get_extension() in extensions:
			resultat.append(dossier.path_join(nom))
	for sous in DirAccess.get_directories_at(dossier):
		resultat.append_array(_fichiers(dossier.path_join(sous), extensions))
	return resultat
