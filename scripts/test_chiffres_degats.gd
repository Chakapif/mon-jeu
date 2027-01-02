extends SceneTree
## =============================================================================
## test_chiffres_degats.gd — Les dégâts du héros s'affichent, lisibles et sans rien créer
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_chiffres_degats.gd

const Cartes := preload("res://scripts/cartes.gd")
const ChiffresDegats := preload("res://scripts/chiffres_degats.gd")
const CoupDonne := preload("res://scripts/coup_donne.gd")
const Explosion := preload("res://scripts/explosion.gd")
const DragonCible := preload("res://scripts/dragon_cible.gd")
const SecousseCamera := preload("res://scripts/secousse_camera.gd")

var _echecs := 0
var _affichage: CanvasLayer
var _joueur: CharacterBody3D
var _camera: Camera3D
var _debug: Node
var _lignes: Array = []


## Un journal de partie qui garde ses lignes ici.
class FauxJournal:
	extends Node
	var lignes: Array
	func info(categorie: String, message: String) -> void:
		lignes.append("[%s] %s" % [categorie, message])
	# L'historique des ennemis (debug_historique.gd) écrit dans un fichier à côté de celui de la partie.
	func chemin_a_cote(debut: String, fin: String) -> String:
		return "user://logs/%sessai%s" % [debut, fin]


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _images(nombre: int) -> void:
	for i in nombre:
		await process_frame


func _ouvrir(carte: String) -> void:
	change_scene_to_file(Cartes.CARTES[carte]["scene"])
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.is_node_ready() and i > 10 \
				and current_scene.scene_file_path == Cartes.CARTES[carte]["scene"]:
			break
	_joueur = current_scene.get_node("Player")
	_joueur.set_physics_process(false)
	_affichage = current_scene.get_node_or_null("ChiffresDegats")
	for ennemi in get_nodes_in_group("ennemis"):
		ennemi.process_mode = Node.PROCESS_MODE_DISABLED
	for groupe in ["postes_ennemis", "vagues"]:
		for noeud in get_nodes_in_group(groupe):
			noeud.set_physics_process(false)
	# Une caméra à nous : ce que voit le joueur ne dépend plus de la sienne.
	_camera = Camera3D.new()
	_camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	current_scene.add_child(_camera)
	_camera.current = true


func _lancer() -> void:
	_debug = root.get_node("Debug")
	var journal := FauxJournal.new()
	journal.lignes = _lignes
	root.add_child(journal)
	_debug._modules["log"] = journal
	await _ouvrir("essai")
	_verifier(_affichage != null and _affichage.layer < current_scene.get_node("Hud").layer,
		"posé sur la carte d'essai, sous l'interface")
	if _affichage != null:
		await _tester_les_sortes()
		await _tester_la_place()
		await _tester_la_secousse()
		await _tester_les_additions()
		await _tester_les_mots()
		await _tester_tous_les_ennemis()
		await _tester_la_zone()
		await _tester_le_journal()
		await _tester_f1()
	await _ouvrir("jeu")
	await _tester_la_carte_de_jeu()
	Catalogue.choisir_reglages("essai+jeanzantest")
	_verifier(not Catalogue.systeme_actif("coup_mortel_entier"), "Jeanzantest n'hérite pas de la force entière")
	_debug._modules.erase("log")
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


## Un squelette immobile, avec [param pv] points de vie, devant la caméra.
func _squelette(ou: Vector3, pv := 1000, id := "squelette_guerrier") -> Node3D:
	var ennemi: Node3D = load("res://scenes/ennemi.tscn").instantiate()
	ennemi.id_pnj = id
	ennemi.set_meta("poste_bulle", true)
	ennemi.position = ou
	current_scene.add_child(ennemi)
	ennemi.process_mode = Node.PROCESS_MODE_DISABLED
	ennemi.personnage.definir_pv_max(pv)
	ennemi.personnage.definir_pv(pv)
	return ennemi


func _frapper(cible: Node3D, degats: int, sort := "foudre") -> void:
	_debug.annoncer_coup(sort)
	CoupDonne.porter(cible, degats)


func _regarder(depuis: Vector3, vers: Vector3) -> void:
	_camera.global_position = depuis
	_camera.look_at(vers)


func _actifs() -> Array:
	return _affichage._actifs


func _vider() -> void:
	for i in 120:
		await process_frame
		if _actifs().is_empty():
			return


