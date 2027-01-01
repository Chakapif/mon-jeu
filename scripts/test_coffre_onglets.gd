extends SceneTree
## =============================================================================
## test_coffre_onglets.gd — Le coffre personnel en quatre onglets de 25 cases
## =============================================================================
##   godot --headless --path . -s res://scripts/test_coffre_onglets.gd
## Avec une fenêtre : `-- --image-onglets=/a.png --image-nom=/b.png` enregistre les
## onglets pleins, puis un nom en cours d'écriture.
## Une vraie partie d'avant (scripts/parties_d_essai/, écrite par main 779f12996) est
## relue, rangée en onglets, enregistrée et relue, objet par objet.

const Cartes := preload("res://scripts/cartes.gd")
const OngletsCoffre := preload("res://scripts/onglets_coffre.gd")
const PartieDeMain := preload("res://scripts/partie_de_main.gd")
const JoueurNeuf := preload("res://scripts/joueur.gd")
const SauvegardeNeuve := preload("res://scripts/sauvegarde.gd")
const CHEMIN := "user://test_coffre_onglets.json"
const POTION := "potion_vie"
const MANA := "potion_mana"

var _echecs := 0
var _auto: Node
var _joueur: Node
var _scene: Node
var _coffre: Node3D
var _fenetre: CanvasLayer
var _journal: Array[String] = []


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	_auto = root.get_node("Sauvegarde")
	_joueur = root.get_node("Joueur")
	_auto.chemin_carnet = "user://test_coffre_onglets_manches.cfg"
	_nettoyer()
	root.size = Vector2i(1280, 720)
	Catalogue.choisir_reglages("essai")

	_tester_donnees()
	_tester_noms()
	_tester_remise_en_onglets()
	_tester_partie_d_avant("bretteur")
	_tester_partie_d_avant("archer")
	_tester_lue_par_l_ancienne()
	_tester_envoyer()
	_tester_ranger()
	await _tester_en_jeu()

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
		if fichier.begins_with("test_coffre_onglets"):
			DirAccess.remove_absolute("user://" + fichier)


func _voir(inventaire: Inventaire) -> String:
	return ", ".join(inventaire.cases().map(func(pile: Dictionary) -> String:
		if pile.is_empty():
			return "-"
		return pile["cle"] if pile["quantite"] == 1 else "%s×%d" % [pile["cle"], pile["quantite"]]))


func _lire() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(CHEMIN))


## Des objets d'équipement que ce catalogue connaît, de toutes les couleurs.
func _equipements() -> Array[String]:
	var cles: Array[String] = []
	for id in ["epee", "arc", "baton", "hache", "dague", "casque", "cuirasse", "gemme", "bouclier"]:
		for rarete in ["peu_commun", "rare", "epique", "legendaire"]:
			var cle := "%s:%s:1:force" % [id, rarete]
			if not Catalogue.obtenir_objet(cle).is_empty():
				cles.append(cle)
	return cles


# Relit la partie comme demarrer(), dans un jeu qui ne sait plus rien.
func _relire() -> Dictionary:
	_joueur.reinitialiser()
	_auto.coffre.vider()
	_auto.compte = {}
	_auto._vider_la_carte()
	return _auto.charger(_joueur)


# --- Sans la carte ------------------------------------------------------------

func _tester_donnees() -> void:
	print("\n-- Les réglages --")
	_verifier(OngletsCoffre.actif() and OngletsCoffre.nombre() == 4
		and OngletsCoffre.cases_par_onglet(_auto.coffre) == 25 and _auto.coffre.nombre_de_cases() == 100,
		"carte d'essai : 4 onglets de 25 cases, 100 en tout")
	_verifier(_auto.coffre.pile_max(POTION) == 99 and Inventaire.new().pile_max(POTION) == 20
		and _auto.coffre.pile_max("epee") == 1, "au coffre, 99 potions par case ; 20 dans le sac ; une épée seule")
	Catalogue.choisir_reglages("jeu")
	_verifier(not OngletsCoffre.actif() and _auto.coffre.pile_max(POTION) == 20, "carte de jeu : rien ne change")
	Catalogue.choisir_reglages("essai")


