extends SceneTree
## Les sons provisoires : posés là où leur système est allumé, retirés ailleurs. Un évènement
## de sons.json ne change que si le provisoire porte « remplace », et revient ensuite.
##   godot --headless --audio-driver Dummy --path . -s res://scripts/test_sons_provisoires.gd

var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	var sons := root.get_node("Sons")
	var table: Dictionary = sons._lire_table()
	var communs: Array = table["evenements"].keys()
	var provisoires: Dictionary = table["provisoires"]
	var doubles: Array = provisoires.keys().filter(func(n: String) -> bool:
		return n in communs and not provisoires[n].get("remplace", false))
	_verifier(doubles.is_empty(), "un nom provisoire qui existe déjà dans sons.json porte « remplace » %s" % [doubles])
	# La boule de feu et la foudre : trois sons au moins pour l'impact et la foudre, une queue qui résonne.
	for nom: String in ["boule_de_feu", "boule_de_feu_vol", "boule_de_feu_impact", "foudre", "foudre_effet", "foudre_echo"]:
		var fiche: Dictionary = provisoires.get(nom, {})
		_verifier(fiche.get("remplace", false) and nom in communs, "%s remplace l'ancien son" % nom)
		if nom in ["boule_de_feu_impact", "foudre", "foudre_effet", "foudre_echo"]:
			_verifier(fiche.get("fichiers", []).size() >= 3, "%s : trois variantes %s" % [nom, fiche.get("fichiers", [])])
	_verifier(provisoires.get("foudre_echo", {}).get("delai", 0.0) == table["evenements"]["foudre_echo"].get("delai"),
		"l'écho de la foudre garde son délai")
	for nom: String in provisoires:
		var fiche: Dictionary = provisoires[nom]
		_verifier(fiche.get("provisoire") == true, "%s porte la marque « provisoire »" % nom)
		for chemin: String in fiche.get("fichiers", []):
			_verifier(ResourceLoader.exists(chemin), "%s existe" % chemin)

	_verifier_les_emplacements(table)

	var ancien := {"fichiers": ["res://assets/sons/os/os_0.ogg"]}
	table["evenements"] = {"connu": {"fichiers": []}, "ancien": ancien}
	table["provisoires"] = {"connu": {"fichiers": [], "provisoire": true},
		"neuf": {"fichiers": ["res://assets/sons/os/os_0.ogg"], "provisoire": true},
		"ancien": {"fichiers": ["res://assets/sons/os/os_0.ogg"], "provisoire": true, "remplace": true}}
	var lignes := []
	root.get_node("Debug").ligne_notee.connect(func(l: String) -> void: lignes.append(l))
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
	_verifier(sons.evenements["ancien"].get("remplace", false), "sauf s'il est marqué « remplace »")
	_verifier(lignes.any(func(l: String) -> bool: return l.begins_with("[sons] sons provisoires posés : 3 évènements, dont 1 à la place des anciens (ancien)")),
		"le journal dit lesquels sont remplacés %s" % [lignes])
	_verifier(sons.jouer("neuf") != null, "il se joue")
	_verifier(lignes.any(func(l: String) -> bool: return l.begins_with("[sons] son provisoire : neuf")), "et le journal le dit %s" % [lignes])
	var Commandes := preload("res://scripts/commandes_terminal.gd")
	_verifier(Commandes.existe("son") and "provisoire" in sons._commande_son(PackedStringArray(["neuf"])),
		"/son neuf le fait entendre (bouton « À tester »)")
	sons.regler_boucle("neuf", 1.0)
	await process_frame
	_verifier(sons.lecteur_boucle("neuf") != null, "un son provisoire peut tourner en boucle (la pluie)")
	Catalogue.choisir_reglages("")
	await process_frame
	await process_frame
	_verifier(sons.evenements.keys() == ["connu", "ancien"] and is_same(sons.evenements["ancien"], ancien),
		"retirés en quittant la carte, l'ancien son revient %s" % [sons.evenements.keys()])
	_verifier(sons.lecteur_boucle("neuf") == null, "sa boucle s'en va avec lui")
	_verifier(not Commandes.existe("son"), "et /son avec eux")
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


# Chaque nom demandé par le siège et la cloche existe ; le Soldat et le Tisseombre sont comptés.
func _verifier_les_emplacements(table: Dictionary) -> void:
	var connus: Array = table["evenements"].keys() + table["provisoires"].keys()
	# Un son provisoire pas encore fait est permis s'il est prévu (outils/sons/choix.json) :
	# l'appel regarde s'il existe, et ne joue rien d'ici là.
	var prevus: Array = _lire("res://outils/sons/choix.json").keys()
	var siege: Dictionary = _lire("res://scripts/bdd/data/mondes/grand_siege/nuit.json")["sons"]
	var faits := 0
	for cle: String in siege:
		if siege[cle] != "":
			_verifier(siege[cle] in connus or siege[cle] in prevus, "le siège, « %s » : %s existe ou est prévu" % [cle, siege[cle]])
			faits += 1 if siege[cle] in connus else 0
	print("grand siège : %d sons faits sur %d" % [faits, siege.size()])
	# Les cris des chefs (cris_du_chef.gd) : chaque dit a sa voix, sur le bus des voix, qui vient de
	# lui, et son sous-titre.
	var dits := 0
	for pnj: Dictionary in JSON.parse_string(FileAccess.get_file_as_string("res://scripts/bdd/data/pnjs.json")):
		for moment: Dictionary in pnj.get("cris", {}).values():
			for dit: Dictionary in moment["dits"]:
				var voix: Dictionary = table["provisoires"].get(dit["son"], table.get("evenements", {}).get(dit["son"], {}))
				_verifier(voix.get("bus", "") == "Voix" and voix.has("portee") and not voix.get("fichiers", []).is_empty()
					and str(dit["texte"]) != "", "%s crie « %s » : une voix sur le bus Voix, située" % [pnj["id"], dit["texte"]])
				dits += 1
	_verifier(dits >= 3, "le seigneur draugr a ses cris : %d" % dits)
	var cloche: String = _lire("res://scripts/bdd/data/chateau_cassable.json")["cloche"]["son"]
	_verifier(cloche == "" or cloche in connus, "la cloche : %s existe" % cloche)
	# Sauron crie « DESTRUCTION » à l'implosion : une voix, sur le bus des voix, partout.
	var cri: String = _lire("res://scripts/bdd/data/boss_final/sorcier.json")["sons"].get("cri_implosion", "")
	_verifier(cri in table["provisoires"], "le cri de Sauron : %s existe" % cri)
	if cri in table["provisoires"]:
		_verifier(table["provisoires"][cri].get("bus", "") == "Voix" and not table["provisoires"][cri].has("portee"),
			"le cri de Sauron : sur le bus Voix, entendu partout")
	var demandes: Array = _lire("res://scripts/bdd/data/soldat_du_futur.json")["sons"].keys()
	demandes += ["trait_du_vide", "trait_du_vide_impact", "malediction", "dernier_mot", "forme_du_vide",
		"tisseombre_abandon", "tisseombre_alerte", "tisseombre_coupe", "tisseombre_gagne", "tisseombre_epuise"]
	var remplis := demandes.filter(func(n: String) -> bool: return n in connus).size()
	print("Soldat et Tisseombre : %d emplacements remplis sur %d" % [remplis, demandes.size()])


func _lire(chemin: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(chemin))


func _verifier(ok: bool, texte: String) -> void:
	print("[OK] " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1
