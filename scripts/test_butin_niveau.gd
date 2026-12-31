extends SceneTree
## =============================================================================
## test_butin_niveau.gd — Le niveau des objets trouvés, sur la carte d'essai
## =============================================================================
##   godot --headless --path . -s res://scripts/test_butin_niveau.gd
## Un objet trouvé est au niveau du joueur, et meilleur que ce qu'on a tant que c'est
## possible (le reste : test_niveau_objets.gd) ; autant de chaque arme ;
## les potions rendent une part du maximum et se font attendre ; la carte de jeu
## ne change pas. Affiche aussi les chances réelles de chaque source, sur 10 000 tirages.

const Butin := preload("res://scripts/butin.gd")
const Cartes := preload("res://scripts/cartes.gd")
const Caracteristiques := preload("res://scripts/caracteristiques.gd")
const Joueur := preload("res://scripts/joueur.gd")
const Sauvegarde := preload("res://scripts/sauvegarde.gd")
const TIRAGES := 10000

var _nb := 0
var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, intitule: String) -> void:
	_nb += 1
	if not condition:
		_echecs += 1
	print(("[OK]    " if condition else "[ECHEC] ") + intitule)


# "epee:rare:4:critique" -> "epee:rare:4" : la tendance est tirée au sort.
func _sans_tendance(cle: String) -> String:
	return ":".join(cle.split(":").slice(0, 3))


func _lancer() -> void:
	Catalogue.choisir_reglages("")
	_tester_carte_de_jeu()
	Catalogue.choisir_reglages("essai")
	_verifier(Catalogue.lister_erreurs().is_empty(), "essai : données valides %s" % [Catalogue.lister_erreurs()])
	_tester_formule()
	_tester_toujours_mieux()
	_tester_types_d_armes()
	_tester_armure()
	_tester_sauvegarde()
	_tester_mort()
	_mesurer_les_chances()
	await _tester_en_jeu()
	print("\nBilan : %d / %d tests réussis" % [_nb - _echecs, _nb])
	quit(1 if _echecs > 0 else 0)


func _tester_carte_de_jeu() -> void:
	print("\n-- Carte de jeu : rien ne change --")
	var joueur := Joueur.new()
	joueur.personnage.definir_niveau(20)
	joueur.inventaire.ajouter("epee:epique")
	joueur.equiper("arme", "epee:epique")
	var rng := RandomNumberGenerator.new()
	_verifier(Butin.creer_objet(joueur, "epee", "peu_commun") == "epee:peu_commun"
		and Butin.creer_objet(joueur, "hache") == "hache", "objets sans niveau")
	var laisses := {}
	for i in 2000:
		laisses[Butin.butin_de(Catalogue.obtenir_pnj("squelette_guerrier"), rng)["id"]] = true
	var ids: Array = laisses.keys()
	ids.sort()
	_verifier(ids == ["casque", "cuirasse", "ecu", "epee", "piece", "potion_mana", "potion_vie"],
		"un squelette ne laisse que l'arme qu'il tient %s" % [ids])
	_verifier(float(Catalogue.reglages_butin()["attente_potion_s"]) == 0.0
		and Catalogue.obtenir_objet("potion_vie")["icone"].ends_with("/potion.svg"), "potions : sans attente, même image")
	_verifier(Butin.nom("epee:rare") == "Épée" and Catalogue.obtenir_objet("dague")["degats"] == 6
		and Catalogue.obtenir_objet("bouclier_rond")["armure"] == 4, "noms et forces d'avant")
	joueur.personnage.equipement.equiper_objet("torse", "cuirasse")
	_verifier(is_equal_approx(joueur.personnage.reduction_armure(), 0.16), "8 d'armure : 16 %, quel que soit le niveau")
	_verifier(joueur.personnage.effet_de_potion(Catalogue.obtenir_objet("potion_vie")) == Vector2i(50, 0)
		and joueur.personnage.effet_de_potion(Catalogue.obtenir_objet("potion_mana")) == Vector2i(0, 200),
		"potions : 50 PV, 200 de mana")
	_verifier(Catalogue.reglages_coffres()["armes_legendaires"] == ["epee", "hache", "dague"]
		and Catalogue.reglages_coffres()["contenu"].all(func(c): return c["categorie"] != "equipement"),
		"coffres : mêmes armes légendaires, pas d'autre équipement")
	joueur.free()