func _tester_les_sortes() -> void:
	print("-- Trois sortes de chiffres --")
	var cible := _squelette(Vector3(0, 60, 0))
	_regarder(Vector3(0, 62, 6), Vector3(0, 61, 0))
	await _images(2)
	var vus := {}
	for essai in [["auto", "auto_attaque", 50, 1000], ["sort", "foudre", 200, 1000],
			["gros", "foudre", 300, 1000], ["loup", "morsure du loup", 40, 1000], ["mort", "auto_attaque", 80, 60]]:
		cible.personnage.definir_pv_max(essai[3])
		cible.personnage.definir_pv(essai[3])
		_frapper(cible, essai[2], essai[1])
		await _images(1)
		var chiffre = _actifs()[0]
		vus[essai[0]] = [chiffre.texte, chiffre.taille, chiffre.couleur]
		print("     %s : « %s », %d pixels" % [essai[0], chiffre.texte, chiffre.taille])
		await _vider()
	_verifier(vus["auto"] == ["50", 20, Color.WHITE], "coup automatique : petit et blanc")
	_verifier(vus["sort"][0] == "200" and vus["sort"][1] > vus["auto"][1] and vus["sort"][2].b < 0.5, "sort : plus gros, jaune")
	_verifier(vus["gros"][0] == "300" and vus["gros"][1] > vus["sort"][1], "un quart de sa vie d'un coup : plus gros encore")
	_verifier(vus["loup"][0] == "40" and vus["loup"][2] != vus["sort"][2] and vus["loup"][2] != vus["auto"][2],
		"morsure du loup : sa couleur à lui, ni blanche ni jaune")
	_verifier(vus["mort"][0] == "80" and vus["mort"][1] == vus["gros"][1],
		"coup qui tue : gros, et toute sa force (80, pas les 60 qui restaient)")
	# Un autre squelette : celui-ci est mort, lui rendre sa vie ne le relève pas et
	# plus aucun coup ne lui en prend.
	cible.queue_free()
	Catalogue.forcer_systeme("coup_mortel_entier", false)
	cible = _squelette(Vector3(0, 60, 0), 60)
	await _images(2)
	_frapper(cible, 80)
	var lu: String = _actifs()[0].texte if not _actifs().is_empty() else "rien"
	_verifier(lu == "60", "système éteint : la vie qui restait, « %s »" % lu)
	await _vider()
	Catalogue.revenir_aux_differences()
	cible.queue_free()


## Au-dessus de la barre de vie, de loin comme de près, pendant toute sa vie. L'écran ne
## tremble pas ici : voir _tester_la_secousse().
func _tester_la_place() -> void:
	print("-- Sa place --")
	SecousseCamera.force_choisie = 0.0
	var cible := _squelette(Vector3(0, 60, 0))
	for loin in [3.0, 12.0, 45.0]:
		_regarder(Vector3(0, 62, loin), Vector3(0, 61.2, 0))
		await _images(2)
		_frapper(cible, 100)
		var hauteurs: Array[float] = []
		var gene := 0
		var taille := 0
		for i in 120:
			await process_frame
			if _actifs().is_empty():
				break
			var chiffre = _actifs()[0]
			taille = chiffre.taille
			hauteurs.append(chiffre.ecran.y)
			if chiffre.cadre.intersects(_barre_a_l_ecran(cible)):
				gene += 1
		_verifier(gene == 0 and taille == 28, "à %d m : même taille, jamais sur la barre de vie" % loin)
		var monte := true
		for i in range(1, hauteurs.size()):
			monte = monte and hauteurs[i] <= hauteurs[i - 1] + 0.01
		_verifier(monte and hauteurs[0] - hauteurs[-1] > 30.0 and absf(hauteurs.size() / 60.0 - 0.8) < 0.06,
			"il monte de %d pixels et part en %.2f s" % [hauteurs[0] - hauteurs[-1], hauteurs.size() / 60.0])
	_regarder(Vector3(0, 62, 6), Vector3(0, 61, 20))
	await _images(2)
	_frapper(cible, 100)
	await _images(2)
	_verifier(_actifs()[0].ecran == Vector2.INF, "dans le dos de la caméra : rien à l'écran")
	await _vider()
	_frapper(cible, 100)
	cible.free()
	await _images(5)
	_verifier(_actifs().size() == 1, "l'ennemi disparaît : son chiffre finit sa vie")
	await _vider()
	SecousseCamera.force_choisie = 1.0


