extends SceneTree
## Tests headless du butin :
##   godot --headless --path . --script res://scripts/test_butin.gd

const Butin := preload("res://scripts/butin.gd")
const Joueur := preload("res://scripts/joueur.gd")
const AffichageMonnaie := preload("res://scripts/affichage_monnaie.gd")

var _nb := 0
var _echecs := 0


func _initialize() -> void:
	_lancer()


func _lancer() -> void:
	await process_frame
	_tester_base()
	await _tester_parcours()
	print("\nBilan : %d / %d tests réussis" % [_nb - _echecs, _nb])
	quit(1 if _echecs > 0 else 0)


func _verifier(condition: bool, intitule: String) -> void:
	_nb += 1
	if not condition:
		_echecs += 1
	print(("[OK]    " if condition else "[ECHEC] ") + intitule)


func _images(n: int) -> void:
	for i in n:
		await physics_frame
	await process_frame


func _ouvrir_scene() -> Node:
	var scene: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(scene)
	current_scene = scene
	await _images(5)
	return scene


# [param tenu] : des images passent pendant l'appui, comme en jeu. Sinon le programme
# est bloqué : c'est une image figée, donc un clic bref (appui.gd).
func _clic_droit(butin: Node, point: Vector2, duree_ms := 0, glissement := Vector2.ZERO, tenu := false) -> void:
	for appui in [true, false]:
		var clic := InputEventMouseButton.new()
		clic.button_index = MOUSE_BUTTON_RIGHT
		clic.pressed = appui
		# Caméra capturée : au relâché, la position est le centre de l'écran.
		clic.position = point if appui else point + glissement
		butin._unhandled_input(clic)
		if appui and tenu:
			await create_timer(duree_ms / 1000.0).timeout
		elif appui and duree_ms > 0:
			OS.delay_msec(duree_ms)


func _touche_f(butin: Node) -> void:
	var touche := InputEventKey.new()
	touche.physical_keycode = KEY_F
	touche.pressed = true
	butin._unhandled_input(touche)


