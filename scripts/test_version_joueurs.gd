extends SceneTree
## =============================================================================
## test_version_joueurs.gd — La version des joueurs n'a rien de nos coulisses
## =============================================================================
##   godot --headless --path . -s res://scripts/test_version_joueurs.gd
## scripts/livraison/joueurs.gd. Sans le repère « joueurs » rien ne change ; avec lui
## (forcé ici), la carte d'essai s'ouvre sans F1, sans « À tester », sans terminal.

const VersionJoueurs := preload("res://scripts/livraison/joueurs.gd")
const Cartes := preload("res://scripts/cartes.gd")

var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	var d := VersionJoueurs.donnees()
	_verifier(not d.has("_illisible"), "data/joueurs.json se lit")
	_verifier(not OS.has_feature("joueurs"), "chez nous, pas de repère « joueurs »")

	VersionJoueurs.force = 0
	var systemes := {"terminal": true, "vagues": true}
	VersionJoueurs.eteindre(systemes)
	_verifier(systemes["terminal"] and systemes["vagues"], "sans le repère : aucun système éteint")
	_verifier(VersionJoueurs.option_permise("--terminal"), "sans le repère : --terminal permis")

	VersionJoueurs.force = 1
	VersionJoueurs.eteindre(systemes)
	_verifier(not systemes["terminal"] and systemes["vagues"], "avec le repère : terminal éteint, le jeu (vagues) reste")
	_verifier(not VersionJoueurs.option_permise("--terminal"), "avec le repère : --terminal refusé")
	var categories: Array[String] = ["entrees", "arbre", "perf"]
	_verifier(VersionJoueurs.categories_du_journal(categories) == ["entrees", "perf"], "avec le repère : le journal n'écrit pas l'arbre des nœuds")
	VersionJoueurs.force = 0
	_verifier(VersionJoueurs.categories_du_journal(categories) == categories, "sans le repère : le journal reste tel quel")
	VersionJoueurs.force = 1

	# L'écran des touches : ni fiches d'essai ni liste des essais, et rien d'autre ne manque.
	var themes: Array = JSON.parse_string(FileAccess.get_file_as_string("res://scripts/bdd/data/touches.json"))["themes"]
	var actions := func(liste: Array) -> Array:
		var noms := []
		for theme: Dictionary in liste:
			noms.append_array(theme["actions"].map(func(a: Array) -> String: return a[0]))
		return noms
	var retirees: Array = d.get("touches_retirees", [])
	var chez_eux: Array = VersionJoueurs.themes_des_touches(themes)
	_verifier(not retirees.is_empty() and retirees.all(func(a: String) -> bool: return a in actions.call(themes)), "touches à retirer connues : %s" % [retirees])
	_verifier(actions.call(chez_eux) == actions.call(themes).filter(func(a: String) -> bool: return not a in retirees), "avec le repère : l'écran des touches sans elles, le reste y est")
	_verifier(not chez_eux.any(func(t: Dictionary) -> bool: return t["titre"] == "Essais"), "aucun thème « Essais »")
	VersionJoueurs.force = 0
	_verifier(VersionJoueurs.themes_des_touches(themes) == themes, "sans le repère : l'écran des touches reste tel quel")
	VersionJoueurs.force = 1

	var connus := {}
	for chemin in ["res://scripts/bdd/data/systemes.json", "res://scripts/bdd/data/essai/systemes.json"]:
		connus.merge(JSON.parse_string(FileAccess.get_file_as_string(chemin)))
	for nom: String in d.get("systemes_eteints", []):
		_verifier(connus.has(nom), "système à éteindre connu : " + nom)
	var noeuds := {}
	for scene in ["res://scenes/essai.tscn", "res://scenes/mondes/grand_siege.tscn"]:
		var etat := (load(scene) as PackedScene).get_state()
		for i in etat.get_node_count():
			noeuds[str(etat.get_node_path(i)).trim_prefix("./")] = true
	for chemin: String in d.get("noeuds_retires", []):
		_verifier(noeuds.has(chemin), "nœud à retirer présent dans une carte : " + chemin)

	await _l_accueil()

	# La carte d'essai, comme chez un joueur.
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.is_node_ready() and i > 10:
			break
	for _i in 30:
		await process_frame
	_verifier(current_scene != null and current_scene.is_node_ready(), "la carte d'essai s'ouvre")
	_verifier(not current_scene.has_node("Essais/PanneauF1"), "pas de panneau F1")
	_verifier(not current_scene.has_node("Essais/PanneauEssais"), "pas de liste « À tester »")
	_verifier(get_first_node_in_group("panneau_f1") == null, "aucun panneau F1 ailleurs")
	_verifier(not Catalogue.systeme_actif("terminal") and not Catalogue.systeme_actif("actions_essai"), "terminal et porte éteints")
	_verifier(get_nodes_in_group("terminal").is_empty(), "aucun terminal posé")
	_verifier("terminal" in VersionJoueurs.eteints, "le catalogue a bien éteint le terminal de la carte d'essai")

	VersionJoueurs.force = -1
	print("\n%s : %d échec(s)" % ["ECHEC" if _echecs else "OK", _echecs])
	quit(1 if _echecs > 0 else 0)