func _tester_noms() -> void:
	print("\n-- Les noms --")
	var compte := {}
	_verifier(OngletsCoffre.noms(compte) == ["Onglet 1", "Onglet 2", "Onglet 3", "Onglet 4"], "au départ : Onglet 1 à Onglet 4")
	_verifier(OngletsCoffre.renommer(compte, 1, "  Épées à deux mains  ") == "Épées à deux mains"
		and compte["onglets_coffre"]["noms"][1] == "Épées à deux mains", "accents gardés, espaces du bord ôtés")
	_verifier(OngletsCoffre.renommer(compte, 2, "Çà et là, œufs, ïles, ü").length() == 20, "vingt lettres au plus")
	_verifier(OngletsCoffre.renommer(compte, 3, "Po\ntions\t") == "Potions", "ni retour à la ligne ni tabulation")
	_verifier(OngletsCoffre.renommer(compte, 3, "   ") == "Onglet 4", "vide : le nom de départ")
	for abime in [{"onglets_coffre": "x"}, {"onglets_coffre": {"noms": [3, null]}}, {"onglets_coffre": {"noms": "a"}}]:
		_verifier(OngletsCoffre.noms(abime) == ["Onglet 1", "Onglet 2", "Onglet 3", "Onglet 4"], "abîmé %s : les noms de départ" % [abime])


func _tester_remise_en_onglets() -> void:
	print("\n-- Un coffre d'avant, rangé en onglets --")
	var coffre := Inventaire.new("coffre_personnel_cases")
	var places: Array = []
	for rang in 100:
		places.append({})
	for rang in range(0, 10):
		places[rang] = {"cle": "dague", "quantite": 1}
	for rang in range(50, 70):
		places[rang] = {"cle": POTION, "quantite": 20}
	coffre.charger_cases(places)
	var compte := {}
	_verifier(OngletsCoffre.remettre_en_onglets(compte, coffre) and coffre.compter(POTION) == 400 and coffre.compter("dague") == 10,
		"rien ne se crée ni ne se perd")
	var vu := coffre.cases()
	_verifier(range(10).all(func(r: int) -> bool: return vu[r] == {"cle": "dague", "quantite": 1}), "les 10 premiers restent à leur place")
	_verifier(range(10, 25).all(func(r: int) -> bool: return vu[r] == {"cle": POTION, "quantite": 20})
		and range(25, 30).all(func(r: int) -> bool: return vu[r] == {"cle": POTION, "quantite": 20}) and vu.size() == 30,
		"la suite remplit le premier onglet, puis le deuxième : %d cases" % vu.size())
	_verifier(not OngletsCoffre.remettre_en_onglets(compte, coffre) and coffre.cases() == vu, "une seule fois")

	var plein := Inventaire.new("coffre_personnel_cases")
	for rang in 100:
		plein.ajouter("dague")
	var avant := plein.cases()
	OngletsCoffre.remettre_en_onglets({}, plein)
	_verifier(plein.cases() == avant, "un coffre plein ne bouge pas")


# La partie, telle que la version d'avant l'a écrite, relue par ce jeu-ci.
func _tester_partie_d_avant(nom: String) -> void:
	print("\n-- Une vraie partie d'avant : %s (main %s) --" % [nom, PartieDeMain.VERSION_DE_MAIN])
	var texte := FileAccess.get_file_as_string(PartieDeMain.fichier(nom))
	var de_main: Dictionary = JSON.parse_string(texte)
	var dans_le_fichier: Array = de_main["compte"]["coffre"]
	FileAccess.open(CHEMIN, FileAccess.WRITE).store_string(texte)
	_auto.chemin = CHEMIN
	var lu := _relire()
	var relu: Array[Dictionary] = _auto.coffre.cases()
	var pareils := 0
	for rang in dans_le_fichier.size():
		var pile: Dictionary = dans_le_fichier[rang]
		var la: Dictionary = relu[rang] if rang < relu.size() else {}
		var cle := String(pile.get("cle", ""))
		pareils += int(pile.is_empty() and la.is_empty() or not pile.is_empty()
			and la.get("cle") == _auto.cles_refaites.get(cle, cle) and la.get("quantite") == int(pile["quantite"]))
	_verifier(lu["reussite"] and pareils == dans_le_fichier.size(),
		"relue : les %d cases du fichier, objet par objet, chacune à sa place" % dans_le_fichier.size())
	var quantites: Dictionary = _auto.coffre.vers_dictionnaire()

	_verifier(OngletsCoffre.remettre_en_onglets(_auto.compte, _auto.coffre), "rangée en onglets")
	var apres: Array[Dictionary] = _auto.coffre.cases()
	var restes := 0
	var bouges: Array = []
	var premier_onglet := 0
	for rang in relu.size():
		if relu[rang].is_empty():
			continue
		if rang < 25:
			restes += int(apres[rang] == relu[rang])
			premier_onglet += 1
		else:
			bouges.append(relu[rang])
	var montes := range(apres.size()).filter(func(r: int) -> bool:
		return r < 25 and not apres[r].is_empty() and (r >= relu.size() or relu[r].is_empty()))
	_verifier(restes == premier_onglet, "%d objets des 25 premières cases : tous à la même place" % premier_onglet)
	_verifier(montes.size() == mini(bouges.size(), 25 - premier_onglet)
		and montes.all(func(r: int) -> bool: return apres[r] in bouges),
		"%d au-delà de la 25e case : remontés dans le premier onglet (cases %s)" % [bouges.size(), montes.map(func(r: int) -> int: return r + 1)])
	_verifier(_auto.coffre.vers_dictionnaire() == quantites, "les mêmes objets, autant de chacun")

	_auto.sauvegarder(lu["position"], _joueur)
	var fichier := _lire()
	_verifier(int(fichier["version"]) in [SauvegardeNeuve.VERSION_SAUVEGARDE, SauvegardeNeuve.VERSION_TENDANCES],
		"les onglets ne changent pas le numéro de format (%s)" % fichier["version"])
	_relire()
	_verifier(_auto.coffre.cases() == apres and _auto.coffre.vers_dictionnaire() == quantites
		and OngletsCoffre.noms(_auto.compte)[0] == "Onglet 1", "enregistrée puis relue : tout est là, aux mêmes places")
	_verifier(not OngletsCoffre.remettre_en_onglets(_auto.compte, _auto.coffre) and _auto.coffre.cases() == apres,
		"relue une deuxième fois : plus rien ne bouge")