func _tester_formule() -> void:
	print("\n-- Niveau d'un objet --")
	var degats := func(cle: String) -> int: return Catalogue.obtenir_objet(cle)["degats"]
	# Pas ceux d'un système éteint ici (les tenues et la dague rouillée des styles).
	var armes := Catalogue.filtrer_objets(func(o): return o["emplacement"] == "arme" and o["type"] != "outil" and Butin._existe({"objet": o["id"]}))
	_verifier(armes.size() >= 6 and armes.all(func(o): return o["degats"] == 10)
		and Catalogue.obtenir_objet("bouclier_rond")["armure"] == Catalogue.obtenir_objet("ecu")["armure"],
		"à rareté et niveau égaux, %d armes et 2 boucliers se valent" % armes.size())
	_verifier(Butin.force("epee:rare") == 16 and Butin.force("epee:commun:11") == 20 and Butin.force("epee:epique:10") == 42,
		"cote : épée rare 16 ; commune niveau 11 : 20 ; épique niveau 10 : 42")
	# Avec les caractéristiques, la qualité donne des points et non plus des dégâts.
	_verifier(degats.call("epee:rare") == 10 and degats.call("epee:commun:11") == 20 and degats.call("epee:epique:10") == 19
		and Catalogue.obtenir_objet("epee:epique:10:force")["caracteristiques"].size() == 3,
		"dégâts écrits : le niveau seul (10, 20, 19), le reste en caractéristiques")
	_verifier(Butin.force("epee:peu_commun:11") == 25
		and Butin.rarete_pour_battre("epee:peu_commun:11", 31) == "rare" and Butin.force("epee:rare:11") == 32,
		"verte de niveau 11 (25) contre 31 : il lui faut être rare (32)")
	_verifier(Butin.prix("epee:rare:40") == Butin.prix("epee:rare"), "le niveau ne change pas le prix")
	_verifier(["epee:rare:1", "epee:rare:03", "epee:rare:x", "epee:rare:-2", "epee:rare:", "epee:rare:4:5", "epee:bidon:4"].all(
		func(cle): return Catalogue.obtenir_objet(cle).is_empty()), "une clé mal écrite est refusée")
	_verifier(Butin.cle("epee", "commun", 1) == "epee" and Butin.cle("epee", "rare", 1) == "epee:rare"
		and Butin.objet_possede("epee:rare:25") == {"id": "epee", "rarete": "rare", "quantite": 1, "niveau": 25},
		"niveau 1 : même clé qu'avant")
	_verifier(Butin.nom("epee:rare:25") == "Épée, niveau 25" and Butin.nom("epee") == "Épée, niveau 1"
		and Butin.nom("potion_vie") == "Potion de vie", "noms : « %s »" % Butin.nom("epee:rare:25"))


# Des objets au hasard, sans jamais les équiper tous : chacun bat les précédents,
# sauf quand seul un légendaire le ferait.
func _tester_toujours_mieux() -> void:
	print("\n-- Toujours mieux --")
	var rng := RandomNumberGenerator.new()
	rng.seed = 12
	var joueur := Joueur.new()
	var equipement := Catalogue.filtrer_objets(func(o): return o["emplacement"] != "" and o["type"] != "outil" and Butin._existe({"objet": o["id"]}))
	var eus := {}  # ce qu'il a déjà, par sorte
	var cote := func(une: String) -> float: return Butin.cote(joueur, une)  # change avec l'arme portée
	var fautes := []
	var trop_haut := []
	var trop_rare := []
	for i in 600:
		joueur.personnage.definir_niveau(1 + i / 6)  # bloqué à 60 ensuite
		var objet: Dictionary = equipement[rng.randi_range(0, equipement.size() - 1)]
		var rarete := Butin.tirer_rarete(rng)
		var cle := Butin.creer_objet(joueur, objet["id"], rarete)
		var ou: String = objet["emplacement"]
		# Deux anneaux se portent : le nouveau doit battre le deuxième.
		var places := Equipement.emplacements_pour(ou).size()
		var forces: Array = eus.get_or_add(ou, []).map(cote)
		forces.sort()
		var a_battre: float = forces[-places] if forces.size() >= places else 0.0
		var niveau: int = joueur.personnage.obtenir_niveau()
		if int(Butin.objet_possede(cle).get("niveau", 1)) != niveau:
			trop_haut.append(cle)
		var recue: String = Butin.objet_possede(cle)["rarete"]
		if cote.call(cle) <= a_battre and (recue != rarete
				or cote.call(Butin.au_niveau(joueur, objet["id"], "epique")) > a_battre):
			fautes.append(cle)
		if recue != rarete and cote.call(Butin.au_niveau(joueur, objet["id"], rarete)) > a_battre:
			trop_rare.append(cle)
		eus[ou].append(cle)
		joueur.inventaire.ajouter(cle)
		if i % 3 == 0:
			joueur.equiper(ou, cle)
	_verifier(fautes.is_empty(), "600 objets d'affilée : chacun bat ce qui est porté et dans le sac, sauf si seul un légendaire le peut %s" % [fautes.slice(0, 5)])
	_verifier(trop_rare.is_empty(), "la rareté ne monte que si elle le doit %s" % [trop_rare.slice(0, 5)])
	_verifier(joueur.personnage.obtenir_niveau() == 60 and trop_haut.is_empty(), "toujours au niveau du joueur, jusqu'à 60 %s" % [trop_haut.slice(0, 5)])
	_verifier(Butin.creer_objet(joueur, "hache_bucheron") == "hache_bucheron" and Butin.creer_objet(joueur, "buche") == "buche"
		and Butin.creer_objet(joueur, "longue_vue") == "longue_vue"
		and Butin.creer_objet(joueur, "potion_vie") == "potion_vie", "outil, bûche et potion : pas de niveau")
	joueur.free()

	joueur = Joueur.new()
	joueur.personnage.definir_niveau(8)
	_verifier(Butin.au_niveau(joueur, "arc", Butin.LEGENDAIRE) == "arc:legendaire:8:agilite", "récompense au choix : l'arc légendaire, au niveau du joueur, pour l'arc")
	_verifier(_sans_tendance(Butin.creer_objet(joueur, "arc", Butin.LEGENDAIRE)) == "arc:legendaire:8", "trouvé : le même, sa tendance tirée au sort")
	joueur.free()


