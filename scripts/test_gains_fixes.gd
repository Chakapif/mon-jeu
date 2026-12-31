extends SceneTree
## =============================================================================
## test_gains_fixes.gd — Le butin sans hasard : chaque source, une fois par héros
## =============================================================================
##   godot --headless --path . -s res://scripts/test_gains_fixes.gd
## Sans scène : les réglages de la carte d'essai, l'autoload Joueur, gains_fixes.gd.
## - éteint sur la carte de jeu et sur Jeanzantest, allumé sur la carte d'essai et au siège ;
## - une source donne sa pièce une fois à ce héros, jamais deux, et de nouveau à un
##   nouveau héros ;
## - un ennemi ordinaire : toujours autant, une potion toutes les N victoires, son arme
##   blanche tant que le héros n'en a pas ;
## - rien n'est tiré au sort : le hasard de Godot n'avance pas, et deux héros pareils
##   reçoivent exactement la même chose ;
## - une partie d'avant (sans « gains_fixes »), avec ses légendaires et son niveau, les garde.
## Code de sortie 1 si un test échoue.

const GainsFixes := preload("res://scripts/gains_fixes.gd")
const GardiensRealistes := preload("res://scripts/gardiens_realistes.gd")
const CHEMIN := "user://test_gains_fixes.json"
const Butin := preload("res://scripts/butin.gd")
const PARTIE_D_AVANT := {
	"personnage": {"nom": "Héros", "classe": "mj", "niveau": 42,
		"equipement": {"arme": "epee:legendaire:40", "casque": "casque:legendaire:38"}},
	"inventaire": {"hache:legendaire:30": 1, "arc:epique:41": 1}, "pieces": 1234,
}