# Une partie de ce jeu-ci, relue par un jeu qui n'a pas les onglets (système éteint,
# comme sur main : sauvegarde.gd et la lecture du coffre n'ont pas changé).
func _tester_lue_par_l_ancienne() -> void:
	print("\n-- Une partie neuve, relue par la version d'avant --")
	_auto.chemin = CHEMIN
	_relire()
	_auto.coffre.vider()
	_joueur.inventaire.vider()
	_auto.coffre.ajouter(POTION, 99)  # une pile du coffre à onglets
	_auto.coffre.ajouter("epee:rare:1:force")
	_auto.coffre.deplacer(1, _auto.coffre, 87)  # dans le quatrième onglet
	OngletsCoffre.renommer(_auto.compte, 3, "Réserve")
	var voulu: Array[Dictionary] = _auto.coffre.cases()
	_auto.sauvegarder(Vector3.ZERO, _joueur)
	var fichier := _lire()
	_verifier(fichier["compte"]["coffre"].size() <= 100 and fichier["compte"]["coffre"].all(func(p: Dictionary) -> bool:
		return p.is_empty() or p.keys() == ["cle", "quantite"]), "le coffre a la forme d'avant : 100 cases au plus, {cle, quantite}")
	Catalogue._systemes["coffre_onglets"] = false
	_relire()
	_verifier(_auto.coffre.cases() == voulu and _auto.coffre.compter(POTION) == 99,
		"l'ancienne version relit tout, à sa place, la pile de 99 comprise : %s" % _voir(_auto.coffre).left(60))
	_auto.coffre.envoyer(0, _joueur.inventaire)
	_verifier(_joueur.inventaire.compter(POTION) == 99 and _joueur.inventaire.cases().all(
		func(p: Dictionary) -> bool: return p.is_empty() or p["quantite"] <= 20), "elle les reprend : le sac les met par 20")
	_joueur.inventaire.envoyer(0, _auto.coffre)
	_auto.sauvegarder(Vector3.ZERO, _joueur)
	Catalogue._systemes["coffre_onglets"] = true
	_relire()
	_verifier(OngletsCoffre.noms(_auto.compte)[3] == "Réserve" and _auto.coffre.compter(POTION) + _joueur.inventaire.compter(POTION) == 99,
		"enregistrée par elle, relue ici : le nom « Réserve » est encore là, aucune potion perdue")
	_verifier(_auto.coffre.cases()[87].get("cle") == "epee:rare:1:force", "l'épée est encore dans le quatrième onglet")