# Les armes que donne une source : les six, et dans les coffres celles à deux mains d'Isaure aussi.
static func _armes_de(source: String) -> Array:
	var armes := ["arbalete", "arc", "baton", "dague", "epee", "hache"]
	if source.to_lower() == "coffres" and Catalogue.systeme_actif("armes_a_deux_mains"):
		armes.append_array(["epee_deux_mains", "lance", "marteau"])
	armes.sort()
	return armes


# Autant de chaque arme, sur chaque sorte de squelette et dans les coffres.
func _tester_types_d_armes() -> void:
	print("\n-- Autant de chaque arme --")
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var sources := {"coffres": func() -> Dictionary: return Butin.butin_de_coffre(rng)}
	for pnj in ["squelette_guerrier", "squelette_hache", "squelette_bretteur", "squelette_hache_bouclier",
			"squelette_arbaletrier", "squelette_mage_feu", "squelette_mage_foudre"]:
		sources[pnj] = func() -> Dictionary: return Butin.butin_de(Catalogue.obtenir_pnj(pnj), rng)
	for source in sources:
		var comptes := {}
		var total := 0
		for i in 30000:
			var id: String = sources[source].call()["id"]
			if Catalogue.obtenir_objet(id).get("emplacement", "") == "arme":
				comptes[id] = int(comptes.get(id, 0)) + 1
				total += 1
		var noms: Array = comptes.keys()
		noms.sort()
		_verifier(noms == _armes_de(source) and comptes.values().all(func(n): return absf(100.0 * n / total - 100.0 / noms.size()) < 2.0),
			"%s : une sur %d pour chacune %s" % [source, noms.size(), comptes])


func _tester_armure() -> void:
	print("\n-- Armure et potions selon le niveau --")
	var joueur := Joueur.new()
	var p: Personnage = joueur.personnage
	var reductions := []
	for niveau in [1, 20, 60]:
		p.definir_niveau(niveau)
		for objet in Catalogue.filtrer_objets(func(o): return o["armure"] > 0):
			p.equipement.equiper_objet(objet["emplacement"], Butin.cle(objet["id"], "rare", niveau))
		reductions.append(p.reduction_armure())
	_verifier(reductions.all(func(r): return absf(r - reductions[0]) < 0.02) and reductions[0] > 0.5,
		"armure rare de son niveau, aux niveaux 1, 20 et 60 : %s" % [reductions])
	joueur.free()
	joueur = Joueur.new()
	p = joueur.personnage
	var vie := Catalogue.obtenir_objet("potion_vie")
	var mana := Catalogue.obtenir_objet("potion_mana")
	_verifier(p.effet_de_potion(vie) == Vector2i(300, 0) and p.effet_de_potion(mana) == Vector2i(0, 300), "potions au niveau 1 : 300 PV, 300 de mana")
	p.gagner_niveaux(10)
	_verifier(p.effet_de_potion(vie) == Vector2i(600, 0) and p.effet_de_potion(mana) == Vector2i(0, 600), "au niveau 11 : 600 et 600")
	joueur.free()