# Les cas relevés dans le journal d'une partie : distances, tas, clic à côté.
func _tester_fouille(scene: Node) -> void:
	print("\n-- Fouille facile --")
	var joueur: Node = root.get_node("Joueur")
	var moi: Node3D = scene.get_node("Player")
	var butin: Node = scene.get_node("ButinJoueur")
	var sac: Inventaire = joueur.inventaire
	var corps: Array = scene.get_node("Ennemis").get_children()
	for c in corps:
		c.subir_degats(100000)
	await _images(2)
	var placer := func(i: int, distance: float) -> void:
		corps[i].global_position = moi.global_position + Vector3(distance, 0, 0)
		corps[i].butin = {"id": "piece", "rarete": "commun", "quantite": 10}
	var ecarter := func() -> void:
		for c in corps:
			c.global_position = moi.global_position + Vector3(40, 0, 0)

	for cas in [[1.0, true], [3.0, true], [5.0, true], [7.0, false]]:
		ecarter.call()
		placer.call(0, cas[0])
		await _images(7)  # les corps à portée sont regardés dix fois par seconde
		var invite: Label3D = corps[0].get_node_or_null("SigneButin/Invite")
		var vu: bool = invite != null and invite.visible
		var avant: int = sac.pieces
		_touche_f(butin)
		_verifier((sac.pieces == avant + 10) == cas[1] and (invite == null or vu == cas[1]),
			"F à %d m : %s" % [cas[0], "pris" if cas[1] else "trop loin"])
		if not corps[0].butin.is_empty():
			corps[0].prendre_butin()
		await _images(1)
		# Le signe retiré, on en remet un pour le cas suivant.
		corps[0].butin = {}
		corps[0]._laisser_butin()

	for i in corps.size():
		placer.call(i, 1.0 + i * 0.3)
	var avant: int = sac.pieces
	_touche_f(butin)
	_verifier(sac.pieces == avant + 10 * corps.size(), "%d corps en tas : un seul F les vide tous" % corps.size())

	ecarter.call()
	placer.call(1, 5.0)
	var camera := root.get_camera_3d()
	var sur := camera.unproject_position(corps[1].global_position + Vector3(0, 0.4, 0))
	avant = sac.pieces
	_clic_droit(butin, sur + Vector2(90, 50), 0, Vector2(200, 0))
	_verifier(sac.pieces == avant + 10, "clic à côté (une centaine de pixels), caméra qui glisse : pris")

	placer.call(1, 3.0)
	sur = camera.unproject_position(corps[1].global_position + Vector3(0, 0.4, 0))
	avant = sac.pieces
	await _clic_droit(butin, sur, 450, Vector2.ZERO, true)
	_verifier(sac.pieces == avant, "appui long (rotation de caméra) : rien")
	_clic_droit(butin, sur + Vector2(600, 0))
	_verifier(sac.pieces == avant, "clic très loin du corps : rien")
	_clic_droit(butin, sur, 300)
	_verifier(sac.pieces == avant + 10, "appui de 300 ms : pris")

	# En courant : 10 m/s, F pendant le passage.
	ecarter.call()
	placer.call(2, 6.5)
	avant = sac.pieces
	Input.action_press("avancer")
	await _images(12)
	var distance: float = butin._distance(corps[2])
	corps[2].global_position = moi.global_position + Vector3(4.0, 0, 0)
	_touche_f(butin)
	Input.action_release("avancer")
	_verifier(sac.pieces == avant + 10, "joueur en mouvement : pris")

	sac.ajouter("hache", 24)
	placer.call(0, 2.0)
	placer.call(3, 3.0)
	corps[0].butin = {"id": "epee", "rarete": "rare", "quantite": 1}
	avant = sac.pieces
	_touche_f(butin)
	_verifier(sac.pieces == avant + 10 and not corps[0].butin.is_empty(), "sac plein : les pièces sont prises, l'épée reste")
	_verifier(butin._messages.get_child_count() >= 2, "les deux nouvelles sont à l'écran")
	for i in 8:
		butin.message("Essai %d" % i)  # deux fois le même texte ne prennent qu'une ligne
	var ligne: Label = butin._messages.get_child(-1)
	_verifier([butin._messages.get_child_count(), ligne.get_theme_font_size("font_size"), ligne.get_theme_constant("outline_size")] == [6, 24, 6],
		"6 messages au plus, en taille 24")
	sac.retirer("hache", 24)


