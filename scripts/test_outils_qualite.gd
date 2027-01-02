extends "res://scripts/test_pioche.gd"
## Les qualités de la pioche et de la hache de bûcheron, avec de vrais clics :
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_outils_qualite.gd

const Outils := preload("res://scripts/outils.gd")
const Butin := preload("res://scripts/butin.gd")
const QUALITES := ["pierre", "cuivre", "fer", "or", "cristal"]
const DIVISEURS := [1.0, 1.25, 1.5, 2.0, 3.0]
const CHEMIN_OUTILS := "user://test_outils_qualite.json"
const FOND_SOMBRE := Color("#1a1a1f")


## À la place du journal de la partie : garde les lignes.
class Journal extends Node:
	var lignes: Array = []

	# Le panneau « À tester » y lit le nom du fichier du journal.
	func chemin_a_cote(debut: String, fin: String) -> String:
		return "user://logs/%sessai%s" % [debut, fin]

	func info(categorie: String, message: String) -> void:
		lignes.append("[%s] %s" % [categorie, message])


var _donnees: Node
var _journal := Journal.new()


func _lancer() -> void:
	await process_frame
	var auto: Node = root.get_node("Sauvegarde")
	for fichier in [CHEMIN_OUTILS, CHEMIN_OUTILS + ".precedent"]:
		if FileAccess.file_exists(fichier):
			DirAccess.remove_absolute(fichier)
	auto.chemin = CHEMIN_OUTILS
	auto.demarrer()
	root.add_child(_journal)
	root.get_node("Debug")._modules["log"] = _journal
	_donnees = root.get_node("Joueur")
	await _ouvrir_scene("res://scenes/essai.tscn")
	_mineur = _scene.get_node("Mineur")
	_tester_les_cles()
	_tester_les_couleurs()
	await _tester_les_durees()
	_tester_gaspard()
	_tester_la_chance()
	await _tester_une_trouvaille()
	await _tester_f1()
	await _tester_la_partie_relue()
	auto.actif = false
	await _tester_systeme_eteint()
	await _tester_carte_de_jeu()
	print("\nBilan : %d / %d tests réussis" % [_nb - _echecs, _nb])
	quit(1 if _echecs > 0 else 0)


func _tester_les_cles() -> void:
	print("\n-- Les cinq qualités --")
	var lues: Array = Catalogue.reglages_outils()["qualites"]
	_verifier(lues.map(func(q: Dictionary) -> String: return q["id"]) == QUALITES
		and lues.map(func(q: Dictionary) -> float: return q["vitesse"]) == DIVISEURS,
		"pierre, cuivre, fer, or, cristal : le temps divisé par %s" % [DIVISEURS])
	var bien := true
	for id: String in ["pioche", "hache_bucheron"]:
		for i in 5:
			var cle: String = Outils.cle(id, QUALITES[i])
			var objet := Catalogue.obtenir_objet(cle)
			bien = bien and objet["rarete"] == QUALITES[i] and objet["type"] == "outil" \
				and objet["emplacement"] == "" and not objet.has("niveau") and Outils.rang(cle) == i \
				and Butin.nom(cle) == Catalogue.obtenir_objet(id)["nom"]
	_verifier(bien, "chacune a sa clé, sans niveau, et ne s'équipe pas")
	_verifier(Outils.cle("pioche", "pierre") == "pioche", "un outil d'avant est de la première qualité")
	_verifier(["pioche:pierre", "pioche:rare", "epee:cuivre", "pioche:cuivre:5"].all(
		func(cle: String) -> bool: return Catalogue.obtenir_objet(cle).is_empty()),
		"ni pioche rare, ni épée en cuivre, ni pioche de niveau 5")
	# La longue-vue : un outil, mais ni pioche ni hache.
	var outils: Array = Catalogue.reglages_outils()["outils"].values()
	var autres := Catalogue.filtrer_objets(func(o: Dictionary) -> bool: return o["type"] == "outil" and not o["id"] in outils)
	_verifier(not autres.is_empty() and autres.all(func(o: Dictionary) -> bool:
		return not o["rarete"] in QUALITES and Outils.effet(o["id"]) == "" and QUALITES.all(
			func(q: String) -> bool: return Catalogue.obtenir_objet(o["id"] + ":" + q).is_empty())),
		"un outil sans qualité n'en reçoit jamais : %s" % [autres.map(func(o: Dictionary) -> String: return o["id"] + " " + o["rarete"])])
	_verifier(Catalogue.lister_raretes().size() == 5 and not Catalogue.lister_raretes().any(
		func(r: Dictionary) -> bool: return r["id"] in QUALITES), "les raretés de l'équipement sont les mêmes")
	var prix: Array = QUALITES.map(func(q: String) -> int: return Butin.prix(Outils.cle("pioche", q)))
	var monte := true
	for i in range(1, 5):
		monte = monte and prix[i] > prix[i - 1]
	_verifier(monte, "de plus en plus chères %s" % [prix])
	_sac.charger_dictionnaire({"pioche:cuivre": 1, "pioche": 1, "pioche:or": 1, "hache_bucheron": 1})
	_verifier(Outils.meilleur(_sac, "pioche") == "pioche:or" and Outils.meilleur(_sac, "hache_bucheron") == "hache_bucheron",
		"la meilleure du sac est choisie, chaque outil pour lui")
	_verifier(Outils.effet("pioche:cuivre") == "Vitesse × 1,25" and Outils.effet("pioche:cristal") == "Vitesse × 3"
		and Outils.effet("pioche") == "" and Outils.effet("epee") == "", "l'info-bulle dit la vitesse")