var _echecs := 0
var _joueur: Node
var _journal: PackedStringArray = []


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _lancer() -> void:
	_joueur = root.get_node("Joueur")
	root.get_node("Debug").ligne_notee.connect(func(ligne: String) -> void: _journal.append(ligne))
	_tester_les_cartes()
	Catalogue.choisir_reglages("essai")
	_joueur.reinitialiser()
	_tester_une_fois_par_heros()
	_tester_l_ennemi_ordinaire()
	_tester_sans_hasard()
	_tester_la_sauvegarde()
	_tester_l_experience()
	print("\n%s" % ("TOUT EST OK" if _echecs == 0 else "%d ECHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _tester_les_cartes() -> void:
	print("\n-- Où c'est allumé")
	Catalogue.choisir_reglages("")
	_verifier(not GainsFixes.actif(), "carte de jeu : le butin d'avant")
	Catalogue.choisir_reglages("essai+jeanzantest")
	_verifier(not GainsFixes.actif(), "Jeanzantest : le butin d'avant")
	Catalogue.choisir_reglages("essai")
	_verifier(GainsFixes.actif(), "carte d'essai : sans hasard")
	var sources: Dictionary = GainsFixes.reglages()["sources"]
	var violets := sources.values().filter(func(ligne: Dictionary) -> bool:
		return ligne["objets"].any(func(o: Dictionary) -> bool: return o.get("rarete", Butin.RARETE_COMMUNE) == "epique"))
	var emplacements := {}
	for ligne: Dictionary in violets:
		for o: Dictionary in ligne["objets"]:
			if o.get("rarete", Butin.RARETE_COMMUNE) != "epique":
				continue  # sa pierre d'expérience
			var id: String = o["objet"]
			emplacements[GainsFixes.ARME if id == GainsFixes.ARME else Catalogue.obtenir_objet(id)["emplacement"]] = true
	_verifier(emplacements.size() == violets.size(), "chaque violet a son emplacement : %d violets, %d emplacements" % [violets.size(), emplacements.size()])
	_verifier(sources.values().all(func(ligne: Dictionary) -> bool:
		return ligne["objets"].all(func(o: Dictionary) -> bool: return o.get("rarete", Butin.RARETE_COMMUNE) != Butin.LEGENDAIRE)),
		"aucune source ne donne de légendaire")
	_verifier(sources.keys().all(func(source: String) -> bool:
		return (not source.begins_with("ennemi:") or source == "ennemi:vorndrak"
			or not GardiensRealistes.fiche(source.trim_prefix("ennemi:")).is_empty())),
		"chaque ennemi source existe")
	# Chaque gardien que les îles peuvent faire venir sur cette carte a sa ligne.
	var iles: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://scripts/bdd/data/gardiens_iles.json"))
	var gardiens: Array = GardiensRealistes.monstres(iles["monstres"]).keys()
	var sans_ligne := gardiens.filter(func(id: String) -> bool: return not GainsFixes.connue("ennemi:" + id))
	_verifier(not gardiens.is_empty() and sans_ligne.is_empty(), "les %d gardiens des îles ont leur pièce : %s, sans : %s" % [gardiens.size(), gardiens, sans_ligne])
	_verifier(sources.values().all(func(ligne: Dictionary) -> bool:
		return ligne.get("objets", []).all(func(o: Dictionary) -> bool:
			return o["objet"] == GainsFixes.ARME or not Catalogue.obtenir_objet(o["objet"]).is_empty())),
		"chaque objet donné existe")
	for nom: String in ["coffre:CoffreDepart", "coffre:CoffrePlaine", "coffre:CoffreChateau", "coffre:tour"]:
		_verifier(GainsFixes.connue(nom), "%s a son contenu fixe" % nom)


func _tester_une_fois_par_heros() -> void:
	print("\n-- Une fois par héros")
	var premiere := GainsFixes.gagner(_joueur, "ennemi:garm")
	_verifier(premiere.size() >= 2 and premiere[0]["cle"].begins_with("ecu:rare"),
		"Garm donne son écu bleu et ses pièces : %s" % [premiere])
	_verifier(Array(_journal).any(func(l: String) -> bool: return "laissé pour ce héros : ennemi:garm" in l and "ecu:rare" in l),
		"le journal le dit, avec la pièce : %s" % [_journal[-1] if not _journal.is_empty() else "rien"])
	_verifier(not GainsFixes.deja(_joueur, "ennemi:garm") and GainsFixes.gagner(_joueur, "ennemi:garm").size() == premiere.size(),
		"rien de ramassé : il n'est pas gagné, son corps suivant porte encore tout")
	GainsFixes.pris(_joueur, premiere[0])
	_verifier(Array(_journal).any(func(l: String) -> bool: return "gagné une fois par ce héros, ramassé : ennemi:garm#0" in l),
		"l'écu ramassé : gagné, au journal")
	var reste := GainsFixes.gagner(_joueur, "ennemi:garm")
	_verifier(reste.size() == premiere.size() - 1 and not reste.any(func(b: Dictionary) -> bool: return b["id"] == "ecu")
		and not GainsFixes.deja(_joueur, "ennemi:garm"), "l'écu ne revient plus ; le reste, pas ramassé, si : %s" % [reste])
	for butin: Dictionary in reste:
		GainsFixes.pris(_joueur, butin)
	_verifier(GainsFixes.deja(_joueur, "ennemi:garm"), "tout ramassé : gagné")
	_verifier(GainsFixes.gagner(_joueur, "ennemi:garm").is_empty(), "le même héros ne le regagne pas")
	_verifier(Array(_journal).any(func(l: String) -> bool: return "déjà gagné par ce héros : ennemi:garm" in l), "le journal dit aussi le refus")
	var corps := {"id": "garm", "famille": "gardien"}
	_verifier(GainsFixes.d_un_ennemi(_joueur, corps).is_empty(), "son corps, la deuxième fois, ne porte rien")
	_joueur.reinitialiser()  # la mort : un nouveau héros
	var encore := GainsFixes.gagner(_joueur, "ennemi:garm")
	_verifier(encore.size() == premiere.size() and encore[0]["id"] == "ecu", "un nouveau héros le regagne")
	_verifier(GainsFixes.gagner(_joueur, "lieu:inconnu").is_empty(), "une source inconnue ne donne rien")
	print("\n-- Un coffre de tour, une ligne pour quatre")
	var nord := GainsFixes.contenu(_joueur, "coffre:tour:Nord", "coffre:tour")
	_verifier(not nord.is_empty() and not GainsFixes.deja(_joueur, "coffre:tour:Nord", "coffre:tour"), "fermé, il montre son contenu sans être noté")
	GainsFixes.pris(_joueur, nord[0])
	var dedans := GainsFixes.contenu(_joueur, "coffre:tour:Nord", "coffre:tour")
	_verifier(dedans.size() == nord.size() - 1 and dedans == nord.slice(1), "un objet pris : les autres restent dedans")
	for butin: Dictionary in dedans:
		GainsFixes.pris(_joueur, butin)
	_verifier(GainsFixes.contenu(_joueur, "coffre:tour:Nord", "coffre:tour").is_empty()
		and GainsFixes.deja(_joueur, "coffre:tour:Nord", "coffre:tour"), "vidé, il ne se remplit plus")
	var cles := func(butins: Array) -> Array: return butins.map(func(b: Dictionary) -> String: return str(b.get("cle", b["id"])))
	_verifier(cles.call(GainsFixes.contenu(_joueur, "coffre:tour:Sud", "coffre:tour")) == cles.call(nord), "la tour d'à côté a le même contenu, encore là")


func _tester_l_ennemi_ordinaire() -> void:
	print("\n-- Un ennemi ordinaire")
	_joueur.reinitialiser()
	var squelette := Catalogue.obtenir_pnj("squelette_guerrier")
	var ordinaire: Dictionary = GainsFixes.reglages()["ennemi_ordinaire"]
	var toutes_les := int(ordinaire["potion_toutes_les"])
	var potions := 0
	var armes := 0
	for i in toutes_les * 3:
		var laisse := GainsFixes.d_un_ennemi(_joueur, squelette)
		if i < 2:
			_verifier(laisse.any(func(o: Dictionary) -> bool: return o["id"] == Butin.MONNAIE and o["quantite"] == int(ordinaire["pieces"])),
				"victoire %d : %d pièces" % [i + 1, int(ordinaire["pieces"])])
		potions += laisse.filter(func(o: Dictionary) -> bool: return o["id"] == ordinaire["potion"]).size()
		for o: Dictionary in laisse:
			if str(Catalogue.obtenir_objet(o["id"]).get("emplacement", "")) == "arme":
				armes += 1
				_verifier(o["rarete"] == Butin.RARETE_COMMUNE, "son arme est blanche")
				_joueur.inventaire.ajouter(o["cle"], 1)
	_verifier(potions == 3, "une potion toutes les %d victoires : %d en %d" % [toutes_les, potions, toutes_les * 3])
	_verifier(Array(_journal).any(func(l: String) -> bool: return "ennemi ordinaire squelette_guerrier, victoire %d" % (toutes_les * 3) in l),
		"chaque victoire ordinaire a sa ligne au journal")
	_verifier(armes == 1, "son arme blanche une fois, tant que le héros n'en a pas : %d" % armes)


func _tester_sans_hasard() -> void:
	print("\n-- Aucun tirage")
	var vus: Array = []
	for essai in 2:
		_joueur.reinitialiser()
		# Au niveau maximum : un niveau gagné joue son son, d'une hauteur au hasard ; ce n'est pas du butin.
		_joueur.personnage.gagner_niveaux(Catalogue.niveau_max())
		seed(1234)
		var temoin := randi()
		seed(1234)
		var tout: Array = []
		for pnj: Dictionary in Catalogue.lister_pnjs():
			tout.append(GainsFixes.d_un_ennemi(_joueur, pnj))
		for source: String in GainsFixes.reglages()["sources"]:
			tout.append(GainsFixes.gagner(_joueur, source))
		_verifier(randi() == temoin, "partie %d : le hasard de Godot n'a pas servi" % (essai + 1))
		vus.append(var_to_str(tout))
	_verifier(vus[0] == vus[1], "deux héros pareils reçoivent exactement la même chose")


func _tester_la_sauvegarde() -> void:
	print("\n-- Les parties existantes")
	_joueur.reinitialiser()
	_joueur.charger_dictionnaire(JSON.parse_string(JSON.stringify(PARTIE_D_AVANT)))
	_verifier(_joueur.personnage.obtenir_niveau() == 42, "une partie d'avant garde son niveau")
	_verifier(_joueur.personnage.arme_de_combat() == "epee:legendaire:40", "et son arme légendaire portée")
	_verifier(_joueur.inventaire.vers_dictionnaire().has("hache:legendaire:30"), "et son légendaire du sac")
	_verifier(_joueur.inventaire.pieces == 1234, "et son argent")
	_verifier(_joueur.gains_fixes.is_empty(), "elle n'a encore rien gagné sans hasard : tout reste à gagner")
	GainsFixes.noter(_joueur, "ennemi:roi_du_tumulus")  # sans son expérience : le niveau 42 reste à vérifier
	var relue: Dictionary = _joueur.vers_dictionnaire()
	_joueur.reinitialiser()
	_joueur.charger_dictionnaire(relue)
	_verifier(GainsFixes.deja(_joueur, "ennemi:roi_du_tumulus"), "ce qui est gagné se sauvegarde avec la partie")
	_verifier(_joueur.personnage.arme_de_combat() == "epee:legendaire:40", "le légendaire est toujours là")
	print("\n-- Le vrai fichier de partie")
	var sauvegarde: Node = root.get_node("Sauvegarde")
	var ancien: String = sauvegarde.chemin
	sauvegarde.chemin = CHEMIN
	_joueur.victoires_ordinaires = 7
	_verifier(sauvegarde.sauvegarder(Vector3.ZERO, _joueur), "la partie s'écrit")
	var relu: Node = (_joueur.get_script() as GDScript).new()
	_verifier(sauvegarde.charger(relu)["reussite"], "et se relit")
	_verifier(relu.gains_fixes == ["ennemi:roi_du_tumulus"] and relu.victoires_ordinaires == 7,
		"ce qui est gagné et les victoires reviennent : %s, %d" % [relu.gains_fixes, relu.victoires_ordinaires])
	# Relu d'un fichier, chaque pièce reçoit sa tendance (sauvegarde.gd) : on compare le début de la clé.
	var sac: Array = relu.inventaire.vers_dictionnaire().keys()
	_verifier(relu.personnage.obtenir_niveau() == 42 and relu.personnage.arme_de_combat().begins_with("epee:legendaire:40")
		and sac.any(func(cle: String) -> bool: return cle.begins_with("hache:legendaire:30"))
		and sac.any(func(cle: String) -> bool: return cle.begins_with("arc:epique:41")),
		"le niveau, l'arme et le sac légendaires reviennent du fichier : niveau %d, %s, %s" % [relu.personnage.obtenir_niveau(),
			relu.personnage.arme_de_combat(), sac])
	relu.free()
	# Une partie écrite avant ce système : aucun champ « gains_fixes ».
	var texte := FileAccess.get_file_as_string(CHEMIN)
	var lu: Dictionary = JSON.parse_string(texte)
	_retirer_les_gains(lu)
	var fichier := FileAccess.open(CHEMIN, FileAccess.WRITE)
	fichier.store_string(JSON.stringify(lu))
	fichier.close()
	var ancienne: Node = (_joueur.get_script() as GDScript).new()
	var resultat: Dictionary = sauvegarde.charger(ancienne)
	_verifier(resultat["reussite"] and ancienne.gains_fixes.is_empty() and ancienne.personnage.obtenir_niveau() == 42
		and ancienne.personnage.arme_de_combat().begins_with("epee:legendaire:40"),
		"un fichier d'avant se relit : rien de gagné, niveau et légendaires gardés (%s)" % resultat.get("raison", ""))
	ancienne.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(CHEMIN))
	sauvegarde.chemin = ancien


func _retirer_les_gains(valeur) -> void:
	if valeur is Dictionary:
		valeur.erase("gains_fixes")
		for cle in valeur:
			_retirer_les_gains(valeur[cle])


func _tester_l_experience() -> void:
	print("\n-- L'expérience")
	Catalogue.choisir_reglages("")
	_verifier(Catalogue.reglage("niveaux_par_ennemi") == 1.0, "carte de jeu : un ennemi donne encore ses niveaux")
	Catalogue.choisir_reglages("essai+jeanzantest")
	_verifier(Catalogue.reglage("niveaux_par_ennemi") == 1.0, "Jeanzantest aussi")
	_verifier(int(Catalogue.obtenir_pnj("squelette_golem")["experience_donnee"]) == 0, "et Jeanzantest garde son expérience d'avant")
	Catalogue.choisir_reglages("essai")
	_verifier(Catalogue.reglage("niveaux_par_ennemi") == 0.0, "carte d'essai : plus aucun niveau donné par un ennemi")
	_verifier(int(Catalogue.obtenir_pnj("squelette_guerrier")["experience_donnee"]) > 0, "un squelette rapporte un peu d'expérience")
	_joueur.reinitialiser()
	var avant := _total_d_experience()
	GainsFixes.gagner(_joueur, "ennemi:garm")
	var gagne := _total_d_experience() - avant
	_verifier(gagne == int(GainsFixes.reglages()["sources"]["ennemi:garm"]["experience"]), "la première victoire sur Garm rapporte son expérience : %d" % gagne)
	avant = _total_d_experience()
	GainsFixes.gagner(_joueur, "ennemi:garm")
	_verifier(_total_d_experience() == avant, "la deuxième, rien")


# Toute l'expérience du héros, niveaux compris.
func _total_d_experience() -> int:
	var perso = _joueur.personnage
	var total: int = perso.obtenir_experience()
	for niveau in range(1, perso.obtenir_niveau()):
		total += Catalogue.experience_requise(niveau)
	return total