func _tester_envoyer() -> void:
	print("\n-- Ranger dans un onglet --")
	var sac := Inventaire.new()
	var coffre := Inventaire.new("coffre_personnel_cases")
	sac.ajouter(POTION, 20)
	sac.ajouter("epee:rare:1:force")
	coffre.ajouter(POTION, 90)
	coffre.deplacer(0, coffre, 30)  # 90 potions dans le deuxième onglet
	_verifier(OngletsCoffre.envoyer(sac, 0, coffre, 1, true) == "" and coffre.cases()[30]["quantite"] == 99
		and coffre.cases()[25] == {"cle": POTION, "quantite": 11} and not sac.possede(POTION),
		"deuxième onglet : la pile se complète jusqu'à 99, le reste prend la première case libre de l'onglet")
	_verifier(OngletsCoffre.envoyer(sac, 1, coffre, 2, true) == "" and coffre.cases()[50]["cle"] == "epee:rare:1:force",
		"troisième onglet : la première case libre de l'onglet")
	for i in 25:
		sac.ajouter("dague")
	sac.ajouter("casque:rare:1:force")
	for rang in 25:
		OngletsCoffre.envoyer(sac, rang, coffre, 3, false)
	_verifier(OngletsCoffre.prises(coffre, 3) == 25, "quatrième onglet plein")
	var casque := sac.cases().find_custom(func(p: Dictionary) -> bool: return p.get("cle") == "casque:rare:1:force")
	_verifier(OngletsCoffre.envoyer(sac, casque, coffre, 3, false, "Armes") == "L'onglet « Armes » est plein."
		and sac.possede("casque:rare:1:force"), "glissé sur un onglet plein : c'est dit, l'objet reste dans le sac")
	_verifier(OngletsCoffre.envoyer(sac, casque, coffre, 3, true) == "" and coffre.cases()[0].get("cle") == "casque:rare:1:force",
		"au clic droit, onglet ouvert plein : la première place libre du coffre")
	while coffre.places_prises() < 100:
		coffre.ajouter("dague")
	sac.ajouter("hache:rare:1:force")
	var hache := sac.cases().find_custom(func(p: Dictionary) -> bool: return p.get("cle") == "hache:rare:1:force")
	_verifier(OngletsCoffre.envoyer(sac, hache, coffre, 0, true) == "Plus de place dans le coffre."
		and sac.possede("hache:rare:1:force"), "coffre plein : c'est dit, l'objet reste dans le sac")
	coffre.vider()
	coffre.ajouter(POTION, 99)
	sac.vider()
	sac.ajouter("dague")
	_verifier(coffre.deplacer(0, sac, 5) == "" and sac.cases()[5]["quantite"] == 20 and coffre.compter(POTION) == 79,
		"99 potions glissées dans le sac : 20 y vont, le reste reste au coffre")
	_verifier(coffre.deplacer(0, sac, 0) != "" and coffre.compter(POTION) == 79 and sac.compter("dague") == 1,
		"échangées contre une dague : refusé, rien ne bouge")


func _tester_ranger() -> void:
	print("\n-- Ranger un onglet --")
	var coffre := Inventaire.new("coffre_personnel_cases")
	var places: Array = []
	for rang in 30:
		places.append({})
	var melange := [[0, "gemme:rare:1:force"], [2, "potion_vie", 15], [4, "epee:peu_commun:1:force"], [6, "potion_vie", 30],
		[8, "casque:legendaire:1:force"], [10, "epee:legendaire:1:force"], [12, "potion_mana", 4], [20, "epee:rare:1:force"],
		[24, "potion_vie", 70], [27, "dague"]]
	for chose: Array in melange:
		places[chose[0]] = {"cle": chose[1], "quantite": chose[2] if chose.size() > 2 else 1}
	coffre.charger_cases(places)
	var avant := coffre.vers_dictionnaire()
	_verifier(OngletsCoffre.ranger(coffre, 0) and coffre.vers_dictionnaire() == avant, "rangé, rien de perdu")
	var vu := coffre.cases().map(func(p: Dictionary) -> String: return "%s×%d" % [p["cle"], p["quantite"]] if not p.is_empty() else "-")
	print("    ", ", ".join(vu))
	var epees: Array = vu.filter(func(t: String) -> bool: return t.begins_with("epee"))
	_verifier(vu[0].begins_with("casque:legendaire") and epees == ["epee:legendaire:1:force×1", "epee:rare:1:force×1", "epee:peu_commun:1:force×1"],
		"par emplacement (casque avant arme), puis du plus rare au plus courant")
	_verifier(vu.has("potion_vie×99") and vu.has("potion_vie×16") and vu.count("-") > 0 and vu.find("-") > vu.find("potion_vie×16"),
		"les potions s'empilent (99, puis 16), les objets se suivent sans trou")
	_verifier(coffre.cases()[27] == {"cle": "dague", "quantite": 1}, "le deuxième onglet n'a pas bougé")
	_verifier(not OngletsCoffre.ranger(coffre, 0), "rangé deux fois : rien ne bouge")