func _tester_sauvegarde() -> void:
	print("\n-- Sauvegarde --")
	var joueur := Joueur.new()
	for cle in ["epee:rare:25:force", "ecu", "hache:peu_commun:1:force", "casque:commun:47"]:
		joueur.inventaire.ajouter(cle)
	joueur.equiper("arme", "epee:rare:25:force")
	joueur.equiper("bouclier", "ecu")
	joueur.poser_dans_barre(0, "casque:commun:47")
	joueur.inventaire.ajouter("dague:epique:9:agilite")
	joueur.marchand.vendre("dague:epique:9:agilite", joueur.inventaire)
	var sauvegarde := Sauvegarde.new()
	sauvegarde.chemin = "user://test_butin_niveau.json"
	sauvegarde.sauvegarder(Vector3.ZERO, joueur)
	var relu := Joueur.new()
	_verifier(sauvegarde.charger(relu)["reussite"] and relu.vers_dictionnaire() == joueur.vers_dictionnaire(),
		"objets avec et sans niveau : sac, équipement, barre et rachat relus à l'identique")
	_verifier(Catalogue.obtenir_objet(relu.personnage.equipement.obtenir("bouclier"))["armure"] == 38
		and relu.meilleure_force("casque") == Butin.force("casque:commun:47"), "un objet d'avant vaut un niveau 1")
	for fichier in [sauvegarde.chemin, sauvegarde.chemin + ".precedent"]:
		DirAccess.remove_absolute(fichier)
	sauvegarde.free()
	joueur.free()
	relu.free()


func _tester_mort() -> void:
	print("\n-- Mort --")
	var joueur := Joueur.new()
	for cle in ["epee:rare:60", "potion_vie", "hache:epique:40"]:
		joueur.inventaire.ajouter(cle)
		joueur.marchand.vendre(cle, joueur.inventaire)
	joueur.inventaire.ajouter("casque:rare:60")
	joueur.perdre_l_equipement()
	_verifier(joueur.marchand.rachats.map(func(v): return v["cle"]) == ["potion_vie"], "rachat : l'équipement est parti, la potion reste")
	_verifier(joueur.meilleure_force("casque") == 0 and Butin.creer_objet(joueur, "epee") == "epee", "les trouvailles repartent du niveau 1")
	joueur.free()


# --- Chances réelles ---------------------------------------------------------