# Tuer, fouiller, équiper, boire, sauvegarder, recharger.
func _tester_parcours() -> void:
	print("\n-- Parcours complet --")
	var auto: Node = root.get_node("Sauvegarde")
	var joueur: Node = root.get_node("Joueur")
	var chemin := "user://test_butin.json"
	for fichier in [chemin, chemin + ".precedent"]:
		if FileAccess.file_exists(fichier):
			DirAccess.remove_absolute(fichier)
	auto.chemin = chemin
	auto.demarrer()
	var scene := await _ouvrir_scene()
	await _tester_fouille(scene)
	scene.free()
	for fichier in [chemin, chemin + ".precedent"]:
		if FileAccess.file_exists(fichier):
			DirAccess.remove_absolute(fichier)
	joueur.charger_dictionnaire({"inventaire": {}})
	auto.demarrer()
	scene = await _ouvrir_scene()
	var corps_joueur: Node3D = scene.get_node("Player")
	var butin: Node = scene.get_node("ButinJoueur")
	var ennemi: Node3D = scene.get_node("Ennemis").get_child(0)
	ennemi.tirage.seed = 7
	ennemi.subir_degats(100000)
	await _images(2)
	_verifier(not ennemi.butin.is_empty() and ennemi.has_node("SigneButin"), "mort : le corps porte un objet et un signe")
	_verifier(ennemi.duree_cadavre == 60.0, "le corps reste 60 s tant qu'il reste du butin")

	ennemi.butin = {"id": "epee", "rarete": "rare", "quantite": 1}
	ennemi.global_position = corps_joueur.global_position + Vector3(20, 0, 0)
	_verifier(not butin.fouiller(ennemi), "trop loin : rien n'est pris")
	ennemi.global_position = corps_joueur.global_position + Vector3(1.2, 0, 0)
	joueur.inventaire.ajouter("hache", 24)
	_verifier(not butin.fouiller(ennemi) and not ennemi.butin.is_empty(), "sac plein : l'objet reste sur le corps")
	joueur.inventaire.retirer("hache", 24)
	var degats_avant: int = corps_joueur.get_node("CombatJoueur").bonus_degats

	# Par le clic, comme en jeu.
	var camera := root.get_camera_3d()
	var point := camera.unproject_position(ennemi.global_position + Vector3(0, 0.4, 0))
	_verifier(butin.corps_sous(point) == ennemi, "le corps est trouvé sous le clic")
	_clic_droit(butin, point)
	_verifier(joueur.inventaire.compter("epee:rare") == 1 and ennemi.butin.is_empty(), "clic droit : épée rare dans le sac")
	_verifier(ennemi.duree_cadavre == 8.0, "corps fouillé : il disparaît 8 s après")

	var hud: CanvasLayer = scene.get_node("Hud")
	hud._ouvrir_panneau(hud.panneau_sac)
	await _images(2)
	var case_objet: Control = hud.grille_objets.get_child(0)
	_verifier(hud.grille_objets.get_child_count() == 24, "le sac montre 24 cases")
	# Vide, à 5, plein : 24 cases, et la grille ne bouge pas.
	var avant: Dictionary = joueur.inventaire.vers_dictionnaire()
	var places: Array = []
	for nombre in [0, 5, 24]:
		joueur.inventaire.vider()
		joueur.inventaire.charger_dictionnaire({} if nombre == 0 else {"epee": nombre})
		await _images(2)
		var titre: String = hud.get_node("Racine/PanneauSac/Marge/Contenu/Titre").text
		_verifier(hud.grille_objets.get_child_count() == 24 and titre == "Sac — %d / 24" % nombre, "%d objet(s) : 24 cases, « %s »" % [nombre, titre])
		places.append(hud.grille_objets.get_global_rect())
	var dans_panneau: bool = hud.panneau_sac.get_global_rect().encloses(places[2])
	_verifier(places[0] == places[1] and places[1] == places[2] and dans_panneau, "la grille garde sa place : %s" % places[2])
	joueur.inventaire.charger_dictionnaire(avant)
	await _images(2)
	# La case de l'épée : la longue-vue du départ a la sienne, avant elle.
	case_objet = hud.grille_objets.get_children().filter(func(c: Node) -> bool: return c.get("cle") == "epee:rare")[0]
	var clic := InputEventMouseButton.new()
	clic.button_index = MOUSE_BUTTON_RIGHT
	clic.pressed = true
	case_objet._gui_input(clic)
	await _images(2)
	_verifier(joueur.personnage.equipement.obtenir("arme") == "epee:rare", "clic droit dans le sac : équipée")
	var squelette: Node = corps_joueur.get_node("Knight").find_children("*", "Skeleton3D", true, false)[0]
	_verifier(squelette.has_node("Equipement_arme"), "l'arme se voit sur le chevalier")
	_verifier(corps_joueur.get_node("CombatJoueur").bonus_degats == degats_avant + 16, "+16 dégâts à l'attaque")

	joueur.inventaire.ajouter("ecu:epique")
	joueur.inventaire.ajouter("cuirasse")
	butin.utiliser("ecu:epique")
	butin.utiliser("cuirasse")
	var combat: Node = corps_joueur.get_node("CombatJoueur")
	_verifier(squelette.has_node("Equipement_bouclier") and combat.reduction_armure() > 0.4, "bouclier visible, armure %d %%" % roundi(combat.reduction_armure() * 100))
	var pv: int = joueur.personnage.obtenir_pv()
	combat.recevoir_degats(20)
	var perdu: int = pv - joueur.personnage.obtenir_pv()
	_verifier(perdu > 0 and perdu < 20, "20 dégâts reçus, %d perdus" % perdu)
	joueur.inventaire.ajouter("potion_vie", 2)
	joueur.personnage.definir_pv(10)
	butin.utiliser("potion_vie")
	_verifier(joueur.personnage.obtenir_pv() == 60 and joueur.inventaire.compter("potion_vie") == 1, "potion bue : +50 PV")
	joueur.inventaire.gagner_pieces(12)
	var attendu: Dictionary = joueur.vers_dictionnaire()
	scene.free()

	var vierge := Joueur.new()
	joueur.charger_dictionnaire(vierge.vers_dictionnaire())
	vierge.free()
	auto.demarrer()
	scene = await _ouvrir_scene()
	var relu: Dictionary = joueur.vers_dictionnaire()
	_verifier(relu["inventaire"] == attendu["inventaire"] and relu["pieces"] == 12, "relu : sac et pièces")
	_verifier(relu["personnage"]["equipement"] == attendu["personnage"]["equipement"], "relu : équipement %s" % [relu["personnage"]["equipement"]])
	squelette = scene.get_node("Player/Knight").find_children("*", "Skeleton3D", true, false)[0]
	_verifier(squelette.has_node("Equipement_arme") and squelette.has_node("Equipement_bouclier"), "relu : arme et bouclier visibles")
	scene.free()
	auto.actif = false