# --- En jeu, à la souris et au clavier -----------------------------------------

func _tester_en_jeu() -> void:
	print("\n-- En jeu : la fenêtre --")
	root.get_node("Debug").ligne_notee.connect(func(ligne: String) -> void:
		if ligne.contains("coffre personnel"):
			_journal.append(ligne))
	_auto.chemin = CHEMIN
	_auto.coffre.vider()
	_auto.compte = {}
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.is_node_ready() and i > 10:
			break
	for ennemi in get_nodes_in_group("ennemis"):
		ennemi.process_mode = Node.PROCESS_MODE_DISABLED
	_scene = current_scene
	_coffre = _scene.get_node("Essais/CoffrePersonnel")
	_fenetre = _coffre.fenetre
	_auto.chemin = CHEMIN
	_auto.demarrer()
	_auto.suivre(_scene.get_node("Player"))
	_joueur.reinitialiser()
	_auto.coffre.vider()
	_auto.compte = {}
	await _images()
	var sac: Inventaire = _joueur.inventaire
	var coffre: Inventaire = _auto.coffre
	# Une partie d'avant : un objet au fond du coffre.
	coffre.ajouter("dague")
	coffre.deplacer(0, coffre, 99)
	sac.ajouter("epee:rare:1:force")
	sac.ajouter(POTION, 20)
	sac.ajouter("casque:epique:1:force")
	await _aller(_coffre.global_transform * Vector3(0, 0.2, 3.0))
	await _touche(KEY_F)
	_verifier(_fenetre.est_ouverte(), "F l'ouvre")
	_verifier(coffre.cases()[0] == {"cle": "dague", "quantite": 1} and coffre.places_prises() == 1,
		"la dague de la case 100 est remontée dans le premier onglet")
	var gauche: Control = _fenetre.grille_coffre
	var droite: Control = _fenetre.grille_sac
	var onglets: Array = _fenetre.boutons_onglets
	_verifier(onglets.size() == 4 and onglets.map(func(b: Button) -> String: return b.text) == ["Onglet 1", "Onglet 2", "Onglet 3", "Onglet 4"]
		and gauche.get_child_count() == 25 and onglets[0].button_pressed, "quatre onglets, le premier ouvert, 25 cases")
	_tester_place()

	print("\n-- Changer d'onglet, y glisser, y ranger --")
	await _clic(onglets[1], MOUSE_BUTTON_LEFT)
	_verifier(_fenetre.onglet == 1 and onglets[1].button_pressed and not onglets[0].button_pressed
		and gauche.get_child(0).cle == "", "clic sur « Onglet 2 » : il s'ouvre, vide")
	await _glisser(droite.get_child(0), gauche.get_child(7))
	_verifier(coffre.cases()[32].get("cle") == "epee:rare:1:force" and gauche.get_child(7).cle == "epee:rare:1:force",
		"glissée dans la 8e case de l'onglet 2 : case 33 du coffre")
	await _clic(droite.get_child(1), MOUSE_BUTTON_RIGHT)
	_verifier(coffre.cases()[25] == {"cle": POTION, "quantite": 20} and not sac.possede(POTION),
		"clic droit dans le sac : dans l'onglet ouvert, à sa première place libre")
	await _glisser(droite.get_child(2), onglets[2])
	_verifier(coffre.cases()[50].get("cle") == "casque:epique:1:force" and not sac.possede("casque:epique:1:force")
		and _fenetre.onglet == 1 and _fenetre.nombres_onglets[2].text == "1/25", "glissé sur « Onglet 3 » : il y est (1/25)")
	await _glisser(gauche.get_child(7), onglets[0])
	_verifier(coffre.cases()[1].get("cle") == "epee:rare:1:force" and coffre.cases()[32].is_empty(),
		"d'un onglet à l'autre : l'épée passe dans le premier")
	sac.ajouter(POTION, 20)
	await _images()
	await _clic(droite.get_child(0), MOUSE_BUTTON_RIGHT)
	_verifier(coffre.cases()[25] == {"cle": POTION, "quantite": 40}, "les potions s'empilent dans le coffre (40)")
	# L'onglet 2 plein : le clic droit va à la première place libre.
	var places := coffre.cases()
	while places.size() < 50:
		places.append({})
	for rang in range(26, 50):
		places[rang] = {"cle": "dague", "quantite": 1}
	coffre.charger_cases(places)
	sac.ajouter("hache:rare:1:force")
	await _images()
	await _clic(droite.get_child(0), MOUSE_BUTTON_RIGHT)
	_verifier(coffre.cases()[2].get("cle") == "hache:rare:1:force", "onglet ouvert plein : la première place libre (onglet 1, case 3)")
	sac.ajouter("arc:rare:1:force")
	await _images()
	await _glisser(droite.get_child(0), onglets[1])
	_verifier(sac.possede("arc:rare:1:force") and _fenetre.message.text == "L'onglet « Onglet 2 » est plein.",
		"glissé sur un onglet plein : « %s », l'arc reste dans le sac" % _fenetre.message.text)
	await _clic(onglets[0], MOUSE_BUTTON_LEFT)
	_verifier(_fenetre.onglet == 0, "clic sur « Onglet 1 » : il s'ouvre")
	# Une phrase de l'histoire passe devant le bouton : le clic reste au bouton, et loin de la
	# fenêtre il passe la phrase.
	var phrase: Label = root.get_node("Histoire")._sous_titre
	phrase.text = "Une phrase devant le bouton"
	phrase.visible = true
	await _images()
	var bouton_ici := phrase.get_global_transform().affine_inverse() * _point(_fenetre.bouton_ranger)
	_verifier(Rect2(Vector2.ZERO, phrase.size).has_point(bouton_ici) and not phrase._has_point(bouton_ici), "la phrase passe devant « Ranger » et lui laisse le clic")
	_verifier(phrase._has_point(Vector2(phrase.size.x - 4.0, phrase.size.y / 2.0)) == not _fenetre.panneau.get_global_rect().has_point(
		phrase.get_global_transform() * Vector2(phrase.size.x - 4.0, phrase.size.y / 2.0)), "hors de la fenêtre, elle prend le clic")
	await _clic(_fenetre.bouton_ranger, MOUSE_BUTTON_LEFT)
	var rangees := coffre.cases().slice(0, 3).map(func(p: Dictionary) -> String: return p.get("cle", ""))
	_verifier(rangees[0] in ["epee:rare:1:force", "hache:rare:1:force"] and rangees[1] in ["epee:rare:1:force", "hache:rare:1:force"]
		and rangees[2] == "dague", "« Ranger cet onglet » : les armes rares d'abord, puis la dague %s" % [rangees])
	var gauche_bis: Control = _fenetre.grille_coffre
	await _glisser(gauche_bis.get_child(2), gauche_bis.get_child(12))
	_verifier(coffre.cases()[12] == {"cle": "dague", "quantite": 1} and coffre.cases()[2].is_empty(),
		"glissée d'une case à l'autre du premier onglet")

	await _tester_nommer()
	_tester_journal()
	await _tester_images()
	_fenetre.fermer()
	_auto.actif = false


