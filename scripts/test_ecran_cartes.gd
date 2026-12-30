extends SceneTree
## =============================================================================
## test_ecran_cartes.gd — Ce qu'on lit sur une carte, et les deux lignes en haut
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_ecran_cartes.gd
## Sur Jeanzantest : la sorte, la couleur et l'état de chaque carte, le bouton
## « D'autres cartes », et la barre des cartes prises. Code de sortie 1 si échec.

const Cartes := preload("res://scripts/cartes.gd")

var _echecs := 0
var _joueur: Node
var _cartes: Ameliorations
var _ecran: Node
var _barre: Control


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _images(nombre: int) -> void:
	for i in nombre:
		await process_frame


func _porter(arme: String, tenue: String) -> void:
	for piece: Array in [["arme", arme], ["torse", tenue]]:
		if piece[1] == "":
			_joueur.desequiper(piece[0])
		else:
			_joueur.inventaire.ajouter(piece[1])
			_joueur.equiper(piece[0], piece[1])


func _neuf(arme := "epee", tenue := "cuirasse") -> void:
	while _ecran.est_ouvert():
		_ecran.refermer()
	_joueur.reinitialiser()
	_porter(arme, tenue)
	await _images(3)


# Ouvre un choix qui montre exactement ces cartes : ["vie:rare", ...]. Il faut une graine
# qui en donnerait autant de chaque sorte, sinon le choix s'adapte.
func _montrer(notes: Array) -> Array:
	_cartes.offrir_choix()
	var choix: Dictionary = _cartes._en_attente[0]
	var voulue: Array = _cartes._forme(_cartes._lire_le_tirage(notes))
	choix["graine"] = range(1, 300).filter(func(graine: int) -> bool:
		return _cartes._forme(_cartes.tirer(3, 1, [], graine)) == voulue).front()
	choix["tirage"] = notes
	await _images(3)
	return _ecran.cartes_affichees()


# Ouvre un choix où cette carte prend la place d'une autre de la même sorte. Renvoie sa
# place, ou -1 si elle ne peut pas sortir avec ce qu'il porte.
func _montrer_parmi_trois(definition: Dictionary) -> int:
	var dort: bool = not _cartes.eveillee(definition)
	for graine in range(1, 60):
		var tirage: Array = _cartes.tirer(3, 1, [], graine)
		var notes: Array = _cartes._ecrire_le_tirage(tirage)
		for i in 3:
			if (tirage[i]["style"] == "") == (definition["style"] == "") and tirage[i]["endormie"] == dort \
					and range(3).all(func(j: int) -> bool: return j == i or tirage[j]["id"] != definition["id"]):
				notes[i] = definition["id"] + ":legendaire"
				await _montrer(notes)
				return i
	return -1


func _cliquer(point: Vector2) -> void:
	for appui: bool in [true, false]:
		var evenement := InputEventMouseButton.new()
		evenement.button_index = MOUSE_BUTTON_LEFT
		evenement.pressed = appui
		evenement.position = point
		evenement.global_position = point
		root.push_input(evenement)
	await _images(2)


