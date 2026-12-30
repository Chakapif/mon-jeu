extends SceneTree
## =============================================================================
## test_cartes_couleurs.gd — Une carte à chaque niveau, à couleurs, et la relance
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_cartes_couleurs.gd
## Sur Jeanzantest : ce que vaut chaque couleur, les limites, qui sort au tirage, les
## chances de chaque vague, les choix en attente et leur sauvegarde. Graines fixes.

const Cartes := preload("res://scripts/cartes.gd")
const Commandes := preload("res://scripts/commandes_terminal.gd")
const COULEURS := ["commun", "peu_commun", "rare", "epique", "legendaire"]
const EQUIPEMENTS := {
	"chevalier": ["epee", "cuirasse"], "elfe": ["arc", "cape_elfe"], "magicien": ["baton", "robe_magicien"],
	"cape et épée": ["epee", "cape_elfe"], "cape et bâton": ["baton", "cape_elfe"], "robe et épée": ["epee", "robe_magicien"],
	"robe et arbalète": ["arbalete", "robe_magicien"], "cuirasse et arc": ["arc", "cuirasse"], "cuirasse et bâton": ["baton", "cuirasse"],
}

var _echecs := 0
var _joueur: Node
var _cartes: Ameliorations


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _images(nombre: int) -> void:
	for i in nombre:
		await process_frame


func _aller(scene: String) -> void:
	change_scene_to_file(scene)
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == scene:
			break
	await _images(20)


func _porter(arme: String, tenue: String) -> void:
	for piece: Array in [["arme", arme], ["torse", tenue]]:
		if piece[1] == "":
			_joueur.desequiper(piece[0])
		else:
			_joueur.inventaire.ajouter(piece[1])
			_joueur.equiper(piece[0], piece[1])


# Une partie neuve, au niveau 1, sans carte.
func _neuf() -> void:
	_joueur.reinitialiser()
	_cartes.hasard.seed = 7