func _mesurer_les_chances() -> void:
	print("\n-- Chances mesurées sur %d tirages --" % TIRAGES)
	# Les armes du Néant existent dès que le combat final est allumé, mais seul son coffre les donne.
	Catalogue.forcer_systeme("boss_final", true)
	var donnees := Catalogue.lister_equipements().map(func(o: Dictionary) -> String: return o["id"])
	_verifier(not Catalogue.obtenir_objet("epee_neant").is_empty() and "epee" in donnees
		and not donnees.any(func(id: String) -> bool: return id.ends_with("_neant")), "%d équipements à trouver, aucune arme du Néant" % donnees.size())
	var rng := RandomNumberGenerator.new()
	rng.seed = 2026
	var postes: Array = JSON.parse_string(FileAccess.get_file_as_string("res://scripts/bdd/data/postes_ennemis.json"))
	var cethiel: Dictionary = Catalogue.obtenir_pnj("dragon_boss")["boss"]["butin"]
	var dragon: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://scripts/bdd/data/dragon_combat.json"))["butin"]
	var gardiens: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://scripts/bdd/data/gardiens_iles.json"))["butin"]
	var sources := {
		"Squelettes": func() -> Dictionary:
			return Butin.butin_de(Catalogue.obtenir_pnj(postes[rng.randi_range(0, postes.size() - 1)]["pnj"]), rng),
		"Coffres": func() -> Dictionary: return Butin.butin_de_coffre(rng),
		"Cethiel": func() -> Dictionary: return Butin.tirer(cethiel["objets"], rng, cethiel["raretes"].duplicate()),
		"Dragon vert": func() -> Dictionary: return Butin.tirer(dragon["objets"], rng, dragon["raretes"].duplicate()),
		"Gardiens des îles": func() -> Dictionary: return Butin.tirer(gardiens["objets"], rng, gardiens["raretes"].duplicate()),
	}
	print("| Source | Arme | Protection | Potion | À lancer | Pièces, lingot | Commun | Peu commun | Rare | Épique | Légendaire |")
	print("|---|---|---|---|---|---|---|---|---|---|---|")
	var mesures := {}
	var armes := {}
	for source in sources:
		var comptes := {}
		for i in TIRAGES:
			var trouve: Dictionary = sources[source].call()
			var objet := Catalogue.obtenir_objet(trouve["id"])
			var sorte := "Pièces" if trouve["id"] in [Butin.MONNAIE, Butin.LINGOT] else "Potion"
			if not objet.get("lancer", {}).is_empty():
				sorte = "À lancer"
			if str(objet.get("emplacement", "")) != "":
				sorte = "Arme" if objet["emplacement"] == "arme" else "Protection"
				comptes[trouve["rarete"]] = int(comptes.get(trouve["rarete"], 0)) + 1
				if sorte == "Arme":
					var par_arme: Dictionary = armes.get_or_add(source, {})
					par_arme[trouve["id"]] = int(par_arme.get(trouve["id"], 0)) + 1
			comptes[sorte] = int(comptes.get(sorte, 0)) + 1
		mesures[source] = comptes
		print("| %s | %s |" % [source, " | ".join(["Arme", "Protection", "Potion", "À lancer", "Pièces", "commun", "peu_commun",
			"rare", "epique", "legendaire"].map(func(c): return "%.1f %%" % (100.0 * comptes.get(c, 0) / TIRAGES)))])
	for cas in armes:
		var total: int = armes[cas].values().reduce(func(a, b): return a + b, 0)
		var noms: Array = armes[cas].keys()
		noms.sort()
		print("armes, %s : %s" % [cas, ", ".join(noms.map(func(id): return "%s %.0f %%" % [id, 100.0 * armes[cas][id] / total]))])
		_verifier(noms == _armes_de(cas) and noms.all(func(id): return absf(float(armes[cas][id]) / total - 1.0 / noms.size()) < 0.025),
			"%s : les %d armes, autant de chaque" % [cas, noms.size()])
	var proche := func(source: String, sorte: String, voulu: float) -> bool:
		return absf(100.0 * mesures[source].get(sorte, 0) / TIRAGES - voulu) < 1.5
	var voulu := _coffres_voulus()
	_verifier(voulu.keys().all(func(sorte): return proche.call("Coffres", sorte, voulu[sorte])),
		"coffres, comme dans leurs réglages : %s" % ", ".join(voulu.keys().map(
			func(sorte): return "%s %.1f %%" % [sorte, voulu[sorte]])))
	_verifier(int(mesures["Squelettes"].get("legendaire", 0)) == 0 and proche.call("Squelettes", "Potion", 25.0),
		"squelettes : jamais de légendaire, une potion sur quatre")
	_verifier(proche.call("Squelettes", "À lancer", 20.0) and proche.call("Coffres", "À lancer", 10.0),
		"un objet à lancer sur cinq trouvailles des squelettes, sur dix des coffres")
	_verifier(["Cethiel", "Dragon vert"].all(func(s): return proche.call(s, "rare", 75.0) and proche.call(s, "epique", 25.0)),
		"Cethiel et dragon vert : rare ou épique, à chaque fois")


# Ce que les réglages des coffres doivent donner, en pour cent des tirages.
func _coffres_voulus() -> Dictionary:
	var reglages := Catalogue.reglages_coffres()
	var poids := {}
	var total := 0.0
	for ligne in reglages["contenu"]:
		poids[ligne["categorie"]] = float(ligne["poids"])
		total += ligne["poids"]
	var legendaire: float = 100.0 * poids.get("legendaire", 0.0) / total
	var equipement: float = 100.0 * poids.get("equipement", 0.0) / total
	var liste := str(reglages["liste_legendaire"])
	var armes := legendaire * (1.0 if liste == "" else _part_d_armes(Butin.lignes(liste))) \
		+ equipement * _part_d_armes(reglages["equipements"])
	return {"legendaire": legendaire, "Arme": armes, "Protection": legendaire + equipement - armes}


# La part des armes dans une table de butin, de 0 à 1, listes comprises.
func _part_d_armes(table: Array) -> float:
	var armes := 0.0
	var total := 0.0
	for ligne in table:
		total += ligne["poids"]
		if ligne.has("liste"):
			armes += ligne["poids"] * _part_d_armes(Butin.lignes(ligne["liste"]))
		elif Catalogue.obtenir_objet(ligne["objet"])["emplacement"] == "arme":
			armes += ligne["poids"]
	return armes / total


