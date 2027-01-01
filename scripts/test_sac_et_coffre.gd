extends SceneTree
## =============================================================================
## test_sac_et_coffre.gd — Ranger le sac à la souris, et le coffre personnel
## =============================================================================
##   godot --headless --path . -s res://scripts/test_sac_et_coffre.gd
## Avec une fenêtre et `-- --image=/chemin.png`, enregistre aussi l'écran.

const Cartes := preload("res://scripts/cartes.gd")
const Joueur := preload("res://scripts/joueur.gd")
const Sauvegarde := preload("res://scripts/sauvegarde.gd")
const CHEMIN := "user://test_coffre.json"
const POTION := "potion_vie"
const MANA := "potion_mana"
const BOIS := "buche"
## Une clé que le catalogue ne connaît pas : le code la traite comme un texte.
const INCONNU := "objet_disparu:rare:25"
const DE_QUETE := "relique_de_test"
const CASQUE := "casque:rare:1:force"

var _echecs := 0
var _auto: Node
var _joueur: Node
var _scene: Node
var _hud: CanvasLayer
var _coffre: Node3D
var _fenetre: CanvasLayer


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	_auto = root.get_node("Sauvegarde")
	_joueur = root.get_node("Joueur")
	_auto.chemin_carnet = "user://test_coffre_manches.cfg"
	_nettoyer()
	root.size = Vector2i(1280, 720)

	_tester_carte_de_jeu()
	Catalogue.choisir_reglages("essai")
	_tester_ranger()
	_tester_sac_plein()
	_tester_coffre()
	_tester_refus()
	_tester_au_hasard()
	_tester_sauvegarde()
	_tester_anciennes()
	_tester_abimees()
	_tester_quantites_normales()
	_tester_quantites_absurdes()
	_tester_partie_perdue()
	await _tester_en_jeu()
	await _tester_mort_en_jeu(false)
	await _tester_mort_en_jeu(true)
	await _tester_vraie_carte_de_jeu()

	_nettoyer()
	print("\n=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


# --- Outils -------------------------------------------------------------------

func _verifier(ok: bool, texte: String) -> void:
	print("  [OK] " if ok else "  [ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _nettoyer() -> void:
	for fichier in DirAccess.get_files_at("user://"):
		if fichier.begins_with("test_coffre"):
			DirAccess.remove_absolute("user://" + fichier)


# Les cases du sac, sur la carte ouverte.
func _places() -> int:
	return int(Catalogue.reglages_butin()["cases_sac"])


func _nouveau_coffre() -> Inventaire:
	return Inventaire.new("coffre_personnel_cases")


## « epee, -, potion_vie×20 » : ce qu'il y a dans chaque case.
func _voir(inventaire: Inventaire) -> String:
	return ", ".join(inventaire.cases().map(func(pile: Dictionary) -> String:
		if pile.is_empty():
			return "-"
		return pile["cle"] if pile["quantite"] == 1 else "%s×%d" % [pile["cle"], pile["quantite"]]))


func _totaux(inventaires: Array) -> Dictionary:
	var totaux := {}
	for inventaire: Inventaire in inventaires:
		for pile in inventaire.cases():
			if not pile.is_empty():
				totaux[pile["cle"]] = int(totaux.get(pile["cle"], 0)) + pile["quantite"]
	return totaux


func _lire() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(CHEMIN))


func _ecrire(donnees: Dictionary) -> void:
	FileAccess.open(CHEMIN, FileAccess.WRITE).store_string(JSON.stringify(donnees))


# --- Le modèle ----------------------------------------------------------------

# Le sac d'avant : les objets identiques à la suite, dans l'ordre du dictionnaire.
func _comme_avant(contenu: Dictionary) -> Array:
	var piles: Array = []
	for cle in contenu:
		var pile := maxi(int(Catalogue.obtenir_objet(cle).get("pile_max", 1)), 1)
		var reste: int = contenu[cle]
		while reste > 0:
			piles.append({"cle": cle, "quantite": mini(reste, pile)})
			reste -= pile
	return piles


func _tester_carte_de_jeu() -> void:
	print("\n-- Carte de jeu : le sac d'avant --")
	_verifier(not Catalogue.systeme_actif("ranger_sac"), "le système est éteint")
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	var cles := ["epee", "epee:rare", "casque", POTION, MANA, "buche"]
	var sac := Inventaire.new()
	var differents := 0
	var debordements := 0
	for i in 400:
		var cle: String = cles[rng.randi_range(0, cles.size() - 1)]
		var quantite := rng.randi_range(1, 25 if cle in [POTION, MANA, "buche"] else 2)
		var apres := sac.vers_dictionnaire()
		apres[cle] = int(apres.get(cle, 0)) + quantite
		var tient := _comme_avant(apres).size() <= 24
		var geste := rng.randf()
		if geste < 0.5:
			differents += int(sac.ramasser(cle, quantite) != tient)
		elif geste < 0.6:
			sac.ajouter(cle, quantite)  # de force : le sac peut déborder
		else:
			sac.retirer(cle, mini(quantite, maxi(sac.compter(cle), 1)))
		var attendu := _comme_avant(sac.vers_dictionnaire())
		differents += int(sac.cases() != attendu) + int(sac.places_prises() != attendu.size())
		debordements += int(attendu.size() > 24)
	_verifier(debordements > 10, "le sac a débordé %d fois" % debordements)
	_verifier(differents == 0, "400 gains et pertes : mêmes cases, mêmes refus (%d différences)" % differents)
	sac.vider()
	sac.ajouter("epee")
	sac.ajouter(POTION, 3)
	sac.retirer("epee")
	_verifier(_voir(sac) == "potion_vie×3", "aucun trou : %s" % _voir(sac))
	var joueur := Joueur.new()
	joueur.inventaire.ajouter("epee")
	var auto := Sauvegarde.new()
	auto.chemin = CHEMIN
	auto.sauvegarder(Vector3.ZERO, joueur)
	_verifier(_lire()["partie"].keys() == ["joueur", "position"] and _lire()["compte"] == {},
		"son fichier de sauvegarde n'a rien de nouveau")
	auto.free()
	joueur.free()


func _tester_ranger() -> void:
	print("\n-- Déplacer, échanger, empiler --")
	var sac := Inventaire.new()
	sac.ajouter("epee:rare")
	sac.ajouter(POTION, 25)
	_verifier(_voir(sac) == "epee:rare, potion_vie×20, potion_vie×5", "au départ : %s" % _voir(sac))
	_verifier(sac.deplacer(0, sac, 10) == "" and sac.cases().size() == 11 and sac.cases()[0].is_empty()
		and sac.cases()[10]["cle"] == "epee:rare", "vers une case vide : %s" % _voir(sac))
	sac.ajouter("casque")
	_verifier(sac.cases()[0].get("cle") == "casque" and sac.cases()[10]["cle"] == "epee:rare",
		"un nouvel objet prend le trou, le reste ne bouge pas")
	sac.deplacer(10, sac, 0)
	_verifier(sac.cases()[0]["cle"] == "epee:rare" and sac.cases()[10]["cle"] == "casque", "deux objets s'échangent")
	sac.deplacer(1, sac, 2)
	_verifier(sac.cases()[1]["quantite"] == 5 and sac.cases()[2]["quantite"] == 20,
		"sur une pile incomplète, elle se remplit jusqu'à 20 et le reste ne se perd pas")
	sac.deplacer(1, sac, 2)
	_verifier(sac.cases()[1]["quantite"] == 20 and sac.cases()[2]["quantite"] == 5, "sur une pile pleine, elles s'échangent")
	sac.retirer(POTION, 20)
	sac.deplacer(sac.cases().find({"cle": POTION, "quantite": 5}), sac, 5)
	_verifier(sac.compter(POTION) == 5 and sac.places_prises() == 3, "20 potions bues : une case libérée (%s)" % _voir(sac))
	var avant := _voir(sac)
	for coup in [[0, 0], [0, _places()], [0, -1], [3, 4], [99, 0], [-1, 0]]:
		sac.deplacer(coup[0], sac, coup[1])
	_verifier(_voir(sac) == avant, "hors du sac, sur elle-même ou depuis une case vide : rien ne change")
	sac.charger_dictionnaire(sac.vers_dictionnaire())
	_verifier(_voir(sac) == avant, "relire les données du joueur garde les places")


func _tester_sac_plein() -> void:
	print("\n-- Sac plein --")
	var joueur := Joueur.new()
	var sac := joueur.inventaire
	for i in _places() - 1:
		sac.ajouter("dague")
	sac.ajouter("epee:rare")
	_verifier(sac.places_prises() == _places() and not sac.peut_recevoir("casque") and not sac.ramasser(POTION),
		"%d cases prises : plus rien n'entre" % _places())
	sac.deplacer(_places() - 1, sac, 4)
	_verifier(sac.cases()[4]["cle"] == "epee:rare" and sac.places_prises() == _places(), "on peut encore échanger")
	joueur.personnage.equipement.equiper_objet("arme", "hache")
	_verifier(joueur.equiper("arme", "epee:rare") and sac.places_prises() == _places()
		and sac.cases()[4] == {"cle": "hache", "quantite": 1}, "sac plein, changer d'arme : l'ancienne prend la place")
	sac.ajouter("casque")
	_verifier(sac.cases().size() == _places() + 1, "un objet rendu de force dépasse du sac sans se perdre")
	sac.retirer("dague")
	_verifier(sac.cases().size() == _places() and sac.compter("casque") == 1, "et rentre dès qu'une case se libère")
	sac.vider()
	for i in _places() - 1:
		sac.ajouter("dague")
	sac.ajouter(POTION, 15)
	_verifier(sac.peut_recevoir(POTION, 5) and not sac.peut_recevoir(POTION, 6), "une pile incomplète se remplit encore")
	sac.ajouter("casque")
	_verifier(not sac.peut_recevoir(POTION), "sauf dans un sac qui déborde")
	joueur.free()


func _tester_coffre() -> void:
	print("\n-- Du sac au coffre --")
	var sac := Inventaire.new()
	var coffre := _nouveau_coffre()
	_verifier(coffre.nombre_de_cases() == 100, "100 emplacements")
	sac.ajouter("epee:rare")
	sac.ajouter(POTION, 25)
	_verifier(sac.deplacer(0, coffre, 57) == "" and coffre.cases()[57]["cle"] == "epee:rare"
		and not sac.possede("epee:rare") and coffre.possede("epee:rare"), "glissé dans la case 58 du coffre")
	_verifier(sac.envoyer(1, coffre) == "" and _voir(sac) == "-, -, potion_vie×5"
		and coffre.cases()[0] == {"cle": POTION, "quantite": 20}, "un clic droit envoie toute la pile")
	sac.envoyer(2, coffre)
	_verifier(sac.places_prises() == 0 and coffre.cases()[0] == {"cle": POTION, "quantite": 25},
		"la suivante complète la pile : 99 par case au coffre")
	coffre.envoyer(1, sac)
	coffre.envoyer(0, sac)
	_verifier(sac.compter(POTION) == 25 and _voir(sac) == "potion_vie×20, potion_vie×5",
		"dans l'autre sens, on complète d'abord les piles : %s" % _voir(sac))
	sac.ajouter("casque")
	sac.deplacer(2, coffre, 57)
	_verifier(sac.cases()[2]["cle"] == "epee:rare" and coffre.cases()[57]["cle"] == "casque", "les deux côtés s'échangent")

	for i in 99:
		coffre.ajouter("dague")
	_verifier(coffre.places_prises() == 100 and sac.envoyer(2, coffre) == "Plus de place dans le coffre."
		and sac.possede("epee:rare") and coffre.places_prises() == 100, "coffre plein : l'objet reste dans le sac, et c'est dit")
	coffre.retirer("dague")
	coffre.ajouter(POTION, 96)
	_verifier(sac.envoyer(0, coffre) != "" and sac.compter(POTION) == 22 and coffre.compter(POTION) == 99,
		"presque plein : ce qui rentre part, le reste reste")
	sac.vider()
	for i in _places():
		sac.ajouter("hache")
	var haches := coffre.cases().find({"cle": "dague", "quantite": 1})
	_verifier(coffre.envoyer(haches, sac) == "Ton sac est plein." and coffre.compter("dague") == 98,
		"sac plein : l'objet reste dans le coffre")


func _tester_refus() -> void:
	print("\n-- Objets de quête, objets inconnus --")
	Catalogue._objets[DE_QUETE] = Catalogue.obtenir_objet("buche").merged({"id": DE_QUETE, "type": "quete"}, true)
	var sac := Inventaire.new()
	var coffre := _nouveau_coffre()
	sac.ajouter(DE_QUETE)
	coffre.ajouter("epee")
	coffre.ajouter(INCONNU, 3)
	var refus := [sac.envoyer(0, coffre), sac.deplacer(0, coffre, 5), sac.deplacer(0, coffre, 0), coffre.deplacer(0, sac, 0)]
	_verifier(refus.all(func(r: String) -> bool: return "quête" in r) and sac.possede(DE_QUETE)
		and not coffre.possede(DE_QUETE), "un objet de quête reste dans le sac, même par un échange")
	_verifier(sac.deplacer(0, sac, 3) == "" and sac.cases()[3]["cle"] == DE_QUETE, "il se range quand même dans le sac")
	_verifier(coffre.envoyer(1, sac) != "" and coffre.compter(INCONNU) == 3 and coffre.places_prises() == 2,
		"un objet inconnu du catalogue reste dans le coffre, sur une case")
	_verifier(coffre.deplacer(1, coffre, 30) == "" and coffre.cases()[30] == {"cle": INCONNU, "quantite": 3},
		"et sa clé n'est jamais découpée")
	Catalogue._objets.erase(DE_QUETE)


# Des milliers de gestes au hasard, avec une sauvegarde faite au pire moment :
# pendant que les abonnés sont prévenus.
func _tester_au_hasard() -> void:
	print("\n-- 6000 gestes au hasard --")
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var sac := Inventaire.new()
	var coffre := _nouveau_coffre()
	var attendu := {}
	var fautes := {"compte": 0, "pendant": 0, "dictionnaire": 0, "pile": 0, "zero": 0}
	var controler := func() -> void:
		fautes["pendant"] += int(_totaux([sac, coffre]) != attendu)
	sac.change.connect(controler)
	coffre.change.connect(controler)
	var cles := ["epee", "epee:rare", "casque", POTION, MANA, "buche"]
	for i in 6000:
		var cle: String = cles[rng.randi_range(0, cles.size() - 1)]
		var ici: Inventaire = [sac, coffre][rng.randi_range(0, 1)]
		var la: Inventaire = [sac, coffre][rng.randi_range(0, 1)]
		match rng.randi_range(0, 5):
			0:
				var n := rng.randi_range(1, 30)
				attendu[cle] = int(attendu.get(cle, 0)) + n
				ici.ajouter(cle, n)
			1:
				var n := mini(rng.randi_range(1, 60), ici.compter(cle))
				if n > 0:
					attendu[cle] -= n
					if attendu[cle] == 0:
						attendu.erase(cle)
					ici.retirer(cle, n)
			2, 3:
				ici.deplacer(rng.randi_range(-1, 30), la, rng.randi_range(-1, 101))
			4:
				ici.envoyer(rng.randi_range(-1, 101), la)
			5:
				# Places fausses. Le sac ne lit jamais celles du coffre, aux piles de 99.
				if not (ici == sac and la == coffre):
					ici.ranger_comme(JSON.parse_string(JSON.stringify(la.cases())))
		fautes["compte"] += int(_totaux([sac, coffre]) != attendu)
		for inventaire: Inventaire in [sac, coffre]:
			fautes["dictionnaire"] += int(_totaux([inventaire]) != inventaire.vers_dictionnaire())
			for pile in inventaire.cases():
				if not pile.is_empty():
					fautes["pile"] += int(pile["quantite"] > inventaire.pile_max(pile["cle"]))
					fautes["zero"] += int(pile["quantite"] <= 0)
	_verifier(fautes.values().all(func(n: int) -> bool: return n == 0),
		"rien en double, rien de perdu, aucune pile au-dessus de sa limite %s" % [fautes])


# --- La sauvegarde ------------------------------------------------------------

func _tester_sauvegarde() -> void:
	print("\n-- Sauvegarde et rechargement --")
	var auto := Sauvegarde.new()
	auto.chemin = CHEMIN
	var joueur := Joueur.new()
	joueur.inventaire.ajouter("epee:rare:1:force")
	joueur.inventaire.ajouter(POTION, 25)
	joueur.inventaire.deplacer(0, joueur.inventaire, 23)
	joueur.inventaire.deplacer(2, auto.coffre, 99)
	joueur.inventaire.envoyer(1, auto.coffre)
	joueur.inventaire.ajouter("casque")
	joueur.inventaire.deplacer(0, joueur.inventaire, 12)
	var sac := _voir(joueur.inventaire)
	var coffre := _voir(auto.coffre)
	auto.sauvegarder(Vector3.ZERO, joueur)
	_verifier(_lire()["compte"].has("coffre") and not str(_lire()["partie"]).contains("coffre"),
		"le coffre est dans « compte », le sac dans « partie », même fichier")
	var autre := Sauvegarde.new()
	autre.chemin = CHEMIN
	var relu := Joueur.new()
	_verifier(autre.charger(relu)["reussite"] and _voir(relu.inventaire) == sac and _voir(autre.coffre) == coffre,
		"chacun relu à sa place : %s" % _voir(relu.inventaire))
	autre.sauvegarder(Vector3.ZERO, relu)
	autre.charger(relu)
	_verifier(_voir(relu.inventaire) == sac and _voir(autre.coffre) == coffre, "et encore une fois")
	# Un objet rangé avant les caractéristiques : il reçoit sa tendance sans bouger.
	var ancien := Joueur.new()
	ancien.inventaire.ajouter("epee:rare")
	ancien.inventaire.deplacer(0, ancien.inventaire, 23)
	ancien.inventaire.ajouter("casque")
	auto.coffre.vider()
	auto.coffre.ajouter("epee:rare")
	auto.coffre.deplacer(0, auto.coffre, 99)
	sac = _voir(ancien.inventaire).replace("epee:rare", "epee:rare:1:force")
	coffre = _voir(auto.coffre).replace("epee:rare", "epee:rare:1:force")
	auto.sauvegarder(Vector3.ZERO, ancien)
	_verifier(autre.charger(relu)["reussite"] and _voir(relu.inventaire) == sac and _voir(autre.coffre) == coffre,
		"rangé avant les tendances, relu à la même place avec la sienne : %s" % _voir(relu.inventaire))
	for objet in [auto, autre, joueur, relu, ancien]:
		objet.free()


func _tester_anciennes() -> void:
	print("\n-- Anciennes sauvegardes --")
	var auto := Sauvegarde.new()
	auto.chemin = CHEMIN
	var contenu := {"epee": 1.0, POTION: 25.0}
	for version in [4, 5]:
		var partie := {"position": {"x": 1.0, "y": 0.0, "z": 1.0}, "joueur": {"inventaire": contenu, "pieces": 12.0}}
		_ecrire(partie.merged({"version": 4}) if version == 4 else {"version": 5, "compte": {}, "partie": partie})
		auto.coffre.ajouter("dague")  # celui d'une autre partie
		var joueur := Joueur.new()
		_verifier(auto.charger(joueur)["reussite"] and _voir(joueur.inventaire) == "epee, potion_vie×20, potion_vie×5"
			and joueur.inventaire.pieces == 12 and auto.coffre.cases().is_empty(),
			"version %d sans places ni coffre : sac rangé tout seul, coffre vide" % version)
		joueur.free()
	auto.free()


func _tester_abimees() -> void:
	print("\n-- Valeurs abîmées --")
	var auto := Sauvegarde.new()
	auto.chemin = CHEMIN
	var source := Joueur.new()
	source.inventaire.ajouter("epee")
	source.inventaire.ajouter(POTION, 25)
	auto.coffre.ajouter("casque")
	auto.coffre.ajouter(MANA, 20)
	auto.sauvegarder(Vector3.ZERO, source)
	var saine := _lire()
	var menteuse := [{"cle": "hache", "quantite": 5.0}, {"cle": POTION, "quantite": 9999.0}, "?", null,
		{"cle": 3.0, "quantite": 1.0}, {"cle": POTION, "quantite": -4.0}, {"cle": "epee"}, {}]
	for places in [menteuse, [], "rien"]:
		var donnees := saine.duplicate(true)
		donnees["partie"]["places_sac"] = places
		_ecrire(donnees)
		var joueur := Joueur.new()
		_verifier(auto.charger(joueur)["reussite"]
			and joueur.inventaire.vers_dictionnaire() == {"epee": 1, POTION: 25}
			and _totaux([joueur.inventaire]) == {"epee": 1, POTION: 25},
			"places du sac fausses (%s) : ni gain ni perte" % str(places).left(20))
		joueur.free()
	var abime := saine.duplicate(true)
	abime["compte"]["coffre"][0] = {"cle": "casque", "quantite": "un"}
	_ecrire(abime)
	var relu := Joueur.new()
	var reussi: bool = auto.charger(relu)["reussite"]
	_verifier(reussi and auto.coffre.cases()[1] == {"cle": MANA, "quantite": 20} and _copies() == 1,
		"une case du coffre abîmée : le reste est lu, le fichier d'origine gardé en copie")
	var sans_partie := saine.duplicate(true)
	sans_partie["partie"] = "cassée"
	_ecrire(sans_partie)
	_verifier(not auto.charger(relu)["reussite"] and auto.coffre.compter("casque") == 1,
		"partie illisible : le coffre est quand même relu")
	for objet in [auto, source, relu]:
		objet.free()
	_nettoyer()


func _copies() -> int:
	return _noms_des_copies().size()


func _noms_des_copies() -> Array:
	return Array(DirAccess.get_files_at("user://")).filter(
		func(f: String) -> bool: return f.begins_with(CHEMIN.get_file() + ".abime"))


# Tout ce qu'on peut vraiment posséder, et bien plus : rien ne se perd.
func _tester_quantites_normales() -> void:
	print("\n-- Beaucoup d'objets --")
	var auto := Sauvegarde.new()
	auto.chemin = CHEMIN
	for cas: Array in [[BOIS, 480, 2000], [BOIS, 100000, 100000], [BOIS, Inventaire.QUANTITE_MAX, Inventaire.QUANTITE_MAX],
			["dague", 24, 100], ["dague", 5000, 5000]]:
		var source := Joueur.new()
		source.inventaire.vider()
		source.inventaire.ajouter(cas[0], cas[1])
		source.inventaire.pieces = 2000000000000
		auto.coffre.vider()
		auto.coffre.ajouter(cas[0], cas[2])
		auto.sauvegarder(Vector3.ZERO, source)
		var relu := Joueur.new()
		_verifier(auto.charger(relu)["reussite"] and relu.inventaire.vers_dictionnaire() == {cas[0]: cas[1]}
			and auto.coffre.vers_dictionnaire() == {cas[0]: cas[2]} and relu.inventaire.pieces == 2000000000000
			and _totaux([relu.inventaire]) == {cas[0]: cas[1]} and _totaux([auto.coffre]) == {cas[0]: cas[2]}
			and relu.inventaire.cases().size() <= Inventaire.CASES_MAX and auto.coffre.cases().size() <= Inventaire.CASES_MAX
			and _copies() == 0, "%s ×%d dans le sac, ×%d au coffre, une bourse énorme : tout est là" % cas)
		source.free()
		relu.free()
	auto.free()
	_nettoyer()


# Un fichier abîmé : la quantité est bornée, l'original gardé, la mémoire intacte.
func _tester_quantites_absurdes() -> void:
	print("\n-- Quantités absurdes --")
	var avant := OS.get_static_memory_usage()
	var borne := Inventaire.QUANTITE_MAX
	_auto.chemin = CHEMIN
	_joueur.reinitialiser()
	_joueur.inventaire.ajouter("epee:rare:1:force")
	_auto.coffre.vider()
	_auto.sauvegarder(Vector3.ZERO, _joueur)
	var saine := _lire()
	var lignes: Array[String] = []
	var ecouter := func(ligne: String) -> void: lignes.append(ligne)
	root.get_node("Debug").ligne_notee.connect(ecouter)
	for cas: Array in [["dague", float(1 << 30)], [BOIS, 1e18], ["dague", 1e300]]:
		_nettoyer()
		lignes.clear()
		var donnees := saine.duplicate(true)
		donnees["partie"]["joueur"]["inventaire"][cas[0]] = cas[1]
		donnees["partie"]["au_sol"] = [{"cle": cas[0], "quantite": cas[1], "position": [1.0, 0.0, 1.0]}]
		donnees["compte"]["coffre"] = [{"cle": cas[0], "quantite": cas[1]}, {"cle": "casque", "quantite": 1.0}]
		_ecrire(donnees)
		var original := FileAccess.get_sha256(CHEMIN)
		var titre := "%s ×%s" % [cas[0], String.num_scientific(cas[1])]
		_verifier(_auto.charger(_joueur)["reussite"] and _joueur.inventaire.compter(cas[0]) == borne
			and _auto.coffre.compter(cas[0]) == borne and _auto.au_sol[0]["quantite"] == borne
			and _joueur.inventaire.compter("epee:rare:1:force") == 1 and _auto.coffre.compter("casque") == 1,
			"%s : ramené à %d dans le sac, au coffre et au sol, le reste intact" % [titre, borne])
		_verifier(lignes.filter(func(l: String) -> bool: return l.begins_with("[sauvegarde] quantité absurde : %s" % cas[0])).size() == 3,
			"une ligne chacun : %s" % [lignes.map(func(l: String) -> String: return l.left(90))])
		_verifier(_auto.sauvegarder(Vector3.ZERO, _joueur) and _auto.sauvegarder(Vector3.ZERO, _joueur) and _copies() == 1
			and FileAccess.get_sha256("user://" + _noms_des_copies()[0]) == original
			and FileAccess.get_sha256(CHEMIN) != original, "deux écritures plus tard, l'original est toujours en copie")
		_verifier(_auto.charger(_joueur)["reussite"] and _joueur.inventaire.compter(cas[0]) == borne and _copies() == 1,
			"relu : plus rien d'absurde")
	root.get_node("Debug").ligne_notee.disconnect(ecouter)
	_joueur.inventaire.retirer("dague", borne - 3)
	_verifier(_totaux([_joueur.inventaire]).get("dague") == 3 and _joueur.inventaire.cases().size() < 24,
		"presque tout retiré : il en reste trois")

	# La copie a raté : elle se refait avant d'écraser.
	var copies := _copies()
	_auto._original_a_copier = true
	_verifier(_auto.sauvegarder(Vector3.ZERO, _joueur) and _copies() == copies + 1 and not _auto._original_a_copier,
		"copie manquée : refaite avant la première écriture")

	# Sans passer par une sauvegarde, sur les deux façons de ranger.
	for reglages in ["", "essai"]:
		Catalogue.choisir_reglages(reglages)
		var sac := Inventaire.new()
		sac.ajouter("dague", 1 << 30)
		_verifier(sac.cases().size() <= Inventaire.CASES_MAX + 1 and _totaux([sac]) == {"dague": 1 << 30}
			and not sac.peut_recevoir("epee"), "un milliard de dagues, réglages « %s » : %d cases, aucune perdue" % [
			reglages, sac.cases().size()])
		sac.ajouter("dague")
		_verifier(sac.cases().size() <= Inventaire.CASES_MAX + 1 and sac.compter("dague") == (1 << 30) + 1, "une de plus : pas une case de plus")
	var pris := (OS.get_static_memory_peak_usage() - avant) / 1048576.0
	_verifier(pris < 300.0, "mémoire : %.0f Mo de plus au maximum" % pris)
	_auto.coffre.vider()
	_auto.au_sol = []
	_joueur.reinitialiser()
	_nettoyer()


func _tester_partie_perdue() -> void:
	print("\n-- Partie perdue : il ne reste que le coffre --")
	Catalogue.choisir_reglages("")
	Catalogue.systeme_actif("ranger_sac")  # charge les données avant de les changer
	Catalogue._systemes["tout_perdu_a_la_mort"] = true
	_auto.carte = "jeu"
	_auto.chemin = CHEMIN
	_joueur.reinitialiser()
	_auto.demarrer()
	_joueur.inventaire.ajouter("epee:rare")
	_auto.coffre.ajouter("casque:rare")
	_auto.coffre.deplacer(0, _auto.coffre, 42)
	_auto.sauvegarder(Vector3.ZERO, _joueur)
	_auto.au_sol = [{"cle": "epee", "quantite": 1, "position": [1.0, 0.0, 1.0]}]
	_verifier(_auto.perdre_la_partie(Vector3.UP), "la partie est perdue")
	_verifier(_lire()["compte"]["coffre"].size() == 43 and not FileAccess.get_file_as_string(CHEMIN).contains("epee")
		and not FileAccess.get_file_as_string(CHEMIN + ".precedent").contains("epee"),
		"le fichier garde le compte, et une partie neuve : ni sac, ni objets jetés")
	_joueur.reinitialiser()
	_auto.demarrer()
	_verifier(_auto.actif and _joueur.inventaire.places_prises() == 0
		and _auto.coffre.cases()[42]["cle"] == "casque:rare" and _copies() == 0,
		"relu : sac vide, coffre intact et à sa place, sauvegarde active")
	_auto.sauvegarder(Vector3.ZERO, _joueur)
	_verifier(_lire()["compte"]["coffre"].size() == 43 and _lire().has("partie"), "la partie suivante le garde")
	_auto.fermer_carte()
	_verifier(_auto.coffre.cases().is_empty(), "carte fermée : rien ne passe à l'autre carte")
	Catalogue._systemes["tout_perdu_a_la_mort"] = false
	Catalogue.choisir_reglages("essai")
	_nettoyer()


# --- En jeu -------------------------------------------------------------------

func _ouvrir(carte: Dictionary) -> void:
	change_scene_to_file(carte["scene"])
	await _attendre_la_carte()


func _attendre_la_carte(relire := true) -> void:
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.is_node_ready() and i > 10:
			break
	for ennemi in get_nodes_in_group("ennemis"):
		ennemi.process_mode = Node.PROCESS_MODE_DISABLED
	_scene = current_scene
	_hud = _scene.get_node("Hud")
	_coffre = _scene.get_node_or_null("Essais/CoffrePersonnel")
	_fenetre = _coffre.fenetre if _coffre != null else null
	_auto.chemin = CHEMIN  # en headless, le test lance la sauvegarde lui-même
	if relire:  # sinon main.gd l'a déjà fait : la sauvegarde était active
		_auto.demarrer()
		_auto.suivre(_scene.get_node("Player"))
	await _images()


func _aller(point: Vector3) -> void:
	var corps: CharacterBody3D = _scene.get_node("Player")
	corps.global_position = point
	corps.velocity = Vector3.ZERO
	for i in 5:
		await physics_frame
	await _images()


func _tester_en_jeu() -> void:
	print("\n-- Le sac, à la souris --")
	await _ouvrir(Cartes.CARTES["essai"])
	_joueur.reinitialiser()
	var sac: Inventaire = _joueur.inventaire
	sac.ajouter("epee:rare")
	sac.ajouter(POTION, 25)
	await _touche(KEY_B)
	var grille: Control = _hud.grille_objets
	await _glisser(grille.get_child(0), grille.get_child(9))
	_verifier(sac.cases()[0].is_empty() and grille.get_child(9).cle == "epee:rare" and grille.get_child(0).cle == ""
		and grille.get_child_count() == _places(), "glisser vers une case vide : %s" % _voir(sac))
	var titre: String = _hud.get_node("Racine/PanneauSac/Marge/Contenu/Titre").text
	_verifier(titre == "Sac — 3 / %d" % _places(), "les trous ne comptent pas : « %s »" % titre)
	await _glisser(grille.get_child(9), grille.get_child(1))
	_verifier(grille.get_child(1).cle == "epee:rare" and grille.get_child(9).cle == POTION, "sur un autre objet : échange")
	await _glisser(grille.get_child(9), grille.get_child(2))
	_verifier(sac.cases()[2]["quantite"] == 20 and sac.cases()[9]["quantite"] == 5, "sur la même potion : la pile se remplit")
	await _glisser(grille.get_child(9), _hud.get_node("Racine/PanneauSac/Marge/Contenu/Titre"))
	_verifier(sac.cases()[9]["quantite"] == 5 and is_equal_approx(grille.get_child(9).modulate.a, 1.0),
		"lâché à côté des cases : il revient")
	_verifier(_lire()["partie"]["places_sac"].size() == 10, "chaque rangement est enregistré")
	var places := _voir(sac)
	await _touche(KEY_B)
	await _touche(KEY_B)
	_verifier(_voir(sac) == places and grille.get_child(1).cle == "epee:rare", "fermé puis rouvert : rien n'a bougé")

	_debut_glisser(grille.get_child(9))
	sac.retirer(POTION, 5)
	await _images()
	_fin_glisser(grille.get_child(15))
	await _images()
	_verifier(sac.compter(POTION) == 20 and sac.places_prises() == 2, "bu pendant le glissement : rien n'est créé")

	await _glisser(grille.get_child(2), _hud._barre_objets.get_child(0))
	_verifier(_joueur.barre_objets[0] == POTION and sac.compter(POTION) == 20, "vers la barre d'objets : comme avant")
	await _glisser(_hud._barre_objets.get_child(0), grille.get_child(20))
	_verifier(_joueur.barre_objets[0] == "" and sac.compter(POTION) == 20, "de la barre vers le sac : la case se vide, rien d'autre")
	_verifier(grille.get_child(1).tooltip_text.contains("Clic droit : équiper"), "la bulle est là")
	await _clic(grille.get_child(1), MOUSE_BUTTON_RIGHT)
	_verifier(_joueur.personnage.equipement.obtenir("arme") == "epee:rare" and not sac.possede("epee:rare"), "clic droit : équipée")

	var boutique: CanvasLayer = _scene.get_node("Boutique")
	sac.deplacer(2, sac, 18)
	boutique.ouvrir(_scene.get_node("Pnjs/Gaspard"))
	boutique._vendre(POTION)
	await _images()
	_verifier(sac.compter(POTION) == 19 and sac.pieces > 0 and sac.cases()[18]["quantite"] == 19, "vendre marche toujours")
	boutique.fermer()

	print("\n-- Le coffre, à la souris --")
	var place: Node3D = _scene.get_node("Chateau/Donjon/DonjonOuvert/PlaceCoffrePersonnel")
	_verifier(_coffre != null and _coffre.global_position.distance_to(place.global_position) < 0.1,
		"posé au sol dans le donjon (%s)" % _coffre.global_position)
	_verifier(not FileAccess.get_file_as_string("res://scenes/coffre.tscn").contains(
		_coffre.get_node("Modele").scene_file_path), "pas le modèle des coffres de butin")
	await _touche(KEY_F)
	_verifier(not _fenetre.est_ouverte() and not _coffre.get_node("Invite").visible, "de loin, F ne l'ouvre pas")
	await _aller(_coffre.global_transform * Vector3(0, 0.2, 3.0))
	_verifier(_coffre.get_node("Invite").visible, "à portée : « %s »" % _coffre.get_node("Invite").text)
	await _touche(KEY_B)
	_effacer_messages()
	await _touche(KEY_F)
	_verifier(_fenetre.est_ouverte() and _hud.panneau_ouvert == null, "F l'ouvre, le sac du HUD se ferme")
	_verifier(_messages() == "", "sans dire « Trop loin pour fouiller » (%s)" % _messages())
	var coffre: Inventaire = _auto.coffre
	var gauche: Control = _fenetre.grille_coffre
	var droite: Control = _fenetre.grille_sac
	_verifier(gauche.get_child_count() == 25 and _fenetre.boutons_onglets.size() == 4 and droite.get_child_count() == _places(),
		"quatre onglets de 25 cases et les %d du sac" % _places())
	_tester_place()
	await _image()

	await _glisser(droite.get_child(18), gauche.get_child(22))
	_verifier(coffre.cases()[22] == {"cle": POTION, "quantite": 19} and sac.compter(POTION) == 0, "glissé dans le coffre")
	await _glisser(gauche.get_child(22), gauche.get_child(3))
	_verifier(coffre.cases()[3].get("cle") == POTION, "rangé dans le coffre")
	await _glisser(gauche.get_child(3), _hud._barre_objets.get_child(1))
	_verifier(_joueur.barre_objets[1] == "" and coffre.compter(POTION) == 19, "du coffre vers la barre d'objets : rien")
	await _glisser(gauche.get_child(3), droite.get_child(5))
	_verifier(sac.cases()[5].get("cle") == POTION and coffre.places_prises() == 0, "et dans l'autre sens")
	_verifier(droite.get_child(5).tooltip_text.contains("mettre dans le coffre")
		and not droite.get_child(5).tooltip_text.contains("boire"), "la bulle dit ce que fait le clic droit ici")
	await _clic(droite.get_child(5), MOUSE_BUTTON_RIGHT)
	_verifier(coffre.cases()[0] == {"cle": POTION, "quantite": 19} and sac.compter(POTION) == 0, "clic droit : dans le coffre, pas bue")
	_verifier(_lire()["compte"]["coffre"][0]["quantite"] == 19.0
		and not _lire()["partie"]["joueur"]["inventaire"].has(POTION), "enregistré des deux côtés")
	await _clic(gauche.get_child(0), MOUSE_BUTTON_RIGHT)
	_verifier(sac.compter(POTION) == 19 and coffre.places_prises() == 0 and _fenetre.titre_sac.text == "Sac — 1 / %d" % _places(),
		"clic droit : repris (« %s »)" % _fenetre.titre_sac.text)

	for i in 100:
		coffre.ajouter("dague")
	await _images()
	await _clic(droite.get_child(0), MOUSE_BUTTON_RIGHT)
	_verifier(sac.compter(POTION) == 19 and _fenetre.message.text == "Plus de place dans le coffre.",
		"coffre plein : « %s »" % _fenetre.message.text)
	coffre.vider()
	coffre.ajouter(INCONNU)
	await _images()
	_verifier(gauche.get_child(0).get_child(0).text == INCONNU, "un objet sans icône montre son nom")
	coffre.vider()
	coffre.ajouter("epee")

	print("\n-- Fermer le coffre --")
	_debut_glisser(droite.get_child(0))
	_auto.sauvegarder(Vector3.ZERO, _joueur)
	var fichier := _lire()
	_verifier(fichier["partie"]["joueur"]["inventaire"][POTION] == 19.0 and not str(fichier["compte"]).contains(POTION),
		"jeu fermé au milieu d'un geste : l'objet est encore au départ, une seule fois")
	await _touche(KEY_ESCAPE)
	_verifier(not _fenetre.est_ouverte() and not _scene.get_node("MenuPause").est_ouvert()
		and not root.gui_is_dragging() and sac.compter(POTION) == 19, "Échap le ferme, sans ouvrir le menu ; le geste est annulé")
	_bouton(Vector2(60, 400), false)
	await _touche(KEY_F)
	await _touche(KEY_F)
	_verifier(not _fenetre.est_ouverte(), "F aussi")
	await _touche(KEY_F)
	await _touche(KEY_B)
	_verifier(not _fenetre.est_ouverte() and _hud.panneau_ouvert == _hud.panneau_sac, "ouvrir le sac le ferme")
	await _touche(KEY_B)
	await _touche(KEY_F)
	await _aller(_coffre.global_transform * Vector3(0, 0.2, 9.0))
	_verifier(not _fenetre.est_ouverte(), "s'éloigner aussi")
	await _touche(KEY_ESCAPE)
	_verifier(_scene.get_node("MenuPause").est_ouvert(), "ensuite, Échap ouvre de nouveau le menu")
	_scene.get_node("MenuPause").fermer()


# Ce que butin_joueur.gd affiche en haut de l'écran.
func _messages() -> String:
	return " | ".join(_scene.get_node("ButinJoueur")._messages.get_children().map(
		func(ligne: Label) -> String: return ligne.text))


func _effacer_messages() -> void:
	for ligne in _scene.get_node("ButinJoueur")._messages.get_children():
		ligne.free()


# Dans 1280 x 720, sans rien couvrir de ce qui sert encore, et sans défiler.
func _tester_place() -> void:
	var cadre: Rect2 = _fenetre.panneau.get_global_rect()
	var ecran := root.get_visible_rect()
	var voisins := [_hud._barre_objets, _hud.barre_sorts, _hud.barre_actions, _hud.get_node("Racine/ZoneVitales"),
		_scene.get_node("Minimap/ZoneMinimap")]
	var couverts := voisins.filter(func(c: Control) -> bool: return cadre.intersects(c.get_global_rect()))
	_verifier(ecran.size == Vector2(1280, 720) and ecran.encloses(cadre) and couverts.is_empty(),
		"la fenêtre tient dans %s sans rien couvrir (%s) %s" % [ecran.size, cadre, couverts])
	var visible: Rect2 = _fenetre.grille_coffre.get_parent().get_global_rect()
	_verifier(visible.encloses(_fenetre.grille_coffre.get_child(24).get_global_rect()), "la 25e case de l'onglet se voit sans défiler")


# [param garde] : la règle de la carte d'essai, il se relève avec son sac, et ce qu'il a jeté reste au sol.
# Sinon l'ancienne, allumée exprès : la mort efface la partie, sauf le coffre.
func _tester_mort_en_jeu(garde: bool) -> void:
	print("\n-- Mourir, %s --" % ("la quête à refaire" if garde else "tout perdu"))
	_choisir_la_regle(garde)
	_auto._automatique = true  # la carte relit et écrit sa partie seule, comme en jeu
	_auto._autre_chemin = CHEMIN
	_auto.coffre.vider()
	_auto.coffre.ajouter("epee:rare:1:force")
	_auto.coffre.ajouter(POTION, 7)
	_auto.coffre.deplacer(0, _auto.coffre, 64)
	var attendu := _voir(_auto.coffre)
	_joueur.inventaire.ajouter(CASQUE)
	await _aller(_coffre.global_transform * Vector3(0, 0.2, 3.0))
	await _touche(KEY_F)
	_verifier(_fenetre.est_ouverte(), "le coffre est ouvert")
	await _jeter_une_dague()
	_joueur.personnage.definir_pv(0)
	await _images()
	_verifier(not _fenetre.est_ouverte(), "mort : il se ferme")
	await _revenir_de_la_mort()
	_choisir_la_regle(garde)
	_verifier(_joueur.inventaire.compter(CASQUE) == int(garde) and _voir(_auto.coffre) == attendu,
		"carte rechargée : le sac est %s, le coffre est intact" % ("gardé" if garde else "reparti de zéro"))
	_verifier(_dagues_au_sol() == int(garde), "l'objet jeté %s" % ("est toujours au sol" if garde else "a disparu avec la partie"))

	var morts := 1
	for moment in ["la chute", "le noir", "le noir, carte rechargée"]:
		morts += 1
		var gardes := morts if garde else 0
		_joueur.inventaire.ajouter(CASQUE)
		await _jeter_une_dague(morts if garde else 1)
		_verifier(_lire()["partie"]["joueur"]["inventaire"].has(CASQUE), "la partie en cours est écrite")
		_joueur.personnage.definir_pv(0)
		await _images()
		var retour: Node = _scene.get_node("Player/RetourAuSpawn")
		while moment != "la chute" and is_instance_valid(retour) \
				and (retour._voile == null or retour._voile.color.a < 1.0):
			await process_frame
		while moment == "le noir, carte rechargée" and (is_instance_valid(retour)
				or current_scene == null or not current_scene.is_node_ready()):
			await process_frame
		_auto.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
		var lu := _lire()
		_verifier(int(lu["partie"]["joueur"]["inventaire"].get(CASQUE, 0)) == gardes and lu["compte"]["coffre"].size() == 65
			and lu["partie"].get("au_sol", []).size() == gardes and lu["partie"].has("au_sol") == garde,
			"jeu fermé pendant %s : le coffre est dans le fichier, %s" % [moment, "le sac et les objets jetés aussi" if garde else "pas l'objet jeté"])
		await _images()
		change_scene_to_file(Cartes.ACCUEIL)
		for i in 20:
			await process_frame
		_verifier(_auto.coffre.cases().is_empty(), "sur l'accueil, le coffre n'est plus en mémoire")
		change_scene_to_file(Cartes.CARTES["essai"]["scene"])
		await _attendre_la_carte(false)
		_choisir_la_regle(garde)
		_verifier(_joueur.inventaire.compter(CASQUE) == gardes and _voir(_auto.coffre) == attendu,
			"rouvert : sac %s, coffre intact" % ("gardé, %d casques" % gardes if garde else "neuf"))
		_verifier(_dagues_au_sol() == gardes, "rouvert : %d au sol" % gardes)
	_auto._automatique = false
	_auto._autre_chemin = ""


# Une carte qui change de réglages oublie ce qui est forcé : à redire à chaque ouverture.
func _choisir_la_regle(garde: bool) -> void:
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", not garde)
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", garde)
	_verifier(_auto.tout_perdu() != garde and _auto.quete_refaite() == garde, "la règle est la bonne")


# [param au_sol] : combien il doit y en avoir après celle-ci.
func _jeter_une_dague(au_sol := 1) -> void:
	_joueur.inventaire.ajouter("dague")
	var sol: Node = _scene.get_node("Essais/ObjetsAuSol")
	for i in 120:  # il attend un sol sûr sous le héros
		await physics_frame
		var rang: int = _joueur.inventaire.cases().find_custom(func(c: Dictionary) -> bool: return c.get("cle") == "dague")
		if rang >= 0 and sol.jeter(rang, "dague"):
			break
	_auto.demander_sauvegarde()
	await _images()
	_verifier(_lire()["partie"].get("au_sol", []).size() == au_sol and sol._objets().size() == au_sol, "une dague jetée, au sol et dans le fichier (%d)" % au_sol)


# Celles du fichier, si la carte en montre autant ; -1 sinon.
func _dagues_au_sol() -> int:
	return _auto.au_sol.size() if current_scene.get_node("Essais/ObjetsAuSol")._objets().size() == _auto.au_sol.size() else -1


func _attendre_le_retour() -> void:
	var retour := _scene.get_node("Player/RetourAuSpawn")
	for i in 100000:
		await process_frame
		if not retour.en_cours():
			break
	await _images()


func _revenir_de_la_mort() -> void:
	while get_first_node_in_group("ecran_mort") != null or current_scene == null \
			or not current_scene.is_node_ready() or current_scene.get_node("Player/RetourAuSpawn").en_cours():
		await process_frame
	await _attendre_la_carte(false)


func _tester_vraie_carte_de_jeu() -> void:
	print("\n-- La vraie carte de jeu --")
	_auto.fermer_carte()
	_nettoyer()
	await _ouvrir(Cartes.CARTES["jeu"])
	_verifier(_coffre == null and find_coffres().is_empty(), "aucun coffre personnel")
	var sac: Inventaire = _joueur.inventaire
	sac.vider()
	sac.ajouter("epee")
	sac.ajouter(POTION, 3)
	await _touche(KEY_B)
	var grille: Control = _hud.grille_objets
	await _glisser(grille.get_child(0), grille.get_child(5))
	_verifier(_voir(sac) == "epee, potion_vie×3" and grille.get_child(0).cle == "epee", "le sac ne se range pas à la souris")
	await _clic(grille.get_child(0), MOUSE_BUTTON_RIGHT)
	_verifier(_joueur.personnage.equipement.obtenir("arme") == "epee" and grille.get_child(0).cle == POTION,
		"clic droit : équipée, et la suite avance d'une case")
	_auto.sauvegarder(Vector3.ZERO, _joueur)
	_verifier(_lire()["partie"].keys() == ["joueur", "position"] and _lire()["compte"] == {}, "même fichier de sauvegarde")
	_auto.actif = false


func find_coffres() -> Array:
	return _scene.find_children("CoffrePersonnel*", "", true, false)


# --- La souris et le clavier --------------------------------------------------

func _point(ou) -> Vector2:
	return ou.get_global_rect().get_center() if ou is Control else ou


func _souris(evenement: InputEventMouse, ou: Vector2) -> void:
	evenement.position = ou
	evenement.global_position = ou
	root.push_input(evenement, true)


func _bouton(ou: Vector2, appui: bool, bouton := MOUSE_BUTTON_LEFT) -> void:
	var evenement := InputEventMouseButton.new()
	evenement.button_index = bouton
	evenement.pressed = appui
	_souris(evenement, ou)


func _bouger(ou: Vector2, masque: int) -> void:
	var evenement := InputEventMouseMotion.new()
	evenement.button_mask = masque
	evenement.relative = Vector2(20, 20)
	_souris(evenement, ou)


func _debut_glisser(de: Control) -> void:
	_bouger(_point(de), 0)
	_bouton(_point(de), true)
	_bouger(_point(de) + Vector2(14, -14), MOUSE_BUTTON_MASK_LEFT)


func _fin_glisser(vers) -> void:
	_bouger(_point(vers), MOUSE_BUTTON_MASK_LEFT)
	_bouton(_point(vers), false)


func _glisser(de: Control, vers) -> void:
	_debut_glisser(de)
	_fin_glisser(vers)
	await _images()


func _clic(sur: Control, bouton: MouseButton) -> void:
	var ou := _point(sur)
	_bouger(ou, 0)
	_bouton(ou, true, bouton)
	_bouton(ou, false, bouton)
	await _images()


func _touche(code: Key) -> void:
	for appui in [true, false]:
		var evenement := InputEventKey.new()
		evenement.physical_keycode = code
		evenement.keycode = code
		evenement.pressed = appui
		root.push_input(evenement)
	await _images()


func _images() -> void:
	for i in 4:
		await process_frame


func _image() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--image="):
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(argument.trim_prefix("--image="))
