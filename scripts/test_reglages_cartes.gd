extends SceneTree
## =============================================================================
## test_reglages_cartes.gd — Réglages par carte, et les règles des deux cartes
## =============================================================================
##   godot --headless --path . -s res://scripts/test_reglages_cartes.gd
## Règles : les mécanismes sont communs, une carte ne contient que ce qui est
## posé, ce qui est activé et ses réglages différents ; rien n'existe en double.

## Les données d'une chose de la carte d'essai seulement : pas de fichier commun à comparer.
const SEULS := ["osric.json"]
const Cartes := preload("res://scripts/cartes.gd")
const Monde := preload("res://scripts/monde/monde.gd")
const DONNEES := "res://scripts/bdd/data/"
## Le terrain et les lieux d'un monde à part, jamais des différences avec la carte d'essai.
const FICHIERS_D_UN_MONDE := ["monde.json", "lieux.json"]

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
				var attendue := _fiche_attendue(difference["id"], commun, ici)
				var cles: Array = difference.keys()
				for change: Dictionary in difference.get("si_systeme", {}).values():
					cles.append_array(change.keys())
				for cle in cles:
					if cle != "id" and Catalogue.obtenir_capacite(difference["id"]).get(cle) != attendue.get(cle):
						faux.append("%s.%s" % [difference["id"], cle])
			continue
		var attendus: Dictionary = commun.duplicate()
		if ici != null:
			attendus.merge(ici, true)
		if table == "systemes":
			var reserves: Dictionary = _json(DONNEES + "systemes_reserves.json")
			var couche := sous.get_slice("+", sous.get_slice_count("+") - 1)
			var chez_elle = _json(DONNEES + couche + "/systemes.json") if couche != "" else null
			for nom in reserves:
				# « x? » : allumé dans son propre dossier. Seulement hérité, il reste éteint.
				var permis: bool = carte + "?" in reserves[nom] and chez_elle != null and chez_elle.get(nom) == true
				if attendus.has(nom) and (carte if carte != "" else "jeu") not in reserves[nom] and not permis:
					attendus[nom] = false
		for nom in attendus:
			if nom.begins_with("_"):
				continue
			var lu = Catalogue.systeme_actif(nom) if table == "systemes" else Catalogue.reglage(nom)
			if lu != (attendus[nom] if table == "systemes" else float(attendus[nom])):
				faux.append(nom)
	_verifier(faux.is_empty(), "%s : systèmes, réglages et capacités comme les données %s" % [ou, faux])


# La fiche commune, celle de la carte par-dessus, puis ce que ses systèmes y changent.
func _fiche_attendue(id: String, commun: Array, ici) -> Dictionary:
	var fiche: Dictionary = commun.filter(func(e) -> bool: return e.get("id") == id)[0].duplicate()
	for e in ici if ici != null else []:
		if e.get("id") == id:
			fiche.merge(e, true)
	var selon: Dictionary = fiche.get("si_systeme", {})
	fiche.erase("si_systeme")
	for nom: String in selon:
		if Catalogue.systeme_actif(nom):
			fiche.merge(selon[nom], true)
	return fiche


# Nos vitesses et nos coups pour ces trois-là ne valent que sur la carte d'essai. Ailleurs :
# la fiche commune, et ce que la carte écrit elle-même.
func _controler_les_gros_ennemis(carte: String) -> void:
	var nommer := func(d: Dictionary) -> String: return d["cle"]
	var cochables := Catalogue.lister_differences().map(nommer)
	for id: String in ["infernal", "squelette_chevalier", "squelette_golem"]:
		var essai := _fiche_brute("essai/", id)
		var voulue := _fiche_brute("", id).merged(_fiche_brute(carte + "/", id), true)
		var faux := essai.keys().filter(func(cle: String) -> bool:
			var vide: Variant = {} if essai[cle] is Dictionary else ("" if essai[cle] is String else 0.0)
			return cle != "id" and Catalogue.obtenir_pnj(id)[cle] != voulue.get(cle, vide))
		_verifier(essai.size() > 1 and faux.is_empty(), "%s, %s : %s m/s, %s" % [carte, id,
			Catalogue.obtenir_pnj(id)["vitesse"], "les valeurs de l'essai" if carte == "essai" else "la fiche commune %s" % [faux]])
		_verifier(cochables.has(id + ".vitesse") == (carte == "essai" or _fiche_brute(carte + "/", id).has("vitesse")),
			"  et F1 n'y propose que ce qui y vaut")