func _tester_base() -> void:
	print("\n-- Raretés, prix, sac, bourse --")
	var rng := RandomNumberGenerator.new()
	rng.seed = 1234
	var comptes := {}
	for i in 100000:
		var rarete := Butin.tirer_rarete(rng)
		comptes[rarete] = int(comptes.get(rarete, 0)) + 1
	for cas in [["commun", 60], ["peu_commun", 28], ["rare", 10], ["epique", 2]]:
		var part: float = comptes.get(cas[0], 0) / 1000.0
		_verifier(absf(part - cas[1]) < 0.5, "%s : %.2f %% (voulu %d)" % [cas[0], part, cas[1]])

	var rare := Catalogue.obtenir_objet(Butin.cle("epee", "rare"))
	_verifier(rare["degats"] == 16 and rare["nom"] == "Épée" and rare["rarete"] == "rare", "épée rare : 10 dégâts + 60 %")
	_verifier(Butin.prix("epee") == 400 and Butin.prix("epee:epique") == 880, "prix selon la rareté")
	_verifier(Butin.objet_possede("hache:rare", 2) == {"id": "hache", "rarete": "rare", "quantite": 2}, "forme d'un objet possédé")
	_verifier(Butin.tirer([{"objet": "potion_vie", "poids": 1}], rng)["rarete"] == "commun", "une potion est toujours commune")

	for cas in [[0, 0, 0, 0], [99, 0, 0, 99], [100, 0, 1, 0], [10000, 1, 0, 0], [12345, 1, 23, 45]]:
		var parts := Butin.monnaie(cas[0])
		var affichage := AffichageMonnaie.new()
		affichage.afficher(cas[0])
		var lus: Array = ["or", "argent", "cuivre"].map(func(s: String) -> int: return int(affichage.get_node(s).text))
		_verifier(parts == {"or": cas[1], "argent": cas[2], "cuivre": cas[3]} and lus == cas.slice(1),
			"%d cuivre : %d or, %d argent, %d cuivre" % [cas[0], lus[0], lus[1], lus[2]])
		affichage.free()

	var joueur := Joueur.new()
	var sac: Inventaire = joueur.inventaire
	_verifier(sac.ramasser("potion_vie", 20) and sac.places_prises() == 1, "20 potions : une case")
	_verifier(sac.ramasser("potion_vie") and sac.places_prises() == 2, "la 21e ouvre une case")
	_verifier(sac.ramasser("epee", 22) and not sac.ramasser("hache"), "24 cases : la 25e est refusée")
	_verifier(sac.ramasser("potion_vie", 19) and not sac.ramasser("potion_vie"), "une pile entamée se complète encore")
	sac.gagner_pieces(30)
	_verifier(not sac.payer(31) and sac.payer(10) and sac.pieces == 20, "bourse : on ne paie pas plus qu'on a")
	var relu := Joueur.new()
	relu.charger_dictionnaire(JSON.parse_string(JSON.stringify(joueur.vers_dictionnaire())))
	_verifier(relu.inventaire.pieces == 20 and relu.inventaire.compter("epee") == 22, "bourse et sac relus")
	joueur.free()
	relu.free()