# --- En jeu ------------------------------------------------------------------

func _images(n: int) -> void:
	for i in n:
		await physics_frame
	await process_frame


func _tester_en_jeu() -> void:
	print("\n-- En jeu, carte d'essai --")
	root.size = Vector2i(1280, 720)
	Catalogue.choisir_reglages("")  # comme l'accueil : la carte refait un joueur neuf
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == Cartes.CARTES["essai"]["scene"] and i > 10:
			break
	await _images(5)
	var joueur: Node = root.get_node("Joueur")
	var p: Personnage = joueur.personnage
	var moi: Node3D = current_scene.get_node("Player")
	var fouille: Node = current_scene.get_node("ButinJoueur")
	var hud: CanvasLayer = current_scene.get_node("Hud")
	var corps: Array = get_nodes_in_group("ennemis").filter(func(e): return e.donnees["famille"] == "squelette").slice(0, 3)
	for ennemi in corps:
		ennemi.process_mode = Node.PROCESS_MODE_DISABLED
		ennemi.subir_degats(100000)
		ennemi.global_position = moi.global_position + Vector3(1.5, 0, 0)
	for ennemi in get_nodes_in_group("ennemis"):
		ennemi.process_mode = Node.PROCESS_MODE_DISABLED
	await _images(2)
	var niveau := p.obtenir_niveau()
	# Un niveau par squelette, multiplié par « niveaux_par_ennemi » : 0 sur la carte d'essai.
	var attendu := 1 + roundi(3 * Catalogue.reglage("niveaux_par_ennemi"))
	_verifier(corps.size() == 3 and niveau == attendu, "trois squelettes battus : niveau %d (attendu %d)" % [niveau, attendu])
	if niveau < 4:
		p.gagner_niveaux(4 - niveau)  # la suite se lit au niveau 4

	# Deux corps vidés par le même F, puis un troisième : jamais deux fois pareil.
	# Toutes de la tendance de l'épée : tirée au hasard, une peu commune d'une autre tendance
	# serait battue par une peu commune de la bonne, sans changer de rareté.
	var au_hasard: float = Caracteristiques.reglage("tendance_selon_l_arme")
	Catalogue.reglages_caracteristiques()["tendance_selon_l_arme"] = 1.0
	joueur.inventaire.vider()
	for ennemi in corps:
		ennemi.butin = {"id": "epee", "rarete": "commun", "quantite": 1}
	fouille.fouiller_autour()
	Catalogue.reglages_caracteristiques()["tendance_selon_l_arme"] = au_hasard
	var sac: Array = joueur.inventaire.vers_dictionnaire().keys()
	_verifier(sac.map(_sans_tendance) == ["epee:commun:4", "epee:peu_commun:4", "epee:rare:4"], "trois épées d'un seul F, de mieux en mieux : %s" % [sac])
	var textes: Array = fouille._messages.get_children().map(func(l): return l.text)
	_verifier("Trouvé : Épée, niveau 4 (peu commun)" in textes, "message : %s" % [textes.slice(-1)])

	# L'arc porté ne change pas ce qu'on trouve ; un sac plein ne perd rien.
	joueur.inventaire.vider()
	joueur.inventaire.ajouter("arc")
	joueur.equiper("arme", "arc")
	joueur.inventaire.ajouter("potion_vie", joueur.inventaire.nombre_de_cases() * 20)
	corps[0].butin = {"id": "epee", "rarete": "rare", "quantite": 1}
	_verifier(not fouille.fouiller(corps[0]) and corps[0].butin["id"] == "epee", "sac plein : l'épée attend sur le corps")
	joueur.inventaire.retirer("potion_vie", joueur.inventaire.compter("potion_vie") - 1)
	var fouille_faite: bool = fouille.fouiller(corps[0])
	var trouvees: Array = joueur.inventaire.vers_dictionnaire().keys().filter(
		func(cle: String) -> bool: return _sans_tendance(cle) == "epee:rare:4")
	_verifier(fouille_faite and trouvees.size() == 1, "place faite : épée, rare, niveau 4 %s" % [trouvees])
	var epee: String = trouvees[0] if trouvees.size() == 1 else ""

	# Info-bulles : niveau, dégâts, et ce que rend une potion au niveau du moment.
	hud._ouvrir_panneau(hud.panneau_sac)
	await _images(2)
	var siennes: Dictionary = Catalogue.obtenir_objet(epee).get("caracteristiques", {})
	_verifier(_bulle(hud, epee).contains(", niveau 4") and _bulle(hud, epee).contains("Dégâts +13") and siennes.size() == 2
		and Caracteristiques.reglage("liste").all(func(fiche: Dictionary) -> bool:
			return _bulle(hud, epee).contains("\n%s +" % fiche["nom"]) == siennes.has(fiche["id"])),
		"sac : « %s »" % _bulle(hud, epee).replace("\n", " / "))
	_verifier(_bulle(hud, "potion_vie").contains("Rend 390 PV (30 % du maximum)"), "sac : « %s »" % _bulle(hud, "potion_vie").replace("\n", " / "))
	joueur.poser_dans_barre(0, "potion_vie")
	p.gagner_niveaux(1)
	await _images(2)
	_verifier(_bulle(hud, "potion_vie").contains("Rend 420 PV")
		and hud._barre_objets.get_child(0).tooltip_text.contains("Rend 420 PV"), "un niveau de plus, sac ouvert : 420 PV, dans la barre d'objets aussi")
	p.definir_pv(100)
	fouille.utiliser("potion_vie")
	_verifier(p.obtenir_pv() == 520 and joueur.inventaire.compter("potion_vie") == 0, "bue : +420 PV, comme annoncé")
	await _tester_attente(joueur, fouille, hud, epee)

	# Le plus long à écrire tient dans le profil et chez le marchand.
	for objet in [["arme", "arbalete:legendaire:60:agilite"], ["bouclier", "bouclier_rond:legendaire:60:agilite"],
			["casque", "casque:peu_commun:60:agilite"], ["torse", "cuirasse:peu_commun:60:agilite"]]:
		p.equipement.equiper_objet(objet[0], objet[1])
	hud._ouvrir_panneau(hud.panneau_profil)
	await _images(3)
	var ligne: Node = hud.panneau_equipement.find_child("arme", true, false)
	_verifier(ligne.get_child(1).text == "Arbalète, niveau 60"
		and ligne.get_child(0).tooltip_text.begins_with("Arme : Arbalète, niveau 60\nLégendaire\nDégâts +69\nAgilité +828"),
		"profil : « %s »" % ligne.get_child(0).tooltip_text.replace("\n", " / "))
	var cadre: Rect2 = hud.panneau_profil.get_global_rect()
	_verifier(hud.panneau_equipement.find_children("*", "Label", true, false).all(func(l): return cadre.encloses(l.get_global_rect())),
		"profil : tout tient dans le cadre")
	var boutique: CanvasLayer = current_scene.get_node("Boutique")
	var gaspard: Node3D = current_scene.get_node("Pnjs/Gaspard")
	moi.global_position = gaspard.global_position + Vector3(-2.5, 0.5, 0.0)
	joueur.inventaire.ajouter("bouclier_rond:legendaire:60:agilite")
	joueur.marchand.vendre("bouclier_rond:legendaire:60:agilite", joueur.inventaire)
	boutique.ouvrir(gaspard)
	joueur.marchand.stock = {"bouclier_rond:peu_commun": 1, "arbalete:peu_commun": 1, "potion_mana": 5}
	joueur.inventaire.change.emit()
	await _images(5)
	_verifier(boutique.liste_rachat.get_child(0).text.begins_with("Bouclier rond, niveau 60 (Légendaire)")
		and root.get_visible_rect().encloses(boutique.panneau.get_global_rect()),
		"marchand : « %s », la fenêtre tient dans l'écran" % boutique.liste_rachat.get_child(0).text.replace("\n", " / "))
	_verifier(boutique.rayon.boutons.any(func(l): return l.icon.resource_path.get_file().get_basename() == "potion_mana"),
		"marchand : la même potion bleue")
	boutique.fermer()

	# Une vraie mort qui ne coûte que cela : la liste de rachat perd l'équipement.
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	Catalogue.forcer_systeme("niveaux_perdus_a_la_mort", true)
	Catalogue.forcer_systeme("equipement_perdu_a_la_mort", true)
	p.definir_pv(0)
	var retour: Node = get_first_node_in_group("retour_au_spawn")
	await _images(5)
	for i in 1200:
		if not retour.en_cours():
			break
		await physics_frame
	await _images(3)
	_verifier(p.obtenir_niveau() == 1 and p.equipement.vers_dictionnaire().is_empty() and joueur.marchand.rachats.is_empty(),
		"mort : niveau 1, plus d'équipement, ni porté ni à racheter")