func _lancer() -> void:
	_joueur = root.get_node("Joueur")
	_cartes = _joueur.ameliorations
	root.size = Vector2i(1280, 720)
	change_scene_to_file(Cartes.CARTES["jeanzantest"]["scene"])
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.has_node("EcranChoix"):
			break
	await _images(20)
	_ecran = current_scene.get_node("EcranChoix")
	_barre = current_scene.get_node("Hud/Racine/BarreAmeliorations")
	await _ce_qu_on_lit()
	await _rien_ne_deborde()
	await _la_relance()
	await _les_deux_lignes()
	print("\n%s" % ("TOUT EST OK" if _echecs == 0 else "%d ECHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _ce_qu_on_lit() -> void:
	print("\n-- Sur la carte --")
	await _neuf()
	_joueur.personnage.definir_niveau(9)
	_cartes.donner("vie", "rare")
	var lues: Array = await _montrer(["vie:legendaire", "degats_melee:commun", "degats_arc:epique"])
	_verifier(lues.map(func(c: Dictionary) -> String: return c["sorte"]) == ["Personnage", "Chevalier", "Elfe"], "les sortes %s" % [lues.map(func(c: Dictionary) -> String: return c["sorte"])])
	_verifier(lues.map(func(c: Dictionary) -> String: return c["couleur"]) == ["Légendaire", "Commun", "Épique"], "les couleurs, écrites en toutes lettres")
	_verifier(lues[0]["effet"].begins_with("+450 ") and lues[0]["note"] == "Tu as déjà 240 sur 1500", "« %s », « %s »" % [lues[0]["effet"], lues[0]["note"]])
	_verifier(lues[1]["effet"].begins_with("+12 %") and lues[1]["note"] == "" and not lues[1]["endormie"], "une première prise qui marche ne dit rien de plus")
	_verifier(lues[2]["endormie"] and lues[2]["note"] == "Endormie. Se réveille avec : Arc, arbalète", "« %s »" % lues[2]["note"])
	var boutons: Array = _ecran._cartes.get_children()
	_verifier(boutons[2].modulate.a < 0.8 and boutons[0].modulate.a == 1.0, "l'endormie est un peu pâle")
	_verifier(boutons.map(func(b: Button) -> Color: return b.get_theme_stylebox("normal").border_color) == ["legendaire", "commun", "epique"].map(
		func(r: String) -> Color: return Color(Catalogue.obtenir_rarete(r)["couleur"])), "le cadre a la couleur de la carte")
	_ecran.refermer()

	lues = await _montrer(["duree_geant:rare", "degats_brutal:commun", "armure:epique"])
	_verifier(lues[0]["note"] == "Arrive au niveau 10" and not lues[0]["endormie"], "au niveau 9, le Géant : « %s »" % lues[0]["note"])
	_verifier(lues[1]["note"] == "", "le coup brutal, lui, est appris")
	_verifier(lues[2]["note"] == "Tu arrêtes 27 % des coups. Avec elle : 40 %", "l'armure : « %s »" % lues[2]["note"])
	_ecran.refermer()
	await _neuf("epee", "")
	_cartes.donner("degats_melee", "rare")
	lues = await _montrer(["degats_melee:rare", "vitesse:commun", "recharge_charge:rare"])
	_verifier(lues[0]["note"] == "Tu as déjà 19 % sur 70 %", "« %s »" % lues[0]["note"])
	_verifier(root.get_visible_rect().encloses(_ecran._cartes.get_global_rect()) and _ecran._cartes.get_child_count() == 3, "tout tient dans l'écran")
	_ecran.refermer()


# Au plus long : déjà prise une fois, ou endormie.
func _rien_ne_deborde() -> void:
	print("\n-- Le texte tient dans sa carte --")
	var debordent := []
	var vues := {}
	for equipement: Array in [["dague_rouillee", ""], ["epee", "cuirasse"], ["arc", "cape_elfe"], ["baton", "robe_magicien"]]:
		for definition: Dictionary in Catalogue.lister_ameliorations():
			await _neuf(equipement[0], equipement[1])
			_cartes.donner(definition["id"], "epique")
			if _cartes.est_pleine(definition):
				_cartes.reinitialiser()
				_cartes.donner("hauteur_saut")
			var place := await _montrer_parmi_trois(definition)
			if place < 0:
				continue
			vues[definition["id"]] = true
			var carte: Button = _ecran._cartes.get_child(place)
			var contenu: Control = carte.get_child(0)
			if contenu.size.y > carte.size.y or contenu.size.x > carte.size.x:
				debordent.append("%s avec %s : %d de trop" % [definition["id"], equipement[0], contenu.size.y - carte.size.y])
			_ecran.refermer()
			_cartes.oublier_les_choix()
	_verifier(debordent.is_empty() and vues.size() == Catalogue.lister_ameliorations().size(), "%d cartes, quatre équipements %s" % [vues.size(), debordent])
	await _neuf()


func _la_relance() -> void:
	print("\n-- Le bouton « D'autres cartes » --")
	await _neuf()
	_joueur.inventaire.pieces = 1700
	_cartes.offrir_choix()
	await _images(3)
	var bouton: Button = _ecran._relance
	_verifier(bouton.is_visible_in_tree() and bouton.text.begins_with("D'autres cartes : 5 argent") and not bouton.disabled, "« %s »" % bouton.text)
	var avant: Array = _ecran.cartes_affichees().map(func(c: Dictionary) -> String: return c["nom"])
	await _cliquer(bouton.get_global_rect().get_center())
	_verifier(_joueur.inventaire.pieces == 1700, "un clic trop tôt ne prend rien")
	await _images(70)
	await _cliquer(bouton.get_global_rect().get_center())
	await _cliquer(bouton.get_global_rect().get_center())
	var apres: Array = _ecran.cartes_affichees().map(func(c: Dictionary) -> String: return c["nom"])
	_verifier(_joueur.inventaire.pieces == 1200 and apres.all(func(nom: String) -> bool: return not nom in avant) and paused,
		"double clic : une seule relance, 5 argent, trois autres cartes, toujours en pause")
	_verifier(bouton.text.begins_with("D'autres cartes : 10 argent"), "puis « %s »" % bouton.text)
	_ecran.choisir(0)
	_verifier(_ecran.est_ouvert() and _cartes.acquises().is_empty(), "l'attente repart : la carte ne se prend pas aussitôt")
	await _images(70)
	await _cliquer(bouton.get_global_rect().get_center())
	_verifier(_joueur.inventaire.pieces == 200 and bouton.disabled, "20 argent, il en reste 2 : bouton gris")
	await _images(70)
	await _cliquer(bouton.get_global_rect().get_center())
	_verifier(_joueur.inventaire.pieces == 200, "gris, il ne fait rien")
	_ecran.choisir(0)
	_verifier(not _ecran.est_ouvert() and not paused and _cartes.acquises().size() == 1, "une carte prise, le jeu reprend")
	current_scene.get_node("RecompenseQuete").proposer()
	await _images(3)
	_verifier(_ecran.est_ouvert() and not bouton.is_visible_in_tree(), "absent de la question de Luthien")
	await _images(70)
	_ecran.choisir(0)
	await _images(2)


func _cases(ligne: int) -> Array:
	return _barre.cases(ligne)


func _les_deux_lignes() -> void:
	print("\n-- Les deux lignes --")
	await _neuf()
	_verifier(not _barre.visible or _barre.size.y < 2.0, "aucune carte : rien à l'écran")
	for prise: Array in [["degats_arc", "epique"], ["vie", "commun"], ["degats_melee", "rare"], ["vie", "legendaire"], ["armure", "commun"]]:
		_cartes.donner(prise[0], prise[1])
	await _images(3)
	_verifier(_cases(0).map(func(c: Control) -> String: return c.name) == ["vie", "armure"], "Personnage : vie, armure")
	_verifier(_cases(1).map(func(c: Control) -> String: return c.name) == ["degats_melee", "degats_arc"], "Classe : celle qui marche, puis l'endormie")
	_verifier(_cases(1)[1].modulate.a < 0.5 and _cases(1)[0].modulate.a == 1.0, "l'endormie est pâle")
	var bulle: String = _cases(0)[0].tooltip_text
	_verifier(bulle.contains("+600 points de vie") and bulle.contains("1500 au plus") and bulle.contains("1 commun, 1 légendaire"), "info-bulle : « %s »" % bulle.replace("\n", " / "))
	_verifier(_cases(0)[0].find_children("*", "Label", true, false).any(func(l: Label) -> bool: return l.text == "×2"), "×2 sur la carte de vie")
	_porter("arc", "cape_elfe")
	await _images(3)
	_verifier(_cases(1).map(func(c: Control) -> String: return c.name) == ["degats_arc", "degats_melee"], "la tenue changée, l'ordre suit")
	for i in 5:
		_cartes.donner("vitesse", "legendaire")
	await _images(3)
	var pleine: Control = _cases(0).filter(func(c: Control) -> bool: return c.name == "vitesse")[0]
	_verifier(pleine.tooltip_text.contains("Au plus haut"), "pleine : « %s »" % pleine.tooltip_text.replace("\n", " / "))

	# Toutes les cartes du jeu à la fois, plusieurs fois chacune.
	for tour in 3:
		for carte: Dictionary in Catalogue.lister_ameliorations():
			_cartes.donner(carte["id"], ["commun", "rare", "legendaire"][tour])
	await _images(5)
	var place := _barre.get_global_rect()
	_verifier(_cartes.prises().size() >= 40 and place.size.x <= 356.0 and place.size.y <= 165.0, "%d cartes prises : %d × %d pixels" % [
		_cartes.prises().size(), place.size.x, place.size.y])
	var suivi: Control = current_scene.get_node("SuiviQuetes").panneau
	_verifier(suivi.get_global_rect().position.y >= place.end.y, "le suivi de quête passe dessous")
	_verifier(_barre.toutes_les_cases().all(func(c: Control) -> bool: return place.grow(1.0).encloses(c.get_global_rect())), "aucune case ne dépasse")
