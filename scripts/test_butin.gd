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
	var corps_joueur: Node3D = scene.get_node("Player")
	var butin: Node = scene.get_node("ButinJoueur")
	var ennemi: Node3D = scene.get_node("Ennemis").get_child(0)
	ennemi.tirage.seed = 7
	ennemi.subir_degats(100000)
	await _images(2)
	_verifier(not ennemi.butin.is_empty() and ennemi.has_node("SigneButin"), "mort : le corps porte un objet et un signe")
	_verifier(ennemi.duree_cadavre == 45.0, "le corps reste 45 s tant qu'il reste du butin")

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
	scene.get_node("Dialogue").clic_dans_le_vide.emit(point)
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
	# La hache de bûcheron est déjà dans le sac : l'épée n'est pas la première case.
	for c in hud.grille_objets.get_children():
		if c.cle == "epee:rare":
			case_objet = c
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