# Dix secondes entre deux potions, de vie ou de mana, montrées par le voile.
func _tester_attente(joueur: Node, fouille: Node, hud: CanvasLayer, epee: String) -> void:
	var p: Personnage = joueur.personnage
	joueur.inventaire.ajouter("potion_mana", 2)
	joueur.inventaire.ajouter("potion_vie", 2)
	joueur.poser_dans_barre(1, "potion_mana")
	p.definir_mana(0)
	fouille.utiliser("potion_mana")
	_verifier(p.obtenir_mana() < 420 and joueur.inventaire.compter("potion_mana") == 2, "la mana juste après la vie : refusée, rien de perdu")
	_verifier(fouille._messages.get_children()[-1].text == "Prochaine potion dans 10 s", "message : « %s »" % fouille._messages.get_children()[-1].text)
	await _images(2)
	for ou in [["sac", _case(hud, "potion_vie")], ["sac", _case(hud, "potion_mana")],
			["barre", hud._barre_objets.get_child(0)._image], ["barre", hud._barre_objets.get_child(1)._image]]:
		var voile: Control = ou[1].get_node_or_null("Voile")
		_verifier(voile != null and voile.visible and voile.etiquette.text == "10s" and voile.ratio > 0.98
			and voile.size == ou[1].size and voile.etiquette.get_minimum_size().x <= ou[1].size.x,
			"%s : voile et « 10s » sur la case de %d px" % [ou[0], ou[1].size.x])
	_verifier(_case(hud, epee) != null and _case(hud, epee).get_node_or_null("Voile") == null, "une arme n'attend pas")
	joueur.attente_potion = 3.5
	p.gagner_niveaux(1)  # les cases sont refaites : le voile continue
	await _images(2)
	_verifier(_case(hud, "potion_vie").get_node("Voile").etiquette.text == "4s"
		and is_equal_approx(snappedf(_case(hud, "potion_vie").get_node("Voile").ratio, 0.05), 0.35), "à 3,5 s : « 4s », un tiers du voile")
	paused = true
	var avant: float = joueur.attente_potion
	for i in 5:
		await process_frame
	_verifier(joueur.attente_potion == avant, "jeu en pause : l'attente aussi")
	paused = false
	joueur.attente_potion = 0.01
	await _images(3)
	_verifier(not _case(hud, "potion_vie").has_node("Voile") or not _case(hud, "potion_vie").get_node("Voile").visible, "prête : plus de voile")
	p.definir_mana(0)
	fouille.utiliser("potion_mana")
	_verifier(p.obtenir_mana() == 450 and joueur.attente_potion > 9.9, "bue : +450 de mana (niveau 6), dix secondes repartent")
	joueur.attente_potion = 0.0
	p.definir_mana(p.obtenir_mana_max())
	fouille.utiliser("potion_mana")
	_verifier(joueur.attente_potion == 0.0 and joueur.inventaire.compter("potion_mana") == 1, "déjà au maximum : ni bue, ni attente")

	# Rouge et bleu, cadre à la couleur de la rareté (blanc : commun).
	for potion in [["potion_vie", "rouge"], ["potion_mana", "bleu"]]:
		var case := _case(hud, potion[0])
		var teinte := _teinte(case.texture)
		_verifier((teinte.r > 1.4 * teinte.b) if potion[1] == "rouge" else (teinte.b > 1.15 * teinte.r),
			"%s : image en %s (%s)" % [potion[0], potion[1], teinte.to_html(false)])
		_verifier(case.self_modulate == Color.WHITE, "cadre à la couleur de la rareté")


# Couleur moyenne des points pleins de l'image.
func _teinte(texture: Texture2D) -> Color:
	var image := texture.get_image()
	var somme := Vector3.ZERO
	var n := 0
	for x in range(0, image.get_width(), 4):
		for y in range(0, image.get_height(), 4):
			var point := image.get_pixel(x, y)
			if point.a > 0.9:
				somme += Vector3(point.r, point.g, point.b)
				n += 1
	somme /= maxi(n, 1)
	return Color(somme.x, somme.y, somme.z)


func _case(hud: CanvasLayer, cle: String) -> Control:
	for case in hud.grille_objets.get_children():
		if case.get("cle") == cle:
			return case
	return null


func _bulle(hud: CanvasLayer, cle: String) -> String:
	var case := _case(hud, cle)
	return case.tooltip_text if case != null else "(absent)"