func _fiche_brute(couche: String, id: String) -> Dictionary:
	if not FileAccess.file_exists(DONNEES + couche + "pnjs.json"):
		return {}
	var trouvees: Array = _json(DONNEES + couche + "pnjs.json").filter(func(e: Dictionary) -> bool: return e["id"] == id)
	return {} if trouvees.is_empty() else trouvees[0]


func _lancer() -> void:
	print("\n-- Réglages --")
	_controler_valeurs("", "au départ")
	var avant := _sort_du_joueur()
	await _ouvrir(Cartes.CARTES["essai"]["scene"])
	_controler_valeurs("essai", "carte d'essai")
	_controler_les_gros_ennemis("essai")
	await _ouvrir(Cartes.CARTES["jeanzantest"]["scene"])
	_controler_valeurs("jeanzantest", "Jeanzantest")
	_controler_les_gros_ennemis("jeanzantest")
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
	_controler_les_reserves()

	print("\n%s" % ("TOUT EST OK" if _echecs == 0 else "%d ECHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


# Des données d'essai : « reserve » est réservé à la carte d'essai, « ordinaire » non,
# et la carte d'essai allume les deux. Une carte « fille » reprend ses réglages.
func _controler_les_reserves() -> void:
	print("\n-- Systèmes réservés à certaines cartes --")
	for nom in _json(DONNEES + "systemes_reserves.json"):
		if not nom.begins_with("_"):
			var citees: Array = _json(DONNEES + "systemes_reserves.json")[nom]
			# « x? » : seulement permis.
			_verifier(citees.all(func(c) -> bool: return Cartes.CARTES.has(c.trim_suffix("?"))), "« %s » : cartes connues %s" % [nom, citees])
	_controler_ceux_de_jeanzantest()
	var copie := "user://test_reserves/"
	DirAccess.make_dir_recursive_absolute(copie)
	for fichier in DirAccess.get_files_at(DONNEES):
		DirAccess.copy_absolute(DONNEES + fichier, copie + fichier)
	var allumes := {"reserve": true, "ordinaire": true}
	_ecrire_json(copie + "systemes.json", _json(DONNEES + "systemes.json").merged({"reserve": false, "ordinaire": false}))
	_ecrire_json(copie + "systemes_reserves.json", {"reserve": ["essai"]})
	_ecrire_json(copie + "essai/systemes.json", allumes)
	# Que l'héritage se fasse par copie (ce dossier) ou par couches (« essai », puis « fille »).
	_ecrire_json(copie + "essai+fille/systemes.json", allumes)
	Catalogue.dossier = copie
	Catalogue.choisir_reglages("essai")
	Catalogue.recharger()
	_verifier(Catalogue.systeme_actif("reserve") and Catalogue.lister_systemes().has("reserve"),
		"sur la carte citée, il s'allume, et F1 le montre")
	Catalogue.forcer_systeme("reserve", false)
	_verifier(not Catalogue.systeme_actif("reserve"), "F1 peut l'y éteindre")
	Catalogue.choisir_reglages("essai+fille")
	_verifier(Catalogue.systeme_actif("ordinaire") and not Catalogue.systeme_actif("reserve"),
		"une carte qui en hérite a le système ordinaire, pas le réservé")
	Catalogue.forcer_systeme("reserve", true)
	_verifier(not Catalogue.systeme_actif("reserve") and not Catalogue.lister_systemes().has("reserve"),
		"même forcé, il reste éteint, et F1 ne le montre pas")
	Catalogue.choisir_reglages("")
	Catalogue.forcer_systeme("reserve", true)
	_verifier(not Catalogue.systeme_actif("reserve"), "sur la carte de jeu non plus")
	_ecrire_json(copie + "systemes_reserves.json", {"reserve": ["essai", "fille"]})
	Catalogue.choisir_reglages("essai+fille")
	_verifier(Catalogue.systeme_actif("reserve"), "la carte fille citée à son tour, il s'y allume")
	_ecrire_json(copie + "systemes_reserves.json", {"reserve": ["essai", "fille?"]})
	Catalogue.recharger()
	_verifier(not Catalogue.systeme_actif("reserve") and not Catalogue.lister_systemes().has("reserve"),
		"« fille? » : elle n'en hérite toujours pas")
	_ecrire_json(copie + "fille/systemes.json", {"reserve": true})
	Catalogue.recharger()
	_verifier(Catalogue.systeme_actif("reserve"), "mais elle peut l'allumer dans son dossier")
	_ecrire_json(copie + "fille/systemes.json", {"reserve": false})
	Catalogue.recharger()
	_verifier(not Catalogue.systeme_actif("reserve"), "ou l'y laisser éteint")
	_ecrire_json(copie + "systemes_reserves.json", {"faute_de_frappe": ["essai"]})
	Catalogue.recharger()
	_verifier(str(Catalogue.lister_erreurs()).contains("faute_de_frappe"), "un nom inconnu est signalé")
	_controler_une_fiche_reservee(copie)
	Catalogue.dossier = ""
	Catalogue.choisir_reglages("essai")
	Catalogue.recharger()
	for sous in ["essai/", "essai+fille/", "fille/", ""]:
		for fichier in DirAccess.get_files_at(copie + sous):
			DirAccess.remove_absolute(copie + sous + fichier)
		DirAccess.remove_absolute(copie + sous)


# « pnjs.infernal » réservé à la carte d'essai : la fille lit la fiche commune, et garde
# ce qu'elle change elle-même.
func _controler_une_fiche_reservee(copie: String) -> void:
	_ecrire_json(copie + "systemes_reserves.json", {"pnjs.infernal": ["essai"], "pnjs.faute_de_frappe": ["essai"]})
	_ecrire_json(copie + "essai/pnjs.json", [{"id": "infernal", "vitesse": 9.0, "degats": 70}])
	_ecrire_json(copie + "fille/pnjs.json", [{"id": "infernal", "degats": 7}])
	var lire := func(carte: String) -> Array:
		Catalogue.choisir_reglages(carte)
		Catalogue.recharger()
		return [Catalogue.obtenir_pnj("infernal")["vitesse"], Catalogue.obtenir_pnj("infernal")["degats"]]
	var commune: Array = lire.call("")
	_verifier(lire.call("essai") == [9.0, 70], "fiche réservée : ses différences valent sur la carte citée")
	_verifier(str(Catalogue.lister_erreurs()).contains("pnjs.faute_de_frappe"), "une fiche inconnue est signalée")
	_verifier(lire.call("essai+fille") == [commune[0], 7], "une carte qui en hérite : la fiche commune, et ses propres différences")
	_ecrire_json(copie + "systemes_reserves.json", {"pnjs.infernal": ["essai", "fille"]})
	_verifier(lire.call("essai+fille") == [9.0, 7], "citée à son tour, elle en hérite")
	DirAccess.remove_absolute(copie + "fille/pnjs.json")
	DirAccess.remove_absolute(copie + "fille/")


# Cochés dans F1 sur la carte d'essai, ils y casseraient la barre de sorts et les vagues.
func _controler_ceux_de_jeanzantest() -> void:
	var siens := ["styles", "ameliorations", "blancs_en_or", "assauts", "touche_5_etourdi", "vendre_les_blancs", "alerte_de_vie", "herse", "commande_restart",
		"dragon_sur_l_ile", "fenetre_equipement", "reveil_blanc", "epreuves", "quatre_coups", "coups_en_garde"]
	for reglages in ["", "essai"]:
		Catalogue.choisir_reglages(reglages)
		for nom in siens:
			Catalogue.forcer_systeme(nom, true)
		var restes := siens.filter(func(nom: String) -> bool:
			return Catalogue.systeme_actif(nom) or Catalogue.lister_systemes().has(nom))
		_verifier(restes.is_empty(), "%s : ni F1 ni /systeme n'y allument ceux de Jeanzantest %s" % [
			"carte d'essai" if reglages != "" else "carte de jeu", restes])
	Catalogue.choisir_reglages(Cartes.CARTES["jeanzantest"]["reglages"])
	_verifier(siens.all(func(nom: String) -> bool: return Catalogue.systeme_actif(nom) and Catalogue.lister_systemes().has(nom)),
		"sur Jeanzantest, ils sont allumés, et F1 les montre")
	Catalogue.forcer_systeme("styles", false)
	_verifier(not Catalogue.systeme_actif("styles"), "et F1 peut les y éteindre")
	Catalogue.forcer_systeme("styles", true)


func _ecrire_json(chemin: String, contenu: Variant) -> void:
	DirAccess.make_dir_recursive_absolute(chemin.get_base_dir())
	var fichier := FileAccess.open(chemin, FileAccess.WRITE)
	fichier.store_string(JSON.stringify(contenu))
	fichier.close()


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


# Chaque différence vise une valeur commune. La première couche la change vraiment.
# Une couche posée sur une autre ("essai+jeanzantest") peut répéter une valeur : elle la
# garde quand la carte d'essai change la sienne.
func _controler_differences(sous: String) -> void:
	var couches := sous.split("+", false)
	for rang in couches.size():
		_verifier(DirAccess.dir_exists_absolute(DONNEES + couches[rang]), "%s : le dossier existe" % couches[rang])
		_controler_une_couche(couches[rang], rang == 0)


func _controler_une_couche(couche: String, premiere: bool) -> void:
	for fichier in _fichiers(DONNEES + couche, ["json"]):
		var ici = JSON.parse_string(FileAccess.get_file_as_string(fichier))
		if couche.begins_with(Monde.PREFIXE) and (fichier.get_file() in FICHIERS_D_UN_MONDE or not FileAccess.file_exists(DONNEES + fichier.get_file())):
			continue  # les données du monde lui-même : elles ne changent rien à la carte d'essai
		if fichier.get_file() in SEULS and not FileAccess.file_exists(DONNEES + fichier.get_file()):
			continue  # ce qu'il décrit n'existe que sur cette carte
		if (fichier.get_base_dir() + "/").begins_with(DONNEES + couche + "/histoire/"):
			continue  # ses fiches n'existent que sur cette carte (scripts/histoire/recit.gd)
		var commun = JSON.parse_string(FileAccess.get_file_as_string(DONNEES + fichier.get_file()))
		var inutiles: Array = []
		if ici is Array and commun is Array:
			for difference in ici:
				var origine: Array = commun.filter(func(e) -> bool: return e.get("id") == difference.get("id"))
				for cle in difference:
					if cle != "id" and (origine.is_empty() or premiere and _egal(origine[0].get(cle), difference[cle])):
						inutiles.append("%s.%s" % [difference.get("id"), cle])
		elif ici is Dictionary and commun is Dictionary:
			for cle in ici:
				if str(cle).begins_with("_"):
					continue  # une remarque pour qui lit le fichier
				if not commun.has(cle) or premiere and _egal(commun[cle], ici[cle]):
					inutiles.append(cle)
		else:
			inutiles.append("forme différente du fichier commun")
		_verifier(inutiles.is_empty(), "%s/%s : %s %s" % [couche, fichier.get_file(),
			"que des différences" if premiere else "que des valeurs connues", inutiles])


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
