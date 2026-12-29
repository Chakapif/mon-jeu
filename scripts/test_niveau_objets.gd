extends SceneTree
## =============================================================================
## test_niveau_objets.gd — Aucun objet au-dessus du niveau du joueur
## =============================================================================
##   godot --headless --path . -s res://scripts/test_niveau_objets.gd
## Un objet trouvé ne dépasse jamais le niveau du joueur : pour être meilleur, il
## gagne en rareté. Une partie qui a déjà des objets trop hauts les retrouve au
## niveau maximum, sans en perdre un. Compte aussi les légendaires reçus.

const Butin := preload("res://scripts/butin.gd")
const Joueur := preload("res://scripts/joueur.gd")
const Sauvegarde := preload("res://scripts/sauvegarde.gd")

const FICHIER := "user://test_niveau_objets.json"
const PARTIES := 60
const ETAPES := [10, 30, 60, 260]  # ennemis battus ; un niveau par ennemi, 60 au plus

var _nb := 0
var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, intitule: String) -> void:
	_nb += 1
	if not condition:
		_echecs += 1
	print(("[OK]    " if condition else "[ECHEC] ") + intitule)


func _lancer() -> void:
	Catalogue.choisir_reglages("essai")
	_verifier(Catalogue.lister_erreurs().is_empty(), "essai : données valides %s" % [Catalogue.lister_erreurs()])
	_tester_la_suite_199()
	_tester_la_rarete()
	_tester_le_frein()
	_tester_les_autres_chemins()
	_tester_une_partie_deja_trop_haute()
	_compter_les_legendaires()
	print("\nBilan : %d / %d tests réussis" % [_nb - _echecs, _nb])
	quit(1 if _echecs > 0 else 0)


func _niveau(cle: String) -> int:
	return int(Butin.objet_possede(cle).get("niveau", 1))


# "hache:rare:10:critique" -> "hache:rare:10" : la tendance se tire au sort.
func _sans_tendance(cle: String) -> String:
	var objet := Butin.objet_possede(cle)
	return Butin.cle(objet["id"], objet["rarete"], objet.get("niveau", 1))


func _joueur(niveau: int, arme := "") -> Node:
	var joueur: Node = Joueur.new()
	joueur.personnage.definir_niveau(niveau)
	if arme != "":
		joueur.inventaire.ajouter(arme)
		joueur.equiper("arme", arme)
	return joueur


# Le défaut vu en jeu : un arc légendaire porté, des haches communes trouvées.
func _tester_la_suite_199() -> void:
	print("\n-- Un arc légendaire de niveau 60, cinq haches trouvées --")
	var joueur := _joueur(60, "arc:legendaire:60:agilite")
	var trouves := []
	for i in 5:
		trouves.append(Butin.creer_objet(joueur, "hache"))
		joueur.inventaire.ajouter(trouves[-1])
	_verifier(trouves.all(func(cle): return _niveau(cle) == 60), "toutes au niveau 60 %s" % [trouves])
	_verifier(trouves.all(func(cle): return Butin.objet_possede(cle)["rarete"] == "commun"),
		"rien ne bat un légendaire à son niveau : la rareté tirée est gardée")
	joueur.free()


func _tester_la_rarete() -> void:
	print("\n-- Meilleur par la rareté --")
	var joueur := _joueur(10, "epee:peu_commun:10:force")
	_verifier(_sans_tendance(Butin.creer_objet(joueur, "hache")) == "hache:rare:10", "verte portée : la commune devient rare, pas plus")
	_verifier(_sans_tendance(Butin.creer_objet(joueur, "hache", "epique")) == "hache:epique:10", "déjà meilleure : rareté gardée")
	_verifier(Butin.creer_objet(joueur, "casque") == "casque:commun:10", "rien sur la tête : rareté gardée")
	joueur.personnage.definir_niveau(30)
	_verifier(Butin.creer_objet(joueur, "hache") == "hache:commun:30", "vingt niveaux de plus suffisent : rareté gardée")
	joueur.free()


