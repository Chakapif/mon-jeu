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


func _json(chemin: String):
	return JSON.parse_string(FileAccess.get_file_as_string(chemin)) if FileAccess.file_exists(chemin) else null


# Les différences des couches de [param sous] ("essai+jeanzantest"), l'une sur
# l'autre dans l'ordre ; null si aucune n'a ce fichier.
func _somme(sous: String, table: String):
	var somme = null
	for couche in sous.split("+", false):
		var ici = _json(DONNEES + couche + "/" + table + ".json")
		if ici != null:
			somme = ici if somme == null else _appliquer(somme, ici, true)
	return somme


# [param dessous] avec les différences [param dessus]. [param ajouter] : une entrée
# de liste que dessous n'a pas est ajoutée.
func _appliquer(dessous, dessus, ajouter := false):
	if dessous is Dictionary:
		return dessous.merged(dessus, true)
	var resultat: Array = dessous.duplicate(true)
	for difference in dessus:
		var rang: int = resultat.find_custom(func(e) -> bool: return e.get("id") == difference.get("id"))
		if rang >= 0:
			resultat[rang].merge(difference, true)
		elif ajouter:
			resultat.append(difference)
	return resultat


# Ce que les données disent attendre : le fichier commun, puis, sur la carte
# d'essai, ses différences. Rien ici ne fige le contenu du moment.
func _controler_valeurs(carte: String, ou: String) -> void:
	var sous: String = "" if carte == "" else Cartes.CARTES[carte]["reglages"]
	var faux: Array = []
	for table in ["systemes", "reglages", "capacites"]:
		var commun = _json(DONNEES + table + ".json")
		var ici = _somme(sous, table) if sous != "" else null
		if table == "capacites":
			# Toute valeur différente sur une carte, vérifiée sur chacune.
			for difference in _somme("+".join(Cartes.CARTES.values().map(func(c) -> String: return c["reglages"])), table):
				for cle in difference:
					if cle == "id":
						continue
					var attendu = commun.filter(func(e) -> bool: return e.get("id") == difference["id"])[0].get(cle)
					if ici != null:
						for e in ici:
							if e.get("id") == difference["id"]:
								attendu = e.get(cle, attendu)
					if Catalogue.obtenir_capacite(difference["id"]).get(cle) != attendu:
						faux.append("%s.%s" % [difference["id"], cle])
			continue
		var attendus: Dictionary = commun.duplicate()
		if ici != null:
			attendus.merge(ici, true)
		for nom in attendus:
			if nom.begins_with("_"):
				continue
			var lu = Catalogue.systeme_actif(nom) if table == "systemes" else Catalogue.reglage(nom)
			if lu != (attendus[nom] if table == "systemes" else float(attendus[nom])):
				faux.append(nom)
	_verifier(faux.is_empty(), "%s : systèmes, réglages et capacités comme les données %s" % [ou, faux])


func _lancer() -> void:
	print("\n-- Réglages --")
	_controler_valeurs("", "au départ")
	var avant := _sort_du_joueur()
	await _ouvrir(Cartes.CARTES["essai"]["scene"])
	_controler_valeurs("essai", "carte d'essai")
	await _ouvrir(Cartes.CARTES["jeanzantest"]["scene"])
	_controler_valeurs("jeanzantest", "Jeanzantest")
	await _ouvrir(Cartes.CARTES["essai"]["scene"])
	_verifier(_sort_du_joueur() != avant, "les capacités du joueur sont relues")
	_verifier(Catalogue.lister_erreurs().is_empty(), "différences valides %s" % [Catalogue.lister_erreurs()])
	await _ouvrir(Cartes.CARTES["jeu"]["scene"])
	_controler_valeurs("jeu", "carte de jeu, rien de l'essai")
	await _ouvrir(Cartes.CARTES["essai"]["scene"])
	await _ouvrir(Cartes.ACCUEIL)
	_controler_valeurs("", "accueil")

	print("\n-- Règles --")
	for carte in Cartes.CARTES.values():
		if carte["reglages"] != "":
			_controler_differences(carte["reglages"])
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

	_controler_inclusion()

	print("\n%s" % ("TOUT EST OK" if _echecs == 0 else "%d ECHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


# Tout ce qui est sur la carte de jeu est sur la carte d'essai (pas l'inverse),
# et rien n'y est deux fois.
func _controler_inclusion() -> void:
	var communs: Dictionary = _json(DONNEES + "systemes.json")
	var essais: Dictionary = _json(DONNEES + "essai/systemes.json")
	# Éteint sur l'essai : permis s'il a son interrupteur (F1 et /systeme), donc
	# s'il est déclaré dans le fichier commun.
	var sans := essais.keys().filter(func(nom) -> bool: return not communs.has(nom))
	_verifier(sans.is_empty(), "tout système de la carte d'essai a son interrupteur %s" % [sans])

	var jeu: Node = load(Cartes.CARTES["jeu"]["scene"]).instantiate()
	var essai: Node = load(Cartes.CARTES["essai"]["scene"]).instantiate()
	# Seulement les nœuds écrits dans les scènes : ceux que Godot ajoute (barres de
	# défilement) n'ont pas de propriétaire, et leur nom change à chaque fois.
	var absents: Array = jeu.find_children("*").map(
		func(n: Node) -> String: return String(jeu.get_path_to(n))).filter(
		func(chemin: String) -> bool: return not essai.has_node(chemin))
	_verifier(absents.is_empty(), "chaque nœud de la carte de jeu est sur la carte d'essai %s" % [absents.slice(0, 5)])
	jeu.free()
	essai.free()

	var textes: Array = [Cartes.CARTES["jeu"]["scene"], Cartes.CARTES["essai"]["scene"]].map(
		func(f: String) -> String: return FileAccess.get_file_as_string(f))
	var deux_fois := _fichiers("res://scenes/essais", ["tscn"]).filter(func(f: String) -> bool:
		return textes.all(func(t: String) -> bool: return t.contains('path="%s"' % f)))
	_verifier(deux_fois.is_empty(), "aucun essai posé sur les deux cartes %s" % [deux_fois])


# Chaque différence vise une valeur commune et la change vraiment, par rapport aux
# couches posées avant la sienne ("essai+jeanzantest" : l'essai, puis Jeanzantest).
func _controler_differences(sous: String) -> void:
	var dessous := ""
	for couche in sous.split("+", false):
		_verifier(DirAccess.dir_exists_absolute(DONNEES + couche), "%s : le dossier existe" % couche)
		_controler_une_couche(couche, dessous)
		dessous += "+" + couche


func _controler_une_couche(couche: String, dessous: String) -> void:
	for fichier in _fichiers(DONNEES + couche, ["json"]):
		var ici = JSON.parse_string(FileAccess.get_file_as_string(fichier))
		var commun = JSON.parse_string(FileAccess.get_file_as_string(DONNEES + fichier.get_file()))
		var avant = _somme(dessous, fichier.get_file().get_basename())
		if avant != null:
			commun = _appliquer(commun, avant)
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