## Un gros coup fait trembler l'écran (combats_dynamiques) : le chiffre bouge avec son
## ennemi, et s'éloigne de la barre de vie à chaque image.
func _tester_la_secousse() -> void:
	print("-- Quand l'écran tremble --")
	var cible := _squelette(Vector3(0, 60, 0))
	# À 3 m, la barre est presque en haut de l'écran : le bord retient le chiffre.
	for loin in [3.0, 6.0, 12.0]:
		_regarder(Vector3(0, 62, loin), Vector3(0, 61.2, 0))
		await _images(2)
		_frapper(cible, 100)
		var ecarts: Array[float] = []
		var gene := 0
		var tremble := 0.0
		for i in 120:
			await process_frame
			if _actifs().is_empty():
				break
			var chiffre = _actifs()[0]
			var barre := _barre_a_l_ecran(cible)
			ecarts.append(barre.position.y - chiffre.ecran.y)
			tremble = maxf(tremble, absf(_camera.v_offset))
			if chiffre.cadre.intersects(barre):
				gene += 1
		var monte := ecarts.size() > 1
		for i in range(1, ecarts.size()):
			monte = monte and ecarts[i] >= ecarts[i - 1] - 0.01
		_verifier(tremble > 0.0 and gene == 0 and monte,
			"à %d m, l'écran bouge de %.1f cm : il s'éloigne de la barre, sans jamais la toucher" % [loin, tremble * 100.0])
	cible.free()


func _barre_a_l_ecran(cible: Node3D) -> Rect2:
	var barre: Node3D = cible.get_node("BarreVie")
	var a: Vector3 = _camera.global_basis.x * barre.largeur / 2.0
	var b: Vector3 = _camera.global_basis.y * barre.epaisseur / 2.0
	var cadre := Rect2(_camera.unproject_position(barre.global_position + a + b), Vector2.ZERO)
	for coin in [a - b, -a + b, -a - b]:
		cadre = cadre.expand(_camera.unproject_position(barre.global_position + coin))
	return cadre


func _tester_les_additions() -> void:
	print("-- Coups rapprochés --")
	var cible := _squelette(Vector3(0, 60, 0), 100000)
	_regarder(Vector3(0, 62, 6), Vector3(0, 61, 0))
	await _images(2)
	for i in 10:
		_frapper(cible, 30, "lancer_poignard")
		await _images(3)
	_verifier(_actifs().size() == 1 and _actifs()[0].texte == "300", "dix coups en une demi-seconde : un seul chiffre, 300")
	await _images(17)
	_frapper(cible, 30, "lancer_poignard")
	_frapper(cible, 50, "auto_attaque")
	await _images(1)
	_verifier(_actifs().size() == 3 and _actifs()[1].texte == "30" and _actifs()[2].texte == "50",
		"plus tard, ou une autre sorte de coup : un autre chiffre")
	_verifier(_chevauchements() == 0, "et ils ne se couvrent pas")
	await _vider()
	cible.free()


func _chevauchements() -> int:
	var visibles := _actifs().filter(func(c) -> bool: return c.ecran != Vector2.INF)
	var nombre := 0
	for i in visibles.size():
		for j in i:
			if visibles[i].cadre.intersects(visibles[j].cadre):
				nombre += 1
	return nombre


func _tester_les_mots() -> void:
	print("-- Un mot quand rien ne passe --")
	var dragon: Node3D = DragonCible.new({"famille": "dragon", "points_de_vie": 100})
	dragon.position = Vector3(0, 60, 0)
	current_scene.add_child(dragon)
	_regarder(Vector3(0, 62, 8), Vector3(0, 61, 0))
	await _images(2)
	_frapper(dragon, 20)
	_verifier(_actifs().size() == 1 and _actifs()[0].texte == "Trop haut", "dragon en l'air : « %s »" % _actifs()[0].texte)
	await _vider()
	dragon.touchable = true
	dragon.plancher = 100
	_frapper(dragon, 20)
	_verifier(_actifs()[0].texte == "Résiste", "à son palier : « %s »" % _actifs()[0].texte)
	await _vider()
	dragon.free()
	var gardien := _squelette(Vector3(0, 60, 0), 10)
	_frapper(gardien, 50)
	await _vider()
	_frapper(gardien, 50)
	_verifier(_actifs().is_empty(), "sur un corps : rien")
	gardien.free()
	Explosion.blesser(_joueur, 5)
	_verifier(_actifs().is_empty(), "un coup reçu par le héros : rien")