# Chaque geste a sa ligne au journal, avec ce qu'il a fait.
func _tester_journal() -> void:
	print("\n-- Le journal --")
	for attendu: String in ["rangé en 4 onglets de 25 cases", "ouvert sur onglet 1 « Onglet 1 »", "onglet 2 « Onglet 2 » (0/25) ouvert",
			"déplacé dague, case 3 -> case 13 (onglet 1)", "clic droit, case 2 du sac : potion_vie vers onglet 2", "-> case 26 ×20",
			"glissé sur l'onglet 3, depuis la case 3 du sac : casque:epique:1:force", "glissé sur l'onglet 1, depuis la case 33 du coffre",
			"rien n'a bougé (L'onglet « Onglet 2 » est plein.)", "bouton « Ranger » : onglet 1", "on écrit son nom",
			"nom gardé, « Onglet 1 » -> « Épées zqsd", "nom annulé (Échap ou fermé), il reste « Onglet 2 » (écrit : « Potions »)"]:
		var trouvee := _journal.filter(func(ligne: String) -> bool: return ligne.contains(attendu))
		_verifier(not trouvee.is_empty(), "au journal : « %s »%s" % [attendu, "" if trouvee.is_empty() else " — " + trouvee[0].right(110)])


func _tester_nommer() -> void:
	print("\n-- Nommer un onglet --")
	var onglets: Array = _fenetre.boutons_onglets
	var corps: CharacterBody3D = _scene.get_node("Player")
	await _clic(onglets[0], MOUSE_BUTTON_RIGHT)
	var champ: LineEdit = _fenetre.champ_nom
	_verifier(_fenetre.est_renomme() and champ.visible and champ.has_focus() and not onglets[0].visible
		and champ.text == "Onglet 1", "clic droit sur le nom : on l'écrit")
	_verifier(InputMap.action_get_events("avancer").is_empty() and InputMap.action_get_events("pause").is_empty(),
		"pendant ce temps, les touches du jeu ne répondent plus")
	var ici := corps.global_position
	await _ecrire("Épées zqsd wasd")
	for code in [KEY_W, KEY_A, KEY_S, KEY_D, KEY_SPACE, KEY_UP, KEY_LEFT]:
		_appui(code, true)
	for i in 30:
		await physics_frame
	for code in [KEY_W, KEY_A, KEY_S, KEY_D, KEY_SPACE, KEY_UP, KEY_LEFT]:
		_appui(code, false)
	await _images()
	var bouge := Vector2(corps.global_position.x - ici.x, corps.global_position.z - ici.z).length()
	_verifier(bouge < 0.05, "Z, Q, S, D, W, A, espace, flèches tenus : le héros ne bouge pas (%.3f m)" % bouge)
	_verifier(champ.text.begins_with("Épées zqsd wasd"), "tout est écrit, accents compris : « %s »" % champ.text)
	await _touche(KEY_END)
	await _ecrire("xxxxxxxxxx")
	_verifier(champ.text.length() == 20, "pas plus de vingt lettres (%d)" % champ.text.length())
	await _touche(KEY_ENTER)
	var nom: String = _fenetre.noms()[0]
	_verifier(not _fenetre.est_renomme() and onglets[0].text == nom and nom.begins_with("Épées zqsd")
		and not InputMap.action_get_events("avancer").is_empty(), "Entrée : le nom est gardé (« %s »), les touches reviennent" % nom)
	_verifier(_fenetre.est_ouverte() and not _scene.get_node("MenuPause").est_ouvert(), "la fenêtre reste ouverte")
	_auto.sauvegarder(Vector3.ZERO, _joueur)
	_verifier(_lire()["compte"]["onglets_coffre"]["noms"][0] == nom, "enregistré avec le coffre, dans « compte »")

	await _clic(_fenetre.crayons[1], MOUSE_BUTTON_LEFT)
	_verifier(_fenetre.est_renomme() and champ.has_focus() and champ.text == "Onglet 2", "le crayon aussi")
	await _ecrire("Potions")
	await _touche(KEY_ESCAPE)
	_verifier(not _fenetre.est_renomme() and _fenetre.noms()[1] == "Onglet 2" and _fenetre.est_ouverte()
		and not _scene.get_node("MenuPause").est_ouvert(), "Échap : rien ne change, la fenêtre reste ouverte, pas de menu")
	await _clic(_fenetre.crayons[1], MOUSE_BUTTON_LEFT)
	await _ecrire("Potions")
	await _touche(KEY_ENTER)
	_verifier(_fenetre.noms()[1] == "Potions", "« Potions »")

	print("\n-- Le nom survit à la mort --")
	_auto.sauvegarder(Vector3.ZERO, _joueur)
	var compte_lu: Dictionary = _lire()["compte"]
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", true)  # la règle de Jeanzantest : ici, le pire pour le coffre
	_verifier(_auto.perdre_la_partie(Vector3.ZERO) and not str(_lire()["partie"]).contains("epee:rare"), "mort : partie neuve")
	var relu := _lire()
	_verifier(OngletsCoffre.noms(relu["compte"]) == OngletsCoffre.noms(compte_lu) and relu["compte"]["coffre"] == compte_lu["coffre"],
		"le coffre et ses noms restent : %s" % [OngletsCoffre.noms(relu["compte"])])
	var autre := SauvegardeNeuve.new()
	autre.chemin = CHEMIN
	var neuf := JoueurNeuf.new()
	_verifier(autre.charger(neuf)["reussite"] and OngletsCoffre.noms(autre.compte)[1] == "Potions"
		and autre.coffre.cases() == _auto.coffre.cases(), "relu après la mort : « Potions », le coffre à l'identique")
	autre.free()
	neuf.free()
	await _touche(KEY_ESCAPE)
	_verifier(not _fenetre.est_ouverte(), "ensuite, Échap ferme le coffre")