func _tester_le_frein() -> void:
	print("\n-- Le frein sur les légendaires --")
	var joueur := _joueur(20, "epee:epique:20:force")
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	var chance := float(Catalogue.reglages_butin().get("chance_de_monter_en_legendaire", -1.0))
	var montes := 0
	for i in 4000:
		var cle := _sans_tendance(Butin.creer_objet(joueur, "hache", "commun", rng))
		if cle == "hache:legendaire:20":
			montes += 1
		elif cle != "hache:commun:20":
			_verifier(false, "ni commune ni légendaire : %s" % cle)
			break
	_verifier(chance > 0.0 and absf(montes / 4000.0 - chance) < 0.02,
		"épique portée : %.1f %% deviennent légendaires, réglage %.0f %%" % [montes / 40.0, chance * 100])
	joueur.free()


func _tester_les_autres_chemins() -> void:
	print("\n-- Aucun chemin au-dessus du maximum --")
	_verifier(Butin.cle("hache", "rare", 203) == "hache:rare:60", "Butin.cle : ramené à 60")
	var joueur := _joueur(60, "arc:legendaire:60:agilite")
	_verifier(Butin.au_niveau(joueur, "hache", "commun") == "hache:commun:60"
		and Butin.au_niveau(joueur, "arc", "legendaire") == "arc:legendaire:60:agilite"
		and Butin.au_niveau(joueur, "potion_vie") == "potion_vie",
		"objet promis (récompense au choix, bouton F1) : niveau du joueur, rareté annoncée")
	joueur.free()


func _tester_une_partie_deja_trop_haute() -> void:
	print("\n-- Une partie qui a déjà des objets trop hauts --")
	var joueur := _joueur(60)
	for cle in ["hache:commun:199", "hache:commun:203", "hache:commun:60", "epee:rare:61", "casque:commun:12", "potion_vie"]:
		joueur.inventaire.charger_dictionnaire(joueur.inventaire.vers_dictionnaire().merged({cle: 1}))
	joueur.personnage.equipement.equiper_objet("arme", "arc:legendaire:113")
	joueur.barre_objets[0] = "hache:commun:203"
	joueur.marchand.rachats = [{"cle": "dague:epique:150", "quantite": 1, "prix": 30}]
	joueur.marchand.stock = {"epee:commun:70": 1, "epee:commun:80": 2}
	var sauvegarde := Sauvegarde.new()
	sauvegarde.chemin = FICHIER
	sauvegarde.coffre.charger_cases([{"cle": "arbalete:rare:201", "quantite": 1}, {}, {"cle": "arbalete:rare:202", "quantite": 1}])
	sauvegarde.sauvegarder(Vector3.ZERO, joueur)
	# Un objet au sol, écrit comme le fait la carte.
	var donnees: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(FICHIER))
	donnees["partie"]["au_sol"] = [{"cle": "baton:rare:90", "quantite": 1, "position": [1.0, 2.0, 3.0]}]
	var fichier := FileAccess.open(FICHIER, FileAccess.WRITE)
	fichier.store_string(JSON.stringify(donnees))
	fichier.close()

	var relu: Node = Joueur.new()
	var autre := Sauvegarde.new()
	autre.chemin = FICHIER
	_verifier(autre.charger(relu)["reussite"], "la partie se charge")
	_verifier(relu.inventaire.vers_dictionnaire() == {"hache:commun:60": 3, "epee:rare:60:force": 1, "casque:commun:12": 1, "potion_vie": 1},
		"sac : trois haches de niveau 60, rien de perdu %s" % [relu.inventaire.vers_dictionnaire()])
	_verifier(relu.inventaire.places_prises() == 6, "sac : six cases, comme avant (%d)" % relu.inventaire.places_prises())
	_verifier(relu.personnage.equipement.obtenir("arme") == "arc:legendaire:60:agilite", "porté : %s" % relu.personnage.equipement.obtenir("arme"))
	_verifier(relu.barre_objets[0] == "hache:commun:60", "barre d'objets : « %s »" % relu.barre_objets[0])
	_verifier(relu.marchand.rachats == [{"cle": "dague:epique:60:agilite", "quantite": 1, "prix": 30}], "à racheter, au même prix : %s" % [relu.marchand.rachats])
	_verifier(relu.marchand.stock == {"epee:commun:60": 3}, "en vente : %s" % relu.marchand.stock)
	_verifier(autre.coffre.vers_dictionnaire() == {"arbalete:rare:60:agilite": 2}, "coffre personnel : %s" % autre.coffre.vers_dictionnaire())
	_verifier(autre.au_sol.map(func(fiche): return fiche["cle"]) == ["baton:rare:60:intelligence"], "jeté au sol : %s" % [autre.au_sol])
	for nom in [FICHIER, FICHIER + ".precedent"]:
		DirAccess.remove_absolute(nom)
	for noeud in [sauvegarde, autre, joueur, relu]:
		noeud.free()