# Écart entre deux couleurs telles que l'œil les voit (espace OKLab) : 0,1 se
# remarque au premier coup d'œil.
func _oklab(c: Color) -> Vector3:
	var l := c.srgb_to_linear()
	var lms := Vector3(0.4122 * l.r + 0.5363 * l.g + 0.0515 * l.b,
		0.2119 * l.r + 0.6807 * l.g + 0.1074 * l.b, 0.0883 * l.r + 0.2817 * l.g + 0.6300 * l.b)
	lms = Vector3(pow(lms.x, 1.0 / 3.0), pow(lms.y, 1.0 / 3.0), pow(lms.z, 1.0 / 3.0))
	return Vector3(0.2105 * lms.x + 0.7936 * lms.y - 0.0041 * lms.z,
		1.9780 * lms.x - 2.4286 * lms.y + 0.4506 * lms.z, 0.0259 * lms.x + 0.7828 * lms.y - 0.8087 * lms.z)


func _tester_les_couleurs() -> void:
	print("\n-- Les couleurs --")
	var toutes := {}
	for rarete in Catalogue.lister_raretes():
		toutes[rarete["id"]] = Color(rarete["couleur"])
	for id: String in QUALITES:
		toutes[id] = Color(Catalogue.obtenir_rarete(id)["couleur"])
	var pire := INF
	var paire := ""
	var contraste := INF
	for id: String in QUALITES:
		contraste = minf(contraste, (toutes[id].srgb_to_linear().get_luminance() + 0.05)
			/ (FOND_SOMBRE.srgb_to_linear().get_luminance() + 0.05))
		for autre: String in toutes:
			var ecart := _oklab(toutes[id]).distance_to(_oklab(toutes[autre]))
			if autre != id and ecart < pire:
				pire = ecart
				paire = id + " et " + autre
	_verifier(pire > 0.1, "aucune ne ressemble à une autre, équipement compris (au plus près : %s, %.2f)" % [paire, pire])
	_verifier(contraste >= 4.5, "lisibles sur fond sombre (contraste %.1f au moins)" % contraste)
	var montre: Dictionary = _scene.get_node("Hud").fournisseur_donnees.montrer_objet("hache_bucheron:cuivre")
	_verifier(montre["couleur"] == Catalogue.obtenir_rarete("cuivre")["couleur"] and montre["rarete"] == "Cuivre",
		"dans le sac, la hache en cuivre a sa couleur et son nom")