func _tester_images() -> void:
	var images := Array(OS.get_cmdline_user_args()).filter(func(a: String) -> bool: return a.begins_with("--image"))
	if images.is_empty():
		return
	print("\n-- Les images --")
	var coffre: Inventaire = _auto.coffre
	coffre.vider()
	var cles := _equipements()
	var places: Array = []
	for rang in 100:
		places.append({"cle": cles[rang % cles.size()], "quantite": 1})
	places[3] = {"cle": POTION, "quantite": 99}
	places[9] = {"cle": MANA, "quantite": 42}
	places[17] = {"cle": "buche", "quantite": 20}
	coffre.charger_cases(places)
	for numero in 4:
		OngletsCoffre.renommer(_auto.compte, numero, ["Armes du chevalier", "Potions", "Pour la tour", "Réserve"][numero])
	if not _fenetre.est_ouverte():
		await _aller(_coffre.global_transform * Vector3(0, 0.2, 3.0))
		await _touche(KEY_F)
	_fenetre.choisir_onglet(0)
	await _images()
	await _image("--image-onglets=")
	await _clic(_fenetre.boutons_onglets[3], MOUSE_BUTTON_RIGHT)
	await _ecrire("Pour Noël")
	await _image("--image-nom=")
	await _touche(KEY_ESCAPE)