# L'écran d'accueil : « Jouer » et « Autres mondes », tout tient dans l'écran, aucun mot de nos
# coulisses, et aucune carte ne manque.
func _l_accueil() -> void:
	root.size = Vector2i(1280, 720)
	change_scene_to_file(Cartes.ACCUEIL)
	for i in 60:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == Cartes.ACCUEIL and i > 5:
			break
	var ecran: Node = current_scene.get_node_or_null("AccueilJoueurs")
	_verifier(ecran != null, "l'accueil des joueurs est là")
	if ecran == null:
		return
	var textes: Dictionary = VersionJoueurs.donnees()["accueil"]
	_verifier(ecran.mot_du_bouton("Nouvelle partie", textes) == "Jouer" and ecran.mot_du_bouton("Sauvegarde illisible", textes) == "Jouer"
		and ecran.mot_du_bouton("Niveau 4, jouée le 27/12 à 14:05", textes) == "Continuer", "« Jouer », ou « Continuer » s'il y a une partie")
	var continue_: bool = ecran._bouton_jouer.text == "Continuer"  # une partie d'un essai d'avant peut être là
	_verifier(ecran._jouer.has_node("Nouvelle") == continue_, "« Nouvelle partie » seulement à côté de « Continuer »")
	await _une_page("première page", ["Autres mondes", "Options", "Crédits", "Quitter"], 6 if continue_ else 5)
	ecran.montrer(ecran._question)
	await _une_page("Nouvelle partie ?", ["Garder ma partie", "Recommencer"], 2)
	ecran.montrer(ecran._options)
	await _une_page("Options", ["Touches", "Retour"], 2)
	# Lu au lancement, avant que cet essai force la version des joueurs.
	var touches := root.get_node("Touches")
	touches.reglages["themes"] = VersionJoueurs.themes_des_touches(touches.reglages["themes"])
	ecran.montrer(ecran._touches)
	await _une_page("Touches", ["Bouger", "Retour"], -1)
	_ranger_une_partie(ecran)
	ecran.montrer_les_autres(true)
	await _une_page("Autres mondes", ["Découverte guidée", "Le premier monde", "Jeanzantest", "Retour"], -1)
	for carte: String in Cartes.CARTES:
		if carte != textes["histoire"] and Cartes.CARTES[carte].get("menu", true):
			_verifier(ecran._autres.get_node("Liste").has_node(NodePath(carte)), "autres mondes : « %s » y est" % carte)
	ecran.montrer_les_autres(false)
	_verifier(ecran._jouer.is_visible_in_tree() and not ecran._autres.visible, "Retour ramène à « Jouer »")
	for fichier in ["res://scripts/bdd/data/gare.json", "res://scripts/bdd/data/essai/gare.json"]:
		var trains: Array = JSON.parse_string(FileAccess.get_file_as_string(fichier))["destinations"]
		var dit := " ".join(VersionJoueurs.destinations(trains).map(func(d: Dictionary) -> String: return "%s : %s" % [d["nom"], d["texte"]]))
		_verifier(RegEx.create_from_string("(?i)carte d'essai|carte de jeu|brouillon").search(dit) == null, "le chauffeur du train : « %s »" % dit)
	VersionJoueurs.force = 0
	_verifier(VersionJoueurs.cartes(Cartes.CARTES) == Cartes.CARTES, "sans le repère : nos cartes gardent leurs noms et leurs textes")
	VersionJoueurs.force = 1


# Recommencer : l'ancienne partie change de nom, elle n'est jamais effacée. Sur un faux fichier.
func _ranger_une_partie(ecran: Node) -> void:
	var faux := "user://essai_accueil_%d.json" % OS.get_process_id()
	var f := FileAccess.open(faux, FileAccess.WRITE)
	f.store_string("{\"ancienne\": 7}")
	f.close()
	_verifier(ecran.ranger(faux) and not FileAccess.file_exists(faux), "la partie quitte sa place")
	var rangees := Array(DirAccess.get_files_at("user://")).filter(func(n: String) -> bool: return n.begins_with(faux.get_file() + ".remplacee-"))
	_verifier(rangees.size() == 1 and FileAccess.get_file_as_string("user://" + rangees[0]) == "{\"ancienne\": 7}", "elle est rangée à côté, entière %s" % [rangees])
	_verifier(ecran.ranger(faux), "sans partie, rien à ranger : on peut commencer")
	for nom: String in rangees:
		DirAccess.remove_absolute("user://" + nom)


func _une_page(nom: String, voulus: Array, combien: int) -> void:
	for i in 4:
		await process_frame
	var interdits := RegEx.create_from_string("(?i)essai|game designer|id[ée]es|provisoire|terminal|\\bF1\\b|\\bF2\\b")
	var place := root.get_visible_rect()
	var boutons := []
	var dehors := []
	var mots := []
	for vu: Control in current_scene.find_children("*", "Control", true, false):
		if not (vu is Label or vu is Button) or not vu.is_visible_in_tree():
			continue
		if vu is Button:
			boutons.append(vu.text)
		if not place.encloses(vu.get_global_rect()):
			dehors.append(vu.text)
		if interdits.search(vu.text) != null:
			mots.append(vu.text)
	_verifier(voulus.all(func(v: String) -> bool: return v in boutons) and (combien < 0 or boutons.size() == combien), "%s : ses boutons %s" % [nom, boutons])
	_verifier(dehors.is_empty(), "%s : tout tient dans %s %s" % [nom, place.size, dehors])
	_verifier(mots.is_empty(), "%s : aucun mot de nos coulisses %s" % [nom, mots])


func _verifier(condition: bool, intitule: String) -> void:
	print(("[OK]    " if condition else "[ECHEC] ") + intitule)
	if not condition:
		_echecs += 1