# --- Combien de légendaires ? -------------------------------------------------

# Des squelettes à la suite, un coffre tous les dix. Le meilleur est porté, le
# reste vendu.
func _compter_les_legendaires() -> void:
	print("\n-- Légendaires reçus en moyenne, sur %d parties --" % PARTIES)
	print("| Règle | %s |" % " | ".join(ETAPES.map(func(n): return "%d ennemis" % n)))
	print("|---|%s" % "---|".repeat(ETAPES.size()))
	var reglages := Catalogue.reglages_butin()
	var chance = reglages.get("chance_de_monter_en_legendaire", 0.0)
	var recus := {}
	for cas in [["rareté tirée seulement", -1.0], ["monte, frein du jeu", chance], ["monte, sans frein", 1.0]]:
		recus[cas[0]] = _moyennes(cas[1])
		print("| %s | %s |" % [cas[0], " | ".join(recus[cas[0]].map(func(m): return "%.2f" % m))])
	var sans: Array = recus["rareté tirée seulement"]
	var avec: Array = recus["monte, frein du jeu"]
	_verifier(avec[2] < sans[2] + 1.0, "au niveau 60 : moins d'un légendaire de plus qu'au tirage")
	_verifier(avec[3] < recus["monte, sans frein"][3] / 2.0, "après 200 ennemis de plus : le frein en retire plus de la moitié")


# [param chance] : celle de monter en légendaire ; négative, la rareté ne monte pas.
func _moyennes(chance: float) -> Array:
	var reglages := Catalogue.reglages_butin()
	var du_jeu = reglages.get("chance_de_monter_en_legendaire", 0.0)
	reglages["chance_de_monter_en_legendaire"] = maxf(chance, 0.0)
	var squelettes := Catalogue.filtrer_pnjs(func(p): return p["famille"] == "squelette")
	var totaux := [0, 0, 0, 0]
	for partie in PARTIES:
		var rng := RandomNumberGenerator.new()
		rng.seed = 500 + partie
		var joueur: Node = Joueur.new()
		var legendaires := 0
		for n in range(1, ETAPES[-1] + 1):
			joueur.personnage.gagner_niveaux(1)
			var trouves := [Butin.butin_de(squelettes[rng.randi() % squelettes.size()], rng)]
			if n % 10 == 0:
				trouves.append(Butin.butin_de_coffre(rng))
			for trouve in trouves:
				var sorte := str(Catalogue.obtenir_objet(trouve.get("id", "")).get("emplacement", ""))
				if sorte == "":
					continue
				trouve = Butin.trouvaille(joueur, trouve, rng)
				var id: String = trouve["id"]
				sorte = Catalogue.obtenir_objet(id)["emplacement"]
				if sorte == "":
					continue  # tout est au maximum : de l'or ou une potion
				var cle: String = Butin.au_niveau(joueur, id, trouve["rarete"]) if chance < 0.0 \
					else Butin.creer_objet(joueur, id, trouve["rarete"], rng)
				legendaires += int(Butin.objet_possede(cle)["rarete"] == Butin.LEGENDAIRE)
				var mieux: bool = Butin.cote(joueur, cle) > joueur.meilleure_force(sorte)
				if mieux:
					joueur.inventaire.ajouter(cle)
					joueur.equiper(sorte, cle)
					joueur.inventaire.vider()
			if n in ETAPES:
				totaux[ETAPES.find(n)] += legendaires
		joueur.free()
	reglages["chance_de_monter_en_legendaire"] = du_jeu
	return totaux.map(func(total): return float(total) / PARTIES)