# Dans 1280 x 720, sans rien couvrir de ce qui sert encore, et sans défiler.
func _tester_place() -> void:
	var hud := _scene.get_node("Hud")
	var cadre: Rect2 = _fenetre.panneau.get_global_rect()
	var ecran := root.get_visible_rect()
	var voisins := [hud._barre_objets, hud.barre_sorts, hud.barre_actions, hud.get_node("Racine/ZoneVitales"),
		_scene.get_node("Minimap/ZoneMinimap")]
	var couverts := voisins.filter(func(c: Control) -> bool: return cadre.intersects(c.get_global_rect()))
	_verifier(ecran.encloses(cadre) and couverts.is_empty(), "la fenêtre tient dans 1280 x 720 sans rien couvrir (%s) %s" % [cadre, couverts])
	var zone: Rect2 = _fenetre.grille_coffre.get_parent().get_global_rect()
	_verifier(zone.encloses(_fenetre.grille_coffre.get_child(24).get_global_rect())
		and _fenetre.boutons_onglets.all(func(b: Button) -> bool: return cadre.encloses(b.get_global_rect())),
		"les 25 cases et les quatre onglets se voient sans défiler")


# --- La souris et le clavier --------------------------------------------------

func _aller(point: Vector3) -> void:
	var corps: CharacterBody3D = _scene.get_node("Player")
	corps.global_position = point
	corps.velocity = Vector3.ZERO
	for i in 5:
		await physics_frame
	await _images()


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


func _glisser(de: Control, vers) -> void:
	_bouger(_point(de), 0)
	_bouton(_point(de), true)
	_bouger(_point(de) + Vector2(14, -14), MOUSE_BUTTON_MASK_LEFT)
	_bouger(_point(vers), MOUSE_BUTTON_MASK_LEFT)
	_bouton(_point(vers), false)
	await _images()


func _clic(sur: Control, bouton: MouseButton) -> void:
	var ou := _point(sur)
	_bouger(ou, 0)
	_bouton(ou, true, bouton)
	_bouton(ou, false, bouton)
	await _images()


func _appui(code: Key, appui: bool, lettre := 0) -> void:
	var evenement := InputEventKey.new()
	evenement.physical_keycode = code
	evenement.keycode = code
	evenement.unicode = lettre
	evenement.pressed = appui
	root.push_input(evenement)


func _touche(code: Key) -> void:
	_appui(code, true)
	_appui(code, false)
	await _images()


# Lettre par lettre, comme un clavier français : la touche et le caractère qu'elle donne.
func _ecrire(texte: String) -> void:
	for lettre in texte:
		var code := OS.find_keycode_from_string(lettre.to_upper())
		if code == KEY_NONE:
			code = KEY_E if lettre.to_lower() in ["é", "è", "ê", "ë"] else KEY_A
		_appui(code, true, lettre.unicode_at(0))
		_appui(code, false, lettre.unicode_at(0))
		await process_frame
	await _images()


func _images() -> void:
	for i in 4:
		await process_frame


func _image(prefixe: String) -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with(prefixe):
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(argument.trim_prefix(prefixe))