# Le temps entre le clic et le dernier coup, au même endroit, pour chaque qualité.
func _tester_les_durees() -> void:
	print("\n-- Plus la qualité est haute, plus on va vite --")
	for metier: Node in [_mineur, _bucheron]:
		var chose: StaticBody3D = _rochers()[0] if metier == _mineur else _scene.get_node("DecorsForest/Tree_01")
		var durees: Array = []
		var coups: Array = []
		for i in 5:
			var cle: String = Outils.cle(metier.outil, QUALITES[i])
			# Tous les moins bons restent dans le sac.
			_sac.vider()
			for q in i + 1:
				_sac.ajouter(Outils.cle(metier.outil, QUALITES[q]))
			if metier == _mineur:
				await _contre(chose)
			else:
				await _devant(chose)
			var images := 0
			if metier == _mineur:
				await _clic_droit(_mineur_vise(chose))
			else:
				await _clic_droit(chose.global_position + Vector3.UP * 1.5)
			if not metier.coupe_en_cours() or metier._outil != cle:
				_verifier(false, "%s : elle devait servir (%s)" % [cle, metier._outil])
				return
			var geste: float = metier._rythme
			_verifier(geste > 0.9 and geste < 1.2, "%s : %d coups, geste à %d %%" % [cle, metier._coups_prevus, roundi(geste * 100)])
			while metier.coupe_en_cours() and images < 900:
				await physics_frame
				images += 1
			durees.append(images / 60.0)
			coups.append(metier._coups)
			_verifier(not Arbres.est_debout(chose), "%.2f s" % durees[i])
			_joueur.global_position = chose.global_position + Vector3(12.0, 2.0, 0.0)
			await _secondes(4.0)
			metier._coupes[chose]["reste"] = 0.0
			await _images(30)
		var justes := true
		for i in 5:
			justes = justes and absf(durees[0] / durees[i] / DIVISEURS[i] - 1.0) < 0.07
		_verifier(justes, "%s : %s s, soit le temps divisé par %s" % [metier.verbe, durees,
			durees.map(func(d: float) -> float: return snappedf(durees[0] / d, 0.01))])
		_verifier(coups == [5, 4, 4, 3, 2], "de moins en moins de coups %s" % [coups])
		var ligne: String = _journal.lignes.filter(func(l: String) -> bool: return l.begins_with("[metier]")).back()
		_verifier(ligne.contains(metier.verbe) and ligne.contains(metier.outil + ":cristal (Cristal), 2 coups en "),
			"au journal : " + ligne)


func _tester_gaspard() -> void:
	print("\n-- Gaspard --")
	var marchand: Marchand = _donnees.marchand
	var tirage := RandomNumberGenerator.new()
	tirage.seed = 5
	_verifier(Outils.pour_le_marchand(0, tirage).is_empty(), "réputation 0 : rien que la première qualité, toujours en vente")
	_verifier(Outils.pour_le_marchand(10, tirage) == {"hache_bucheron:cristal": 1, "pioche:cristal": 1}, "réputation 10 : le cristal")
	var moyennes: Array = []
	for palier in 11:
		var total := 0
		for i in 400:
			for cle: String in Outils.pour_le_marchand(palier, tirage):
				total += Outils.rang(cle)
		moyennes.append(snappedf(total / 800.0, 0.01))
	var monte := true
	for i in range(1, 11):
		monte = monte and moyennes[i] > moyennes[i - 1]
	_verifier(monte, "toujours meilleurs quand la réputation monte %s" % [moyennes])

	# Son vrai stock, à la réputation la plus haute.
	for i in 10:
		_scene.get_node("Essais/PanneauF1").reputation()
	marchand.renouveler_si_besoin(_donnees.quetes, tirage)
	_verifier(marchand.stock.get("pioche") == 1 and marchand.stock.get("pioche:cristal") == 1,
		"la pioche simple reste en vente à côté")
	_sac.charger_dictionnaire({"pioche": 1, "epee": 1})
	_sac.pieces = 7000
	_verifier(marchand.acheter("pioche:cristal", _sac) == "" and _sac.compter("pioche:cristal") == 1 and _sac.pieces == 1000,
		"achetée %s" % Butin.texte_monnaie(Marchand.prix_achat("pioche:cristal")))
	_verifier(marchand.vendre("pioche:cristal", _sac) != "" and _sac.compter("pioche:cristal") == 1,
		"la meilleure ne se vend pas, même d'un clic de travers")
	_verifier(marchand.vendre("pioche", _sac) == "" and _sac.compter("pioche") == 0, "la moins bonne se vend")
	_sac.charger_dictionnaire({"pioche:fer": 2})
	_verifier(marchand.vendre("pioche:fer", _sac) == "" and marchand.vendre("pioche:fer", _sac) != "",
		"deux pareilles : une se vend, l'autre reste")
	_sac.charger_dictionnaire({"longue_vue": 1})
	_verifier(marchand.vendre("longue_vue", _sac) != "" and _sac.compter("longue_vue") == 1, "la longue-vue ne se vend pas")

	# La vraie boutique : le nom, la qualité et la couleur.
	_sac.charger_dictionnaire({"pioche:cuivre": 1, "pioche": 1})
	marchand.stock = {"hache_bucheron:or": 1}
	var boutique: Node = _scene.get_node("Boutique")
	var ligne: Button = boutique._ligne(VBoxContainer.new(), "hache_bucheron:or", 1, 2500, func(_c: String) -> void: pass)
	_verifier(ligne.text.contains("Hache de bûcheron (Or)") and ligne.tooltip_text.contains("Vitesse × 2")
		and ligne.get_theme_color("font_color") == Color(Catalogue.obtenir_rarete("or")["couleur"]),
		"en boutique : « %s », à sa couleur" % ligne.text.replace("\n", " "))
	ligne.get_parent().free()
	var cases: Array = boutique._objets_du_sac(_sac.vers_dictionnaire())
	var details := {}
	for case: Dictionary in cases:
		if case.has("cle"):
			details[case["cle"]] = case["detail"]
	_verifier(details["pioche:cuivre"].begins_with("Un outil ne se vend pas") and details["pioche"].begins_with("Clic droit : vendre"),
		"et elle dit laquelle peut se vendre")