## Tous ceux de la carte : squelettes, gardiens, boss, dragon volant, mannequins.
func _tester_tous_les_ennemis() -> void:
	print("-- Tous ceux qu'on frappe --")
	var sortes := {}
	for ennemi: Node3D in current_scene.find_children("*", "CharacterBody3D", true, false):
		if not ennemi.has_method("subir_degats") or ennemi.get("personnage") == null or not ennemi.est_vivant():
			continue
		var script: String = ennemi.get_script().resource_path.get_file()
		if sortes.has(script):
			continue
		sortes[script] = true
		var avant: int = ennemi.personnage.obtenir_pv()
		_frapper(ennemi, 7)
		var pris: int = avant - ennemi.personnage.obtenir_pv()
		var texte: String = _actifs().back().texte if not _actifs().is_empty() else ""
		_verifier(texte == str(pris) if pris > 0 else texte in ["7", "Trop haut", "Bloqué", "Résiste"],
			"%s : « %s »" % [script, texte])
		await _vider()
	for script in ["ennemi.gd", "boss.gd", "dragon_cible.gd", "mannequin.gd"]:
		_verifier(sortes.has(script), "%s est sur la carte" % script)
	# Un gardien ne sort de son portail qu'après Cethiel : on en pose un.
	var monstres: Dictionary = JSON.parse_string(
		FileAccess.get_file_as_string("res://scripts/bdd/data/gardiens_iles.json"))["monstres"]
	var gardien: Node3D = load("res://scenes/ennemi.tscn").instantiate()
	gardien.set_script(load("res://scripts/gardien.gd"))
	gardien.id_pnj = monstres.keys()[0]
	gardien.reglage = monstres[gardien.id_pnj]
	gardien.position = Vector3(0, 60, 0)
	current_scene.add_child(gardien)
	_regarder(Vector3(0, 63, 9), Vector3(0, 62, 0))
	await _images(2)
	_frapper(gardien, 7)
	_verifier(_actifs()[0].texte == "Bloqué", "gardien qui sort du portail : « %s »" % _actifs()[0].texte)
	await _vider()
	gardien.actif = true
	_frapper(gardien, 7)
	await _images(1)
	_verifier(_actifs()[0].texte == "7" and not _actifs()[0].cadre.intersects(_barre_a_l_ecran(gardien)),
		"gardien au combat : « 7 », au-dessus de sa barre")
	await _vider()
	gardien.free()


## 25 ennemis serrés dans la même explosion.
func _noeuds_de_l_affichage() -> int:
	return _affichage.find_children("*", "", true, false).size()


func _tester_la_zone() -> void:
	print("-- Une zone sur 25 ennemis --")
	var foule: Array = []
	for i in 25:
		foule.append(_squelette(Vector3((i % 5 - 2) * 1.5, 60, (i / 5 - 2) * 1.5), 1000))
	_regarder(Vector3(0, 65, 11), Vector3(0, 61, 0))
	await _images(3)
	# Les siens seulement : la boule de feu pose aussi des flammèches sur les corps (sorts_heros).
	var noeuds := _noeuds_de_l_affichage()
	var mesures := {"coups": [], "placer": [], "suite": [], "dessin": []}
	var dessin: Control = _affichage._dessin
	var mesurer := func() -> void:
		var depart := Time.get_ticks_usec()
		_affichage._dessiner()
		mesures["dessin"].append(Time.get_ticks_usec() - depart)
	dessin.draw.disconnect(_affichage._dessiner)
	dessin.draw.connect(mesurer)
	for tour in 5:
		_debug.annoncer_coup("boule_de_feu")
		_affichage.set_process(false)
		var debut := Time.get_ticks_usec()
		for ennemi in foule:
			root.get_node("Joueur").coup_donne.emit(ennemi, "boule_de_feu", 135, 135, "", false)
		mesures["coups"].append(Time.get_ticks_usec() - debut)
		debut = Time.get_ticks_usec()
		_affichage._process(1.0 / 60.0)
		mesures["placer"].append(Time.get_ticks_usec() - debut)
		debut = Time.get_ticks_usec()
		_affichage._process(1.0 / 60.0)
		mesures["suite"].append(Time.get_ticks_usec() - debut)
		if tour == 0:
			_verifier(_actifs().size() == 25, "un chiffre par ennemi")
			var visibles := _actifs().filter(func(c) -> bool: return c.ecran != Vector2.INF).size()
			_verifier(visibles == 25 and _chevauchements() == 0,
				"tous lisibles : %d à l'écran, %d se couvrent" % [visibles, _chevauchements()])
		_affichage.set_process(true)
		await _images(1)
		await _vider()
	print("     mesuré (processeur seul), au milieu et au pire :")
	for quoi: String in mesures:
		mesures[quoi].sort()
		print("       %s : %.2f et %.2f ms" % [{"coups": "25 coups", "placer": "leur première image",
			"suite": "les images suivantes", "dessin": "le dessin de 25 chiffres"}[quoi],
			mesures[quoi][mesures[quoi].size() / 2] / 1000.0, mesures[quoi].back() / 1000.0])
	dessin.draw.disconnect(mesurer)
	dessin.draw.connect(_affichage._dessiner)
	_verifier(_noeuds_de_l_affichage() == noeuds, "125 coups : aucun nœud créé pour les chiffres (%d)" % noeuds)
	# La vue du jeu, basse et proche : les barres sont en haut de l'écran, peu de place.
	_regarder(Vector3(0, 63, 9), Vector3(0, 61, 0))
	await _images(2)
	for ennemi in foule:
		_frapper(ennemi, 135 if ennemi != foule[12] else 270, "boule_de_feu")
	var pire := 0
	var dehors := 0
	for i in 45:
		await process_frame
		pire = maxi(pire, _chevauchements())
		dehors += _actifs().filter(func(c) -> bool: return c.ecran == Vector2.INF or c.cadre.position.y < 0.0).size()
	_verifier(pire == 0 and dehors == 0, "vus de près : au pire %d se couvrent, %d hors de l'écran" % [pire, dehors])
	await _vider()
	# Plus de coups que la réserve : les plus anciens cèdent la place.
	for i in 60:
		var cible: Node3D = foule[i % 25]
		root.get_node("Joueur").coup_donne.emit(cible, "foudre", 10, 10, "", false)
		if i % 25 == 24:
			await _images(20)
	_verifier(_actifs().size() <= int(_affichage.reglages["reserve"]), "réserve : %d affichés au plus" % _actifs().size())
	await _vider()
	for ennemi in foule:
		ennemi.free()


