extends "res://scripts/test_sac_et_coffre.gd"
## =============================================================================
## test_cadeaux_de_depart.gd — L'arc, l'arbalète, la hache de bûcheron et la
## pioche, donnés une seule fois par partie
## =============================================================================
##   godot --headless --path . -s res://scripts/test_cadeaux_de_depart.gd
## Chaque cas ferme le jeu et le rouvre : tout repasse par le fichier.

const HACHE := "hache_bucheron"
const PIOCHE := "pioche"
const CADEAUX := ["arbalete", "arc", HACHE, PIOCHE]
const UN_DE_CHAQUE := {"arbalete": 1, "arc": 1, HACHE: 1, PIOCHE: 1}
const AUCUN := {"arbalete": 0, "arc": 0, HACHE: 0, PIOCHE: 0}
## Gaspard refuse les outils : eux restent au sac.
const SEULS_LES_OUTILS := {"arbalete": 0, "arc": 0, HACHE: 1, PIOCHE: 1}


func _lancer() -> void:
	_auto = root.get_node("Sauvegarde")
	_joueur = root.get_node("Joueur")
	_auto.chemin_carnet = "user://test_coffre_manches.cfg"
	_auto.chemin = CHEMIN
	_nettoyer()
	root.size = Vector2i(1280, 720)
	Catalogue.choisir_reglages("essai")

	await _tester_nouvelle_partie()
	await _tester_au_coffre()
	await _tester_au_sol()
	await _tester_partis()
	await _tester_porte()
	await _tester_sac_rempli()
	await _tester_apres_la_mort()
	await _tester_ancienne_sauvegarde()
	_tester_note_gardee()
	await _tester_gaspard()
	await _tester_bois_eteint()
	await _tester_rien_ne_s_efface()

	_nettoyer()
	print("\n=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


# --- Outils -------------------------------------------------------------------

## Ferme le jeu et le rouvre sur [param partie] (le contenu du fichier), sur la
## partie en cours si elle est vide.
func _rouvrir(partie := {}, carte := "essai") -> void:
	if partie.is_empty():
		_auto.sauvegarder(_scene.get_node("Player").global_position, _joueur)
	else:
		_ecrire(partie)
	Catalogue.choisir_reglages(Cartes.CARTES[carte]["reglages"])
	_joueur.reinitialiser()
	_auto.demarrer()
	change_scene_to_file(Cartes.CARTES[carte]["scene"])
	await process_frame
	await _attendre_la_carte(false)


## Le nom qu'un objet d'une partie d'avant prend ici : avec les caractéristiques, il a une
## tendance, celle de l'arme tenue (une épée : la force). Ailleurs, il ne change pas.
func _ici(cle: String) -> String:
	return load("res://scripts/butin.gd").avec_tendance(cle, "force") if Catalogue.systeme_actif("caracteristiques") else cle


func _nouvelle_partie() -> void:
	_nettoyer()
	await _rouvrir({"version": 5, "compte": {}})


## Une sauvegarde d'avant cette correction : rien n'y dit ce qui a été donné.
func _ancienne(sac: Dictionary, equipement := {}, coffre := [], au_sol := []) -> Dictionary:
	return {"version": 5, "compte": {"coffre": coffre}, "partie": {
		"position": {"x": 0.0, "y": 1.0, "z": 0.0}, "au_sol": au_sol,
		"joueur": {"inventaire": sac, "personnage": {"equipement": equipement}}}}


func _fiche_au_sol(cle: String, rang: int) -> Dictionary:
	return {"cle": cle, "quantite": 1, "position": [2.0 + rang, 1.0, 0.0]}


## Combien de chaque cadeau, partout, quelle que soit la rareté ou le niveau.
func _partout() -> Dictionary:
	var cles: Array = _joueur.personnage.equipement.vers_dictionnaire().values()
	for inventaire: Inventaire in [_joueur.inventaire, _auto.coffre]:
		cles.append_array(inventaire.cases().filter(func(p: Dictionary) -> bool: return not p.is_empty()) \
			.map(func(p: Dictionary) -> String: return p["cle"]))
	cles.append_array(_auto.au_sol.map(func(f: Dictionary) -> String: return f["cle"]))
	var nombres := {}
	for id: String in CADEAUX:
		nombres[id] = cles.filter(func(c: String) -> bool: return c.get_slice(":", 0) == id).size()
	return nombres


func _dans_le_sac() -> Dictionary:
	var nombres := {}
	for id: String in CADEAUX:
		nombres[id] = _joueur.inventaire.compter(id)
	return nombres


func _attendu(voulu: Dictionary, texte: String) -> void:
	var vu := _partout()
	_verifier(vu == voulu, texte + ("" if vu == voulu else " (vu : %s)" % vu))


func _rang(id: String) -> int:
	for rang in _joueur.inventaire.cases().size():
		if _joueur.inventaire.cases()[rang].get("cle") == id:
			return rang
	return -1


# --- Les cas ------------------------------------------------------------------

func _tester_nouvelle_partie() -> void:
	print("\n-- Nouvelle partie --")
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	await _attendre_la_carte()
	await _nouvelle_partie()
	_verifier(_dans_le_sac() == UN_DE_CHAQUE, "arbalète, arc, hache et pioche dans le sac")
	await _rouvrir()
	_attendu(UN_DE_CHAQUE, "relancé : toujours un seul de chaque")


func _tester_au_coffre() -> void:
	print("\n-- Rangés au coffre --")
	for id: String in CADEAUX:
		_joueur.inventaire.retirer(id)
		_auto.coffre.ajouter(id)
	await _rouvrir()
	_attendu(UN_DE_CHAQUE, "rangés au coffre : ils n'y sont qu'une fois")
	_verifier(_dans_le_sac() == AUCUN, "et le sac ne les a plus")


func _tester_au_sol() -> void:
	print("\n-- Jetés au sol --")
	await _nouvelle_partie()
	for i in 40:  # le héros touche terre
		await physics_frame
	var sol: Node = _scene.get_node("Essais/ObjetsAuSol")
	for id: String in CADEAUX:
		_verifier(sol.jeter(_rang(id), id), "jeté : " + id)
	await _rouvrir()
	_attendu(UN_DE_CHAQUE, "jetés : ils ne sont qu'au sol")
	_verifier(_auto.au_sol.size() == CADEAUX.size() and _dans_le_sac() == AUCUN, "et le sac ne les a plus")


func _tester_partis() -> void:
	print("\n-- Vendus, perdus --")
	await _nouvelle_partie()
	var marchand: Marchand = _joueur.marchand
	_verifier(marchand.vendre("arc", _joueur.inventaire) == "" and marchand.vendre("arbalete", _joueur.inventaire) == "",
		"arc et arbalète vendus à Gaspard")
	for outil in [HACHE, PIOCHE]:
		_verifier(marchand.vendre(outil, _joueur.inventaire) != "", "%s : il la refuse, elle ne se vend pas" % outil)
	await _rouvrir()
	_attendu(SEULS_LES_OUTILS, "vendus : ils ne reviennent pas")
	await _nouvelle_partie()
	_joueur.perdre_l_equipement()
	await _rouvrir()
	_attendu(SEULS_LES_OUTILS, "équipement perdu, partie gardée : ils ne reviennent pas")


func _tester_porte() -> void:
	print("\n-- Porté --")
	await _nouvelle_partie()
	_verifier(_joueur.equiper("arme", "arc"), "l'arc est en main")
	await _rouvrir()
	_attendu(UN_DE_CHAQUE, "porté : un seul arc")


func _tester_sac_rempli() -> void:
	print("\n-- Pas de place --")
	await _rouvrir(_ancienne({"epee": _places()}))
	_attendu(AUCUN, "sac plein : rien n'entre")
	_joueur.inventaire.retirer("epee", _places())
	await _rouvrir()
	_attendu(UN_DE_CHAQUE, "de la place : ils arrivent, une fois")
	await _rouvrir()
	_attendu(UN_DE_CHAQUE, "puis plus")


func _tester_apres_la_mort() -> void:
	print("\n-- La mort a tout effacé --")
	var garde := [{"cle": "arc", "quantite": 1}, {"cle": HACHE, "quantite": 1}]
	# Les deux façons d'effacer la partie : le compte seul, ou une partie neuve (#256).
	var neuf: Node = Joueur.new()
	var fichiers := {
		"compte seul": {"version": 5, "compte": {"coffre": garde}},
		"partie neuve": {"version": 5, "compte": {"coffre": garde}, "partie": {
			"position": {"x": 0.0, "y": 1.0, "z": 0.0}, "joueur": neuf.vers_dictionnaire()}},
	}
	neuf.free()
	for nom: String in fichiers:
		await _rouvrir(fichiers[nom])
		_verifier(_dans_le_sac() == UN_DE_CHAQUE and _auto.coffre.compter("arc") == 1,
			"%s : donnés une fois, le coffre garde les siens" % nom)
		await _rouvrir()
		_verifier(_dans_le_sac() == UN_DE_CHAQUE and _auto.coffre.compter("arc") == 1, nom + " : et une seule")
	_joueur.reinitialiser()  # F1, « Tout remettre à zéro »
	_auto.coffre.vider()
	await _rouvrir()
	_attendu(UN_DE_CHAQUE, "remis à zéro (F1) : donnés une fois")


func _tester_ancienne_sauvegarde() -> void:
	print("\n-- Une sauvegarde d'avant --")
	var piles := CADEAUX.map(func(id: String) -> Dictionary: return {"cle": id, "quantite": 1})
	var au_sol := range(CADEAUX.size()).map(func(i: int) -> Dictionary: return _fiche_au_sol(CADEAUX[i], i))
	await _rouvrir(_ancienne(UN_DE_CHAQUE))
	_attendu(UN_DE_CHAQUE, "dans le sac : rien de plus")
	await _rouvrir(_ancienne({}, {}, piles))
	_attendu(UN_DE_CHAQUE, "au coffre : rien de plus")
	await _rouvrir(_ancienne({}, {}, [], au_sol))
	_attendu(UN_DE_CHAQUE, "au sol : rien de plus")
	await _rouvrir(_ancienne({}, {"arme": "arc"}))
	_attendu(UN_DE_CHAQUE, "arc porté : le reste, nulle part, est donné")
	await _rouvrir(_ancienne({}, {}, [{"cle": "arc:rare:25", "quantite": 1}], [_fiche_au_sol("arbalete:epique", 0)]))
	_attendu(UN_DE_CHAQUE, "un arc rare de niveau 25 au coffre, une arbalète épique au sol : ils comptent")
	_joueur.marchand.vendre("arbalete", _joueur.inventaire)
	_auto.coffre.vider()
	_auto.au_sol.clear()
	await _rouvrir()
	_attendu(SEULS_LES_OUTILS, "la note est prise : ce qui part ensuite ne revient pas")
	var abimee := _ancienne({}, {}, piles)
	abimee["partie"]["joueur"]["cadeaux"] = 3
	await _rouvrir(abimee)
	_attendu(UN_DE_CHAQUE, "note illisible : comme une sauvegarde d'avant")


func _tester_note_gardee() -> void:
	print("\n-- La note --")
	for note in [null, [], ["arc"]]:
		_joueur.cadeaux = note
		_joueur.relire_donnees()  # F1 change un réglage
		_verifier(_joueur.cadeaux == note, "relire les données la garde : %s" % str(note))
	_joueur.reinitialiser()
	_verifier(_joueur.cadeaux == [], "un joueur neuf n'a rien reçu")


func _tester_gaspard() -> void:
	print("\n-- Gaspard vend une hache et une pioche --")
	await _nouvelle_partie()
	var marchand: Marchand = _joueur.marchand
	var sac: Inventaire = _joueur.inventaire
	var hasard := RandomNumberGenerator.new()
	marchand.renouveler_si_besoin(_joueur.quetes, hasard)
	sac.gagner_pieces(1000)
	for outil: String in [HACHE, PIOCHE]:
		sac.retirer(outil)
		_verifier(marchand.acheter(outil, sac) == "" and sac.compter(outil) == 1, outil + " : rachetée")
		_verifier(sac.pieces >= 900, "pour presque rien : %d cuivre" % Marchand.prix_achat(outil))
		_verifier(marchand.stock[outil] == 0, "épuisée")
		marchand.renouveler_si_besoin(_joueur.quetes, hasard)
		_verifier(marchand.stock[outil] == 1, "de retour à la visite suivante, sans quête rendue")
	marchand.stock = {"epee": 2}
	marchand.renouveler_si_besoin(_joueur.quetes, hasard)
	_verifier(marchand.stock["epee"] == 2 and [HACHE, PIOCHE, "longue_vue_commune"].all(func(cle: String) -> bool: return marchand.stock.get(cle, 0) == 1), "le stock d'une ancienne sauvegarde les reçoit aussi")


func _tester_bois_eteint() -> void:
	print("\n-- La carte de jeu --")
	await _rouvrir(_ancienne({"epee": 1, HACHE: 1, PIOCHE: 1}), "jeu")
	_attendu(SEULS_LES_OUTILS, "rien n'est donné, la hache et la pioche déjà possédées restent au sac")
	var marchand: Marchand = _joueur.marchand
	marchand.renouveler_si_besoin(_joueur.quetes, RandomNumberGenerator.new())
	_verifier(not marchand.stock.has(HACHE) and not marchand.stock.has(PIOCHE), "Gaspard n'en vend pas")
	_auto.sauvegarder(Vector3.ZERO, _joueur)
	_verifier(_lire()["partie"]["joueur"].get("cadeaux") == ["longue_vue"], "l'ancienne sauvegarde ne note que la longue-vue, donnée aussi ici")
	await _rouvrir({}, "jeu")
	await _rouvrir()
	_attendu(UN_DE_CHAQUE, "les systèmes rallumés : la même hache et la même pioche")
	_auto.actif = false


# Tout ce qui existe, partout où ça se range, ouvert là où presque tout est éteint.
func _tester_rien_ne_s_efface() -> void:
	print("\n-- Un système éteint n'efface rien --")
	Catalogue.choisir_reglages(Cartes.CARTES["essai"]["reglages"])
	var sac := {}
	for objet: Dictionary in Catalogue.filtrer_objets(func(o: Dictionary) -> bool: return o["type"] != "monnaie"):
		sac[objet["id"]] = 2.0
	for qualite: String in ["cuivre", "fer", "or", "cristal"]:
		sac[HACHE + ":" + qualite] = 1.0
		sac[PIOCHE + ":" + qualite] = 1.0
	var porte := {}
	for emplacement: Dictionary in Catalogue.lister_emplacements():
		var va: Array = Catalogue.filtrer_objets(func(o: Dictionary) -> bool: return o["emplacement"] == emplacement["accepte"] and o["type"] != "outil")
		if not va.is_empty():
			porte[emplacement["id"]] = "%s:rare:20:force" % va[0]["id"]
	var partie := _ancienne(sac, porte, [{"cle": HACHE, "quantite": 1.0}, {"cle": "longue_vue", "quantite": 1.0}],
		[_fiche_au_sol(PIOCHE, 0), _fiche_au_sol(HACHE + ":or", 1)])
	partie["partie"]["joueur"]["cadeaux"] = CADEAUX + ["longue_vue"]
	partie["partie"]["joueur"]["proteges"] = [HACHE, PIOCHE + ":fer"]
	partie["partie"]["joueur"]["marchand"] = {"rachats": [{"cle": "arc", "quantite": 1.0, "prix": 3.0}]}
	# Un sol à sa vraie hauteur : ailleurs, place_de_maison.gd le remettrait en place, sans rien perdre.
	partie["compte"]["maison"] = [{"piece": "sol", "place": [2.0, 4.0, 0.0], "tour": 1.0, "y": 0.3, "bas": -0.3}]
	partie = JSON.parse_string(JSON.stringify(partie))  # tout nombre à virgule, comme relu
	await _rouvrir(partie, "jeu")
	var eteints: Array = Catalogue.lister_systemes().filter(
		func(nom: String) -> bool: return not Catalogue.systeme_actif(nom))
	_verifier(["bois", "pierre", "outils_qualite", "construction", "equipement_16"].all(
		func(nom: String) -> bool: return nom in eteints), "%d systèmes éteints" % eteints.size())
	_verifier(_ecarts(partie) == [], "écrit par la carte de jeu : %d sortes d'objets, rien ne manque" % sac.size())
	await _rouvrir()
	_auto.sauvegarder(Vector3.ZERO, _joueur)
	# Plus d'objets que de cases : ce qui dépasse est passé au coffre.
	_verifier(_ecarts(partie, ["inventaire", "coffre"]) == [] and _sac_et_coffre(_lire()) == _sac_et_coffre(partie), "relu sur la carte d'essai : tout est revenu")
	_auto.actif = false


func _sac_et_coffre(partie: Dictionary) -> Dictionary:
	var totaux: Dictionary = partie["partie"]["joueur"]["inventaire"].duplicate()
	for pile: Dictionary in partie["compte"]["coffre"]:
		if not pile.is_empty():
			totaux[pile["cle"]] = totaux.get(pile["cle"], 0.0) + pile["quantite"]
	return totaux


# Ce qui diffère entre [param voulue] et la partie écrite maintenant, sauf [param sans].
func _ecarts(voulue: Dictionary, sans := []) -> Array:
	_auto.sauvegarder(Vector3.ZERO, _joueur)
	var vue := _lire()
	var ecarts := []
	for chemin: Array in [["partie", "joueur", "inventaire"], ["partie", "joueur", "personnage", "equipement"],
			["partie", "joueur", "proteges"], ["partie", "au_sol"], ["compte", "coffre"], ["compte", "maison"]]:
		var voulu = voulue
		var vu = vue
		for cle: String in chemin:
			voulu = voulu[cle]
			vu = vu.get(cle, {})
		if chemin[-1] == "au_sol":  # posés par terre en s'affichant : la hauteur change
			var sans_place := func(f: Dictionary) -> Array: return [f["cle"], f["quantite"]]
			voulu = voulu.map(sans_place)
			vu = vu.map(sans_place)
		if voulu != vu and not chemin[-1] in sans:
			ecarts.append(chemin)
			print("        %s : %s au lieu de %s" % [chemin, vu, voulu])
	if vue["partie"]["joueur"]["marchand"]["rachats"].size() != 1:
		ecarts.append("rachats")
	return ecarts