func _tester_la_chance() -> void:
	print("\n-- En trouver --")
	var tirage := RandomNumberGenerator.new()
	tirage.seed = 11
	var reglages := Catalogue.reglages_outils()
	for coffre: bool in [false, true]:
		_sac.charger_dictionnaire({"pioche": 1, "hache_bucheron": 1})
		var trouves := {}
		for i in 10000:
			var cle := Outils.trouver(_sac, tirage, coffre)
			if cle != "":
				trouves[cle] = int(trouves.get(cle, 0)) + 1
		var total := 0
		for cle in trouves:
			total += trouves[cle]
		var voulu: float = reglages["chance_dans_un_coffre" if coffre else "chance_sur_un_corps"]
		_verifier(absf(total / 10000.0 - voulu) < voulu * 0.15 and trouves.size() == 8,
			"%s : %.1f %%, %s" % ["coffre" if coffre else "corps", total / 100.0, trouves])
	_sac.charger_dictionnaire({"pioche:fer": 1, "hache_bucheron:cristal": 1})
	var meilleurs := {}
	for i in 10000:
		meilleurs[Outils.trouver(_sac, tirage, true)] = true
	meilleurs.erase("")
	_verifier(meilleurs.has_all(["pioche:or", "pioche:cristal"]) and meilleurs.size() == 2,
		"toujours mieux que ce qu'on a %s" % [meilleurs.keys()])


# Un vrai corps : son butin est le même, et l'outil tombe à côté, en plus.
func _tester_une_trouvaille() -> void:
	print("\n-- Un outil tombe à côté d'un corps --")
	var butin: Node = _scene.get_node("ButinJoueur")
	var sol: Node = _scene.get_node("Essais/ObjetsAuSol")
	var reglages := Catalogue.reglages_outils()
	var chance: float = reglages["chance_sur_un_corps"]
	var parts: Dictionary = reglages["trouvailles"]
	var butins := Catalogue.reglages_butin()
	var sans_hasard: Dictionary = butins.get("sans_hasard", {})
	_verifier(not sans_hasard.is_empty(), "la carte d'essai n'a pas de butin au hasard : aucun outil trouvé (gains_fixes.gd)")
	butins["sans_hasard"] = {}  # la trouvaille ne sert que là où le butin se tire au hasard
	_sac.charger_dictionnaire({"pioche": 1, "hache_bucheron": 1})
	await _contre(_rochers()[0], 2.0)
	for toujours: bool in [false, true]:
		reglages["chance_sur_un_corps"] = 1.0 if toujours else 0.0
		reglages["trouvailles"] = {"cuivre": 1}
		var ennemi: Node3D = get_nodes_in_group("ennemis").filter(func(e: Node) -> bool:
			return "donnees" in e and e.donnees.get("famille", "") == "squelette" and e.est_vivant())[0]
		ennemi.process_mode = Node.PROCESS_MODE_INHERIT
		ennemi.global_position = _joueur.global_position + Vector3(1.5, 0.0, 0.0)
		ennemi.subir_degats(1000000)
		await _secondes(0.2)
		ennemi.butin = {"id": "potion_vie", "rarete": "commun", "quantite": 2}
		ennemi.autres_butins = []  # ni son argent ni ses os : la chance se tire pour chaque objet pris
		var potions := _sac.compter("potion_vie")
		_verifier(butin.fouiller(ennemi) and _sac.compter("potion_vie") == potions + 2, "le butin du corps est pris")
		_verifier(sol._objets().size() == (1 if toujours else 0),
			"un outil par terre, en plus" if toujours else "sans la chance, rien de plus")
	reglages["chance_sur_un_corps"] = chance
	reglages["trouvailles"] = parts
	butins["sans_hasard"] = sans_hasard
	if sol._objets().is_empty():
		return
	var objet: Node3D = sol._objets()[0]
	var cle: String = objet.fiche["cle"]
	_verifier(cle in ["pioche:cuivre", "hache_bucheron:cuivre"] and _sac.compter(cle) == 0, "%s, pas dans le sac" % cle)
	_verifier(objet.get_node("SigneButin").modulate.is_equal_approx(Color(Catalogue.obtenir_rarete("cuivre")["couleur"])),
		"son signe a la couleur du cuivre")
	_verifier(_journal.lignes.any(func(l: String) -> bool: return l.begins_with("[butin] tombé : " + cle)), "noté au journal")
	await _secondes(Catalogue.reglage("jeter_attente_s") + 0.3)
	_verifier(sol.fouiller(objet) and _sac.compter(cle) == 1 and Outils.meilleur(_sac, Butin.objet_possede(cle)["id"]) == cle,
		"ramassé : il sert aussitôt")


