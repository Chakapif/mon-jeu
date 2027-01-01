extends SceneTree
## =============================================================================
## test_talents_ailleurs.gd — L'arbre de talents ne touche ni la carte de jeu ni Jeanzantest
## =============================================================================
##   godot --headless --path . -s res://scripts/test_talents_ailleurs.gd
## Ce que savait un héros sur ces deux cartes, avec chaque tenue, avant les douze points : relevé
## dans la version ab440c17e par ce même test (« -- relever » l'écrit). Il doit rester le même,
## au mot près : sorts connus, barre, vie, mana, attaque et force de chaque sort.

const ATTENDU := "res://scripts/parties_d_essai/talents_ailleurs.json"
const TENUES := {"sans rien": [], "chevalier": ["cuirasse", "epee"], "elfe": ["cape_elfe", "arc"], "mage": ["robe_magicien", "baton"]}

var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print("[OK]    " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _lancer() -> void:
	root.get_node("Sauvegarde").actif = false
	var joueur := root.get_node("Joueur")
	var vu := {}
	for carte: String in ["jeu", "jeanzantest"]:
		Catalogue.choisir_reglages("" if carte == "jeu" else "essai+jeanzantest")
		_verifier(not Catalogue.systeme_actif("arbre_talents"), "%s : l'arbre y est éteint" % carte)
		for tenue: String in TENUES:
			for niveau: int in [1, 4, 20, 60]:
				joueur.reinitialiser()
				joueur.talents.relire_les_arbres({})
				joueur.personnage.gagner_niveaux(niveau - joueur.personnage.obtenir_niveau())
				for objet: String in TENUES[tenue]:
					var place: String = Catalogue.obtenir_objet(objet).get("emplacement", "")
					joueur.inventaire.ajouter(objet)
					joueur.equiper(place, objet)
				joueur.actualiser_le_style()
				vu["%s, %s, niveau %d" % [carte, tenue, niveau]] = _releve(joueur)
	if "relever" in OS.get_cmdline_user_args():
		print("RELEVÉ " + JSON.stringify(vu))
		quit()
		return
	var attendu: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ATTENDU))
	_verifier(attendu.size() == vu.size(), "%d héros comparés" % vu.size())
	var relu: Dictionary = JSON.parse_string(JSON.stringify(vu))
	for cas: String in attendu:
		_verifier(relu.get(cas) == attendu[cas], "%s : rien n'a changé%s" % [cas, "" if relu.get(cas) == attendu[cas] else " ; attendu %s, vu %s" % [attendu[cas], relu.get(cas)]])
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _releve(joueur: Node) -> Dictionary:
	var p: Personnage = joueur.personnage
	var connus: Array = p.sorts.obtenir_sorts_connus().map(func(s: Sort) -> String: return s.id)
	connus.sort()
	var forces := {}
	for id: String in connus:
		var fiche: Dictionary = joueur.capacite(id)
		forces[id] = [fiche.get("degats", 0), snappedf(float(fiche.get("delai_recharge", 0.0)), 0.01), fiche.get("cout_mana", 0)]
	return {"connus": connus, "barre": p.sorts.obtenir_barre(), "vie": p.obtenir_pv_max(), "mana": p.obtenir_mana_max(),
		"attaque": snappedf(joueur.base_automatique(), 0.01), "sorts": forces, "points": joueur.talents.points_restants()}