func _lancer() -> void:
	_joueur = root.get_node("Joueur")
	_cartes = _joueur.ameliorations
	await _aller(Cartes.CARTES["jeanzantest"]["scene"])
	_les_couleurs()
	_les_limites()
	_l_armure()
	_les_choix_gagnes()
	_les_anciennes_parties()
	_le_tirage()
	_changer_d_equipement()
	_la_carte_du_melange()
	_l_epuisement()
	_la_relance()
	_la_commande()
	print("\n%s" % ("TOUT EST OK" if _echecs == 0 else "%d ECHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


# L'écart permis entre une chance et ce qu'on en voit sur tant de tirages : le hasard
# seul le dépasse une fois sur deux mille.
func _ecart(pour_cent: float, combien: int) -> float:
	return 350.0 * sqrt(pour_cent / 100.0 * (1.0 - pour_cent / 100.0) / combien)


func _les_couleurs() -> void:
	print("\n-- Cinq couleurs, cinq effets --")
	var fautes := []
	for carte: Dictionary in Catalogue.lister_ameliorations():
		if carte["rarete_fixe"] != "":
			continue
		var effets := []
		var textes := []
		for couleur: String in COULEURS:
			_neuf()
			_verifier_donner(carte["id"], couleur, fautes)
			effets.append(absf(_total(carte)))
			textes.append(Ameliorations.texte_effet(Ameliorations.a_la_rarete(carte, couleur)))
		for i in 4:
			if effets[i + 1] <= effets[i] or textes[i + 1] == textes[i]:
				fautes.append([carte["id"], effets, textes])
				break
	_verifier(fautes.is_empty(), "chaque couleur fait mieux que la précédente, et l'écrit %s" % [fautes])
	var brutal := COULEURS.map(func(couleur: String) -> float:
		return Ameliorations.a_la_rarete(Catalogue.obtenir_amelioration("degats_brutal"), couleur)["multiplie"])
	_verifier(brutal.map(func(x: float) -> float: return snappedf(x, 0.001)) == [1.2, 1.25, 1.32, 1.44, 1.6], "coup brutal %s" % [brutal])
	_verifier(Ameliorations.texte_effet(Ameliorations.a_la_rarete(Catalogue.obtenir_amelioration("duree_fleches"), "peu_commun")).begins_with("+1,5 "),
		"une demi-seconde s'écrit")
	_verifier(Ameliorations.a_la_rarete(Catalogue.obtenir_amelioration("double_saut"), "legendaire")["ajoute"] == 1.0, "le double saut violet ne donne qu'un saut")


func _verifier_donner(id: String, couleur: String, fautes: Array) -> void:
	if not _cartes.donner(id, couleur) or _cartes.nombre(id) != 1:
		fautes.append([id, couleur, "refusée"])


# Ce que la carte change, sans se soucier de ce qu'on porte.
func _total(carte: Dictionary) -> float:
	return _cartes.total(carte["id"])


func _les_limites() -> void:
	print("\n-- Les prises s'additionnent, jusqu'à une limite --")
	var pv: int = Catalogue.obtenir_classe("mj")["points_de_vie"]
	_neuf()
	_cartes.donner("vie")
	_cartes.donner("vie", "legendaire")
	_joueur.actualiser_le_style()
	_verifier(_joueur.personnage.obtenir_pv_max() == pv + 600, "vie blanche puis orange : +600 (%d)" % _joueur.personnage.obtenir_pv_max())
	_verifier(_cartes.nombre("vie") == 2 and _cartes.couleurs_de("vie") == ["commun", "legendaire"], "deux prises, chacune sa couleur")
	_porter("arc", "cape_elfe")
	_cartes.donner("degats_arc")
	_cartes.donner("degats_arc", "legendaire")
	_verifier(is_equal_approx(_cartes.valeur("degats_arc", 1.0), 1.48), "arc blanche et orange : 1,48 et non 1,52 (%.2f)" % _cartes.valeur("degats_arc", 1.0))
	var prises := 0
	while _cartes.donner("vitesse", "legendaire") and prises < 10:
		prises += 1
	_verifier(prises == 3 and is_equal_approx(_cartes.valeur("vitesse", 1.0), 1.4), "vitesse orange : trois prises, +40 %% et pas plus (%d, %.2f)" % [prises, _cartes.valeur("vitesse", 1.0)])
	_verifier(not _cartes.possibles().any(func(a: Dictionary) -> bool: return a["id"] == "vitesse"), "pleine, elle ne sort plus")
	_verifier(_cartes.user("vitesse") and _cartes.nombre("vitesse") == 2 and not _cartes.user("armure"), "une prise peut s'user")


# Ce qui passe d'un coup de 1000, armure et cartes comprises.
func _coup_recu() -> int:
	var combat: Node = current_scene.get_node("Player/CombatJoueur")
	_joueur.actualiser_le_style()
	_joueur.personnage.restaurer_tout()
	var avant: int = _joueur.personnage.obtenir_pv()
	combat.recevoir_degats(1000)
	return avant - _joueur.personnage.obtenir_pv()


func _l_armure() -> void:
	print("\n-- Armure et cartes : 75 % des coups au plus --")
	_neuf()
	_joueur.personnage.definir_niveau(14)
	_porter("dague_rouillee", "")
	var nu := _coup_recu()
	for i in 3:
		_cartes.donner("armure", "legendaire")
	_verifier(nu == 1000 and _coup_recu() == 600, "sans armure, les cartes en arrêtent 40 %")
	var fournisseur: RefCounted = current_scene.get_node("Hud").fournisseur_donnees
	for tenue: String in ["cuirasse", "cuirasse:epique", "cuirasse:legendaire"]:
		_porter("epee", tenue)
		var passe: float = 1.0 - _joueur.personnage.reduction_armure()
		var recu := _coup_recu()
		var attendu := roundi(1000.0 * maxf(passe * 0.6, minf(0.25, passe)))
		_verifier(recu == attendu, "%s, qui laisse passer %d %% : %d reçus" % [tenue, roundi(passe * 100.0), recu])
		_verifier(roundi((1.0 - fournisseur.obtenir_totaux()["reduction"]) * 1000.0) == recu, "le profil dit pareil")
	var recus := []
	for couleur: String in COULEURS:
		_porter("epee", "cuirasse:" + couleur)
		_joueur.personnage.equipement.equiper_objet("casque", "casque:" + couleur)
		_joueur.personnage.equipement.equiper_objet("bouclier", "ecu:" + couleur)
		recus.append(_coup_recu())
	_verifier(recus == [357, 330, 303, 276, 250], "équipement complet et cartes pleines, du blanc à l'orange : jamais plus de 75 %% arrêtés %s" % [recus])
	_joueur.reinitialiser()


func _les_choix_gagnes() -> void:
	print("\n-- Une carte à chaque niveau --")
	_neuf()
	_verifier(_cartes.choix_dus() == 0, "partie neuve : rien")
	_joueur.personnage.gagner_niveaux(4)
	_verifier(_cartes.choix_dus() == 4, "du niveau 1 au niveau 5 : %d cartes" % _cartes.choix_dus())
	_neuf()
	_joueur.personnage.ajouter_experience(100)
	_verifier(_joueur.personnage.obtenir_niveau() == 2 and _cartes.choix_dus() == 1, "par l'expérience aussi")
	_joueur.personnage.definir_pv(0)
	_joueur.personnage.gagner_niveaux(1)
	_verifier(_cartes.choix_dus() == 1, "un niveau gagné après la mort ne donne rien")
	_neuf()
	_joueur.assaut.prochaine = 2
	_joueur.personnage.gagner_niveaux(1)
	_joueur.assaut.prochaine = 9
	_joueur.personnage.gagner_niveaux(1)
	_verifier(_cartes.vagues_en_attente() == [2, 9], "chacune garde la vague où elle est gagnée %s" % [_cartes.vagues_en_attente()])
	_cartes.offrir_choix()
	_verifier(_cartes.vagues_en_attente() == [9, 2, 9], "celle de Luthien passe devant")
	var tirage := _cartes.tirage_en_cours(3)
	_cartes.choisir(tirage[0]["id"], tirage[0]["rarete"])
	_verifier(_cartes.vagues_en_attente() == [2, 9] and _cartes.prises() == [tirage[0]["id"] + ":" + tirage[0]["rarete"]], "prise, avec sa couleur %s" % [_cartes.prises()])
	var ecrit: Dictionary = JSON.parse_string(JSON.stringify(_joueur.vers_dictionnaire()))
	tirage = _cartes.tirage_en_cours(3)
	for tour in 3:
		ecrit = JSON.parse_string(JSON.stringify(_joueur.vers_dictionnaire()))
		_joueur.reinitialiser()
		_joueur.charger_dictionnaire(ecrit)
	_verifier(_cartes.vagues_en_attente() == [2, 9] and _noms(_cartes.tirage_en_cours(3)) == _noms(tirage), "relue trois fois : mêmes choix, mêmes cartes %s" % [_noms(tirage)])
	_joueur.assaut.nouvelle_partie()
	_cartes.reinitialiser()
	_verifier(_cartes.choix_dus() == 0 and _cartes.acquises().is_empty(), "la mort efface tout")


func _noms(tirage: Array) -> Array:
	return tirage.map(func(a: Dictionary) -> String: return "%s:%s" % [a["id"], a["rarete"]])


func _les_anciennes_parties() -> void:
	print("\n-- Une partie d'avant --")
	for cas: Array in [[13, 2, 0, 0], [13, 1, 0, 1], [13, 2, 1, 1], [4, 0, 0, 0]]:
		_neuf()
		_joueur.personnage.definir_niveau(cas[0])
		_cartes.charger_dictionnaire({"acquises": {"vie": 2}, "paliers_choisis": cas[1], "offerts": cas[2]})
		_verifier(_cartes.choix_dus() == cas[3] and _cartes.couleurs_de("vie") == ["commun", "commun"],
			"niveau %d, %d choix faits, %d offert(s) : %d en attente" % [cas[0], cas[1], cas[2], _cartes.choix_dus()])
	_cartes.charger_dictionnaire({"prises": ["vie:arc-en-ciel", "armure:rare", "carte_inconnue:rare", 12, "vitesse"], "en_attente": ["3", "abc", ""]})
	_verifier(_cartes.prises() == ["vie:commun", "armure:rare", "vitesse:commun"], "couleur inconnue, lue en blanc %s" % [_cartes.prises()])
	_verifier(_cartes.choix_dus() == 4, "une carte disparue est rendue en choix, un choix abîmé reste un choix (%d)" % _cartes.choix_dus())


# Les chances lues sur [param combien] tirages : ce qui sort, et de quelle couleur.
func _compter(combien: int, vague: int) -> Dictionary:
	var lu := {"deux_perso": 0, "sans_eveillee": 0, "endormies_laides": 0, "endormie_seule": 0, "doublons": 0, "classes": {}, "couleurs": {}, "ids": {}, "perso": 0}
	for i in combien:
		var tirage := _cartes.tirer(3, vague)
		var perso := tirage.filter(func(a: Dictionary) -> bool: return a["style"] == "")
		var eveillees := tirage.filter(func(a: Dictionary) -> bool: return a["style"] != "" and not a["endormie"])
		var endormies := tirage.filter(func(a: Dictionary) -> bool: return a["endormie"])
		lu["deux_perso"] += int(perso.size() == 2)
		lu["sans_eveillee"] += int(eveillees.is_empty())
		lu["endormie_seule"] += int(eveillees.is_empty() and not endormies.is_empty())
		lu["endormies_laides"] += endormies.filter(func(a: Dictionary) -> bool: return a["rarete"] in ["commun", "peu_commun"]).size()
		var ids := {}
		for a: Dictionary in tirage:
			ids[a["id"]] = true
			lu["ids"][a["id"]] = int(lu["ids"].get(a["id"], 0)) + 1
			if a["endormie"]:
				lu["ids"][a["id"] + " endormie"] = int(lu["ids"].get(a["id"] + " endormie", 0)) + 1
			if a["style"] != "":
				lu["classes"][a["style"]] = int(lu["classes"].get(a["style"], 0)) + 1
			elif a["rarete_fixe"] == "":
				lu["perso"] += 1
				lu["couleurs"][a["rarete"]] = int(lu["couleurs"].get(a["rarete"], 0)) + 1
		lu["doublons"] += int(ids.size() < 3)
	return lu


func _le_tirage() -> void:
	print("\n-- Qui sort, et de quelle couleur --")
	var lignes: Array = Styles.reglages()["cartes"]["par_vague"]
	_verifier(lignes.size() == 9 and lignes.all(func(ligne: Array) -> bool:
		return ligne.size() == 5 and ligne.reduce(func(a: float, b: float) -> float: return a + b) == 100.0), "neuf vagues, 100 % à chaque ligne")
	_verifier(lignes.map(func(ligne: Array) -> int: return int(ligne[4])) == [15, 16, 18, 20, 22, 24, 26, 28, 30], "orange de 15 à 30 %")
	_verifier(_cartes.chances(1)["legendaire"] == 15.0 and _cartes.chances(9)["legendaire"] == 30.0 and _cartes.chances(34) == _cartes.chances(9)
		and _cartes.chances(0) == _cartes.chances(1), "au-delà de la 9, comme à la 9")
	_neuf()
	_porter("dague_rouillee", "")
	var lu := _compter(4000, 1)
	_verifier(lu["classes"].is_empty() and lu["ids"].size() == 14, "à la dague rouillée, trois cartes de personnage parmi quatorze %s" % [lu["ids"].keys()])
	_verifier(absf(lu["ids"].get("double_saut", 0) / 40.0 - 20.0) < _ecart(20.0, 4000), "double saut : %.1f %% des premiers choix" % (lu["ids"].get("double_saut", 0) / 40.0))
	_porter("epee", "")
	lu = _compter(500, 1)
	_verifier(lu["deux_perso"] == 500 and lu["classes"].keys() == ["guerrier"], "premier choix, une épée en main : deux de personnage, une de chevalier %s" % [lu["classes"]])
	_cartes.donner("hauteur_saut")
	lu = _compter(4000, 1)
	_verifier(absf(lu["deux_perso"] / 40.0 - 65.0) < _ecart(65.0, 4000), "ensuite, deux cartes de personnage : %.1f %%" % (lu["deux_perso"] / 40.0))
	_verifier(lu["sans_eveillee"] == 0 and lu["classes"].size() == 3, "sans tenue non plus, toujours une carte qui va avec l'épée %s" % [lu["classes"]])
	for nom: String in EQUIPEMENTS:
		_porter(EQUIPEMENTS[nom][0], EQUIPEMENTS[nom][1])
		lu = _compter(1500, 5)
		_verifier(lu["sans_eveillee"] == 0 and lu["endormies_laides"] == 0 and lu["doublons"] == 0 and absf(lu["deux_perso"] / 15.0 - 65.0) < 4.0,
			"%s : toujours une carte qui marche, les endormies belles, jamais deux fois la même (%d, %d, %d, %.0f %%)" % [
			nom, lu["sans_eveillee"], lu["endormies_laides"], lu["doublons"], lu["deux_perso"] / 15.0])
	_porter("epee", "cape_elfe")
	lu = _compter(1500, 1)
	_verifier(lu["ids"].get("degats_brutal", 0) > lu["ids"].get("degats_brutal endormie", 0)
		and lu["ids"].get("recharge_charge", 0) == lu["ids"].get("recharge_charge endormie", 0), "cape et épée : le coup brutal marche, la charge dort")
	_porter("epee", "cuirasse")
	for vague: int in [1, 5, 9]:
		lu = _compter(4000, vague)
		var lues := COULEURS.map(func(c: String) -> float: return snappedf(lu["couleurs"].get(c, 0) * 100.0 / lu["perso"], 0.1))
		var justes := range(5).all(func(i: int) -> bool: return absf(lues[i] - float(lignes[vague - 1][i])) < _ecart(lignes[vague - 1][i], lu["perso"]))
		_verifier(justes, "vague %d : %s pour %s" % [vague, lues, lignes[vague - 1]])


# Une belle carte endormie donne envie de changer : elle doit encore être là après.
func _changer_d_equipement() -> void:
	print("\n-- Changer d'équipement pour une carte endormie --")
	var gardees := 0
	var adaptees := 0
	for i in 200:
		_neuf()
		_cartes.hasard.seed = i
		_cartes.donner("hauteur_saut")
		_porter("epee", "cuirasse")
		_cartes.offrir_choix()
		var avant := _noms(_cartes.tirage_en_cours(3))
		var de_l_elfe := _cartes.tirage_en_cours(3).any(func(a: Dictionary) -> bool: return a["style"] == "elfe")
		_porter("arc", "cape_elfe")
		var apres := _cartes.tirage_en_cours(3)
		if not apres.any(func(a: Dictionary) -> bool: return a["style"] != "" and not a["endormie"]):
			adaptees -= 1000
		if de_l_elfe:
			gardees += 1 if _noms(apres) == avant else -1000
		else:
			adaptees += 1
	_verifier(gardees > 10 and adaptees > 10, "elle est gardée et se réveille (%d), sinon le choix s'adapte (%d)" % [gardees, adaptees])


# « Deux âmes » arrive avec les mélanges : une carte d'essai tient sa place ici.
func _la_carte_du_melange() -> void:
	print("\n-- La carte qui a sa propre chance --")
	var essai: Dictionary = Catalogue.obtenir_amelioration("double_saut").duplicate()
	essai.merge({"id": "carte_d_essai", "chance": "orange", "agit_sur": "rien"}, true)
	Catalogue._ameliorations["carte_d_essai"] = essai
	_neuf()
	_cartes.donner("hauteur_saut")
	for cas: Array in [["epee", "cape_elfe", 1, 15.0], ["epee", "cape_elfe", 9, 30.0], ["epee", "cuirasse", 1, 5.25], ["epee", "cuirasse", 9, 10.5]]:
		_porter(cas[0], cas[1])
		var lu := _compter(4000, cas[2])
		var part: float = lu["ids"].get("carte_d_essai", 0) / 40.0
		_verifier(absf(part - cas[3]) < _ecart(cas[3], 4000) and lu["sans_eveillee"] == 0 and lu["doublons"] == 0, "%s et %s, vague %d : %.1f %% pour %.1f" % [cas[0], cas[1], cas[2], part, cas[3]])
	_cartes.donner("carte_d_essai")
	_verifier(_compter(1000, 9)["ids"].get("carte_d_essai", 0) == 0, "possédée, elle ne sort plus")
	essai["chance"] = 0.05
	_neuf()
	_porter("epee", "cape_elfe")
	var fixe: float = _compter(4000, 9)["ids"].get("carte_d_essai", 0) / 40.0
	_verifier(absf(fixe - 5.0) < _ecart(5.0, 4000), "un nombre fixe la chance : %.1f %%" % fixe)
	Catalogue._ameliorations.erase("carte_d_essai")


func _l_epuisement() -> void:
	print("\n-- Quarante choix de suite --")
	for nom: String in EQUIPEMENTS:
		for au_hasard: bool in [false, true]:
			_neuf()
			_porter(EQUIPEMENTS[nom][0], EQUIPEMENTS[nom][1])
			var pire := 3
			var pleines := 0
			for i in 40:
				_cartes.offrir_choix()
				var tirage := _cartes.tirage_en_cours(3)
				pire = mini(pire, tirage.size())
				pleines += tirage.filter(func(a: Dictionary) -> bool: return _cartes.est_pleine(a)).size()
				var classe := tirage.filter(func(a: Dictionary) -> bool: return a["style"] != "" and not a["endormie"])
				var voulue: Dictionary = tirage[_cartes.hasard.randi_range(0, tirage.size() - 1)] if au_hasard or classe.is_empty() else classe[0]
				if not _cartes.choisir(voulue["id"], voulue["rarete"]):
					pleines += 1000
			if pire < 3 or pleines > 0 or au_hasard and nom == "chevalier":
				_verifier(pire == 3 and pleines == 0, "%s%s : toujours trois cartes, aucune pleine (%d, %d)" % [nom, ", au hasard" if au_hasard else "", pire, pleines])
	_neuf()
	for carte: Dictionary in Catalogue.lister_ameliorations():
		for i in 60:
			_cartes.donner(carte["id"], "legendaire")
	_cartes.offrir_choix()
	_verifier(_cartes.possibles().is_empty() and _cartes.choix_dus() == 0 and _cartes.tirer(3).is_empty(), "tout est plein : plus de choix, aucune erreur")


func _la_relance() -> void:
	print("\n-- D'autres cartes, contre de l'or --")
	_neuf()
	_porter("epee", "cuirasse")
	_joueur.inventaire.pieces = 159999
	_joueur.personnage.gagner_niveaux(2)
	var prix := []
	var pareilles := 0
	for i in 3:
		var avant := _noms(_cartes.tirage_en_cours(3))
		prix.append(_cartes.prix_relance())
		_cartes.relancer()
		pareilles += _noms(_cartes.tirage_en_cours(3)).filter(func(nom: String) -> bool: return nom.get_slice(":", 0) in avant.map(func(a: String) -> String: return a.get_slice(":", 0))).size()
	_verifier(prix == [20000, 40000, 80000] and _joueur.inventaire.pieces == 19999, "2, 4, 8 or %s, reste %d" % [prix, _joueur.inventaire.pieces])
	_verifier(pareilles == 0, "trois cartes différentes à chaque fois")
	var tirage := _noms(_cartes.tirage_en_cours(3))
	_verifier(_cartes.prix_relance() == 160000 and not _cartes.relancer() and _joueur.inventaire.pieces == 19999 and _noms(_cartes.tirage_en_cours(3)) == tirage,
		"trop cher : rien ne change, rien n'est pris")
	var ecrit: Dictionary = JSON.parse_string(JSON.stringify(_joueur.vers_dictionnaire()))
	_joueur.reinitialiser()
	_joueur.charger_dictionnaire(ecrit)
	_verifier(_cartes.prix_relance() == 160000 and _noms(_cartes.tirage_en_cours(3)) == tirage, "jeu fermé puis rouvert : même prix, mêmes cartes")
	_cartes.choisir(tirage[0].get_slice(":", 0), tirage[0].get_slice(":", 1))
	_verifier(_cartes.choix_dus() == 1 and _cartes.prix_relance() == 20000, "au choix suivant, le prix repart à 2 or")


func _la_commande() -> void:
	print("\n-- /carte --")
	_neuf()
	_joueur.assaut.essai = false
	var reponse := Commandes.executer("/carte armure orange")
	_verifier(_cartes.prises() == ["armure:legendaire"] and _cartes.choix_dus() == 0 and _joueur.assaut.essai, "« %s »" % reponse)
	for faux: String in ["", "nimporte", "armure rose"]:
		reponse = Commandes.executer("/carte " + faux)
		_verifier(_cartes.prises().size() == 1 and reponse != "", "/carte %s : « %s »" % [faux, reponse.left(90)])
	_joueur.reinitialiser()