func _tester_f1() -> void:
	print("\n-- F1 --")
	_sac.charger_dictionnaire({})
	var bouton: Button = _scene.find_child("Outils_or", true, false)
	_verifier(bouton != null, "un bouton par qualité")
	if bouton == null:
		return
	bouton.pressed.emit()
	_verifier(_sac.vers_dictionnaire() == {"hache_bucheron:or": 1, "pioche:or": 1}, "il donne la pioche et la hache")
	await process_frame


# Écrite, relue : les qualités restent. Une partie d'avant garde ses outils.
func _tester_la_partie_relue() -> void:
	print("\n-- La partie relue --")
	var auto: Node = root.get_node("Sauvegarde")
	_sac.charger_dictionnaire({"pioche:cristal": 1, "hache_bucheron": 1, "pioche": 2})
	auto.demander_sauvegarde()
	await _secondes(1.0)
	_scene.free()
	_sac.vider()
	auto.demarrer()
	await _ouvrir_scene()
	_verifier(_sac.compter("pioche:cristal") == 1 and _sac.compter("pioche") == 2 and _sac.compter("hache_bucheron") == 1,
		"rien ne se perd et rien ne se redonne %s" % [_sac.vers_dictionnaire()])
	_scene.free()


func _tester_systeme_eteint() -> void:
	print("\n-- Système éteint --")
	Catalogue.forcer_systeme("outils_qualite", false)
	_donnees.reinitialiser()
	_sac.ajouter("pioche:cristal")
	await _ouvrir_scene()
	var tirage := RandomNumberGenerator.new()
	_verifier(Outils.vitesse("pioche:cristal") == 1.0 and Outils.pour_le_marchand(10, tirage).is_empty()
		and Outils.trouver(_sac, tirage, true) == "", "toutes vont à la même vitesse, rien à vendre ni à trouver")
	_verifier(_sac.compter("pioche:cristal") == 1 and Outils.meilleur(_sac, "pioche") == "pioche:cristal", "celle du sac y reste et sert encore")
	_verifier(Catalogue.obtenir_objet("pioche")["rarete"] == "commun", "la pioche simple redevient blanche")
	_verifier(root.find_child("Outils_or", true, false) == null, "pas de bouton dans F1")
	_scene.free()
	Catalogue.forcer_systeme("outils_qualite", true)


func _tester_carte_de_jeu() -> void:
	print("\n-- La carte de jeu ne change pas --")
	_donnees.reinitialiser()
	await _ouvrir_scene("res://scenes/main.tscn")
	_verifier(not Catalogue.systeme_actif("outils_qualite") and Catalogue.obtenir_objet("pioche")["rarete"] == "commun",
		"pas de qualités d'outils")
	_donnees.marchand.cycle = -1
	_donnees.marchand.renouveler_si_besoin(_donnees.quetes, RandomNumberGenerator.new())
	_verifier(not _donnees.marchand.stock.keys().any(Outils.est_un_outil), "Gaspard n'en vend pas")
	_scene.free()