func _tester_le_journal() -> void:
	print("-- Journal de partie --")
	await _images(320)
	_lignes.clear()
	var cible := _squelette(Vector3(0, 60, 0), 1000)
	_frapper(cible, 40)
	await _images(60)
	_frapper(cible, 90, "boule_de_feu")
	await _images(200)
	_verifier(_lignes.filter(func(l: String) -> bool: return l.begins_with("[chiffres]")).is_empty(), "rien pendant le combat")
	await _images(200)
	var bilan := _lignes.filter(func(l: String) -> bool: return l.begins_with("[chiffres]"))
	_verifier(bilan == ["[chiffres] affichés : 2 chiffres, 0 mots, 0 coups additionnés, au plus 1 ensemble, le plus gros 90 (boule_de_feu)"],
		"une ligne après 5 s de calme : %s" % [bilan])
	cible.free()


## Les mêmes chiffres, sur ses propres squelettes.
func _tester_la_carte_de_jeu() -> void:
	print("-- Carte de jeu --")
	_verifier(_affichage != null and _affichage.layer < current_scene.get_node("Hud").layer, "posé, sous l'interface")
	if _affichage == null:
		return
	var squelettes := get_nodes_in_group("ennemis").filter(
		func(e: Node) -> bool: return String(e.id_pnj).begins_with("squelette_"))
	_verifier(squelettes.size() > 0, "%d squelettes" % squelettes.size())
	for squelette: Node3D in squelettes:
		var ici := squelette.global_position
		_regarder(ici + Vector3(0, 2, 6), ici + Vector3.UP)
		await _images(2)
		var vie: int = squelette.personnage.obtenir_pv()
		var textes: Array = []
		for degats in [10, 25, vie]:  # le dernier tue, avec 35 de trop
			_frapper(squelette, degats, "coup_rapide")
			await _images(1)
			textes.append(_actifs()[0].texte if _actifs().size() == 1 and _actifs()[0].ecran != Vector2.INF else "rien")
			print("     %s, %d PV : coup de %d, « %s », %d pixels" % [
				squelette.id_pnj, vie, degats, textes[-1], _actifs()[0].taille if not _actifs().is_empty() else 0])
			await _vider()
		_verifier(textes == ["10", "25", str(vie - 35)], "%s : ce qu'il perd s'écrit, %s" % [squelette.id_pnj, textes])


func _tester_f1() -> void:
	print("-- F1 --")
	var panneau: Node = current_scene.get_node("Essais/PanneauF1")
	var cible := _squelette(Vector3(0, 60, 0), 1000)
	var bouton: Button = panneau.find_child("Chiffres_190", true, false)
	_verifier(bouton != null, "un bouton par taille")
	if bouton != null:
		bouton.pressed.emit()
		_frapper(cible, 40)
		_verifier(_actifs()[0].taille == 53, "« Très grands » : 28 pixels deviennent %d, tout de suite" % _actifs()[0].taille)
		await _vider()
	ChiffresDegats.taille_choisie = 0.0
	Catalogue.forcer_systeme("chiffres_degats", false)  # ce que fait la case de F1
	await _ouvrir("essai")
	_verifier(_affichage == null, "éteint : rien")
	Catalogue.revenir_aux_differences()
