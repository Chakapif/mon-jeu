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


func _verifier(condition: bool, intitule: String) -> void:
	print(("[OK]    " if condition else "[ECHEC] ") + intitule)
	if not condition:
		_echecs += 1
