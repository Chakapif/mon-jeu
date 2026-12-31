extends SceneTree
## Tests headless des coffres :
##   godot --headless --path . --script res://scripts/test_coffres.gd

const Butin := preload("res://scripts/butin.gd")
const Cartes := preload("res://scripts/cartes.gd")
const CarteHeritiere := preload("res://scripts/carte_heritiere.gd")
const GainsFixes := preload("res://scripts/gains_fixes.gd")

var _nb := 0
var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, intitule: String) -> void:
	_nb += 1
	if not condition:
		_echecs += 1
	print(("[OK]    " if condition else "[ECHEC] ") + intitule)


func _ouvrir(carte: String) -> void:
	change_scene_to_file(Cartes.CARTES[carte]["scene"])
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == Cartes.CARTES[carte]["scene"] and i > 10:
			break
	for i in 5:
		await physics_frame
	for ennemi in get_nodes_in_group("ennemis"):
		ennemi.process_mode = Node.PROCESS_MODE_DISABLED


func _de_sorte(sorte: String) -> Array:
	return get_nodes_in_group("coffres").filter(func(c: Node) -> bool: return c.sorte == sorte)


func _verifier_pose(c: Node3D) -> void:
	var ou: Vector3 = c.global_position
	var espace: PhysicsDirectSpaceState3D = c.get_world_3d().direct_space_state
	var rayon := PhysicsRayQueryParameters3D.create(ou + Vector3.UP * 0.5, ou + Vector3.DOWN * 3.0, 1, [c.get_rid()])
	var sol := espace.intersect_ray(rayon)
	var boite := BoxShape3D.new()
	boite.size = Vector3(1.6, 0.6, 1.2)  # le coffre et un peu d'air autour
	var requete := PhysicsShapeQueryParameters3D.new()
	requete.shape = boite
	requete.transform = Transform3D(c.global_basis, ou + Vector3.UP * 0.55)
	requete.exclude = [c.get_rid()]
	var genes := espace.intersect_shape(requete).map(func(t): return str(t["collider"].get_path()))
	_verifier(not sol.is_empty() and absf(sol.position.y - ou.y) < 0.15 and genes.is_empty(),
		"%s en %s : posé, rien dedans %s" % [c.name, ou.snappedf(0.1), genes])


func _parts(n: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	var comptes := {}
	for i in n:
		var b := Butin.butin_de_coffre(rng)
		var sorte: String = "legendaire" if b["rarete"] == "legendaire" else b["id"]
		comptes[sorte] = int(comptes.get(sorte, 0)) + 1
	return comptes


func _sorte(b: Dictionary) -> String:
	return Catalogue.obtenir_objet(b["id"]).get("emplacement", "")


func _tester_equipement_des_coffres() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 12
	var equipements := 0
	var sortes := {}
	var legendaires := {}
	for i in 20000:
		var b := Butin.butin_de_coffre(rng)
		if _sorte(b) != "":
			equipements += 1
			sortes[_sorte(b)] = true
			if b["rarete"] == "legendaire":
				legendaires[_sorte(b)] = true
	_verifier(absf(equipements / 200.0 - 70.0) < 1.5, "équipement : %.1f %% des coffres (voulu 70)" % (equipements / 200.0))
	var voulues := {}
	for emplacement in Catalogue.lister_emplacements():
		voulues[emplacement["accepte"]] = true
	_verifier(sortes.size() == voulues.size() and legendaires.size() == voulues.size(),
		"pour chacun des emplacements, légendaires compris (%d sortes)" % legendaires.size())


# Ouverts et remplis dans n'importe quel ordre.
func _tester_jamais_deux(coffres: Array) -> void:
	var reglages := Catalogue.reglages_coffres()
	var delai: float = reglages["remplissage_s"]
	reglages["remplissage_s"] = 0  # c'est le test qui les remplit
	var rng := RandomNumberGenerator.new()
	rng.seed = 21
	var secs := 0
	var de_suite := 0
	var dernier := false
	for i in 5000:
		var pleins := coffres.filter(func(c): return not c.butin.is_empty())
		var coffre: Node = pleins[rng.randi_range(0, pleins.size() - 1)]
		var sec := _sorte(coffre.butin) == ""
		de_suite += int(sec and dernier)
		secs += int(sec)
		dernier = sec
		coffre.prendre_butin()
		for c in coffres:
			if c.butin.is_empty() and (rng.randf() < 0.4 or pleins.size() == 1):
				c.remplir()
	reglages["remplissage_s"] = delai
	for c in coffres:
		if c.butin.is_empty():
			c.remplir()
	_verifier(de_suite == 0 and secs > 0, "5000 coffres ouverts, jamais deux de suite sans équipement (%.0f %% sans)" % (secs / 50.0))


# Sans hasard (carte d'essai) : le contenu écrit, une touche F par objet, puis vide pour ce héros.
func _tester_sans_hasard(coffre: Node3D, touche: InputEventKey) -> void:
	var joueur: Node = root.get_node("Joueur")
	var moi: Node3D = current_scene.get_node("Player")
	var butin: Node = current_scene.get_node("ButinJoueur")
	var attendu := GainsFixes.contenu(joueur, coffre.source())
	_verifier(not attendu.is_empty() and coffre.butin == attendu[0] and coffre.has_node("SigneButin"),
		"sans hasard : %s a son contenu écrit %s" % [coffre.name, GainsFixes.decrire(attendu)])
	moi.global_position = coffre.global_position + Vector3(2.5, 0.2, 0)
	for i in 3:
		await physics_frame
		await process_frame
	var avant: int = joueur.inventaire.pieces
	var pieces := 0
	for trouve: Dictionary in attendu:
		pieces += int(trouve["quantite"]) if trouve["id"] == Butin.MONNAIE else 0
		butin._unhandled_input(touche)
	_verifier(coffre.butin.is_empty() and joueur.inventaire.pieces == avant + pieces,
		"F, une fois par objet : tout est pris, + %d pièces, il est vide" % pieces)
	coffre.remplir()
	_verifier(coffre.butin.is_empty() and GainsFixes.deja(joueur, coffre.source()), "ouvert par ce héros : il ne se remplit plus")


## Un coffre au sommet de chaque tour du dôme, qui ne s'ouvre que de là-haut.
func _tester_coffres_des_tours(touche: InputEventKey) -> void:
	print("\n-- Un coffre en haut de chaque tour --")
	var coffres := _de_sorte("tour")
	var tours := {}
	for c: Node3D in coffres:
		var tour := c.get_node("../../..") as Node3D
		tours[tour.name] = tour.to_local(c.global_position).snappedf(0.01)
		_verifier_pose(c)
	_verifier(tours.size() == 4 and tours.values().all(func(ou: Vector3) -> bool: return absf(ou.y - 33.6) < 0.05), "un par tour, sur le toit : %s" % tours)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var trouves := range(5000).map(func(_i: int) -> Dictionary: return Butin.butin_de_coffre(rng, false, "tour"))
	var legendaires := trouves.filter(func(b: Dictionary) -> bool: return b["rarete"] == "legendaire").size()
	_verifier(trouves.all(func(b: Dictionary) -> bool: return _sorte(b) != "") and absf(legendaires / 50.0 - 10.0) < 1.5,
		"toujours un équipement, légendaire dans %.1f %% des coffres (voulu 10)" % (legendaires / 50.0))
	_verifier(Catalogue.reglages_coffres("tour")["remplissage_s"] == Catalogue.reglages_coffres()["remplissage_s"],
		"plein à nouveau au bout du même temps que les autres")

	var moi: Node3D = current_scene.get_node("Player")
	var butin: Node = current_scene.get_node("ButinJoueur")
	var coffre: Node3D = coffres[0]
	for lieu: Array in [["dans la salle, dessous", -32.4], ["dans l'escalier, un étage plus bas", -5.0]]:
		moi.global_position = coffre.to_global(Vector3(0, 0.1 + lieu[1], 1.6))
		for i in 3:
			await physics_frame
			await process_frame
		var invite: bool = coffre.get_node("SigneButin/Invite").visible
		_clic_droit(butin, coffre)
		butin._unhandled_input(touche)
		_verifier(not coffre.butin.is_empty() and not invite, "%s : ni texte, ni clic droit, ni F" % lieu[0])
	for c: Node3D in coffres:
		moi.global_position = c.to_global(Vector3(0, 0.1, 1.6))
		for i in 3:
			await physics_frame
			await process_frame
		var invite: Label3D = c.get_node("SigneButin/Invite")
		var texte := invite.text if invite.visible else ""
		var dedans: Dictionary = c.butin
		_clic_droit(butin, c)
		# Sans hasard, plusieurs objets écrits : un clic en prend un.
		var pris: bool = c.butin.is_empty() or (GainsFixes.actif() and c.butin != dedans)
		_verifier(texte == "Clic droit : ouvrir" and pris, "%s, sur le toit : « %s », et il s'ouvre" % [c.get_node("../../..").name, texte])
	_verifier(root.get_node("Debug").id_de(coffre).begins_with("coffre_tour#"), "fichier de partie : « %s »" % root.get_node("Debug").id_de(coffre))


# Au milieu du coffre, vu de tout près : seule la place du héros compte.
func _clic_droit(butin: Node, coffre: Node3D) -> void:
	var camera := root.get_camera_3d()
	camera.global_position = coffre.to_global(Vector3(0.0, 2.0, 4.0))
	camera.look_at(coffre.global_position)
	butin._sur_clic(camera.unproject_position(coffre.global_position + Vector3(0.0, 0.4, 0.0)))


func _tester_carte_heritiere() -> void:
	print("\n-- Une carte qui hérite de la carte d'essai --")
	CarteHeritiere.preparer()
	await _ouvrir("essai")
	_verifier(_de_sorte("").size() == 3 and _de_sorte("tour").is_empty(), "les trois coffres ordinaires, aucun en haut des tours")
	CarteHeritiere.ranger()


func _lancer() -> void:
	var joueur: Node = root.get_node("Joueur")

	print("\n-- Carte de jeu : livré éteint --")
	await _ouvrir("jeu")
	_verifier(get_nodes_in_group("coffres").is_empty(), "aucun coffre")
	var comptes := _parts(20000)
	_verifier(absf(comptes["legendaire"] / 200.0 - 2.0) < 0.4, "arme légendaire : %.2f %% des coffres (voulu 2)" % (comptes["legendaire"] / 200.0))
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var sur_un_corps := 0
	for i in 100000:
		if Butin.tirer_rarete(rng) == "legendaire":
			sur_un_corps += 1
	_verifier(sur_un_corps == 0, "jamais sur un corps (100 000 tirages)")
	var lingots := []
	for i in 3000:
		var b := Butin.butin_de_coffre(rng)
		if b["id"] == "lingot_or":
			lingots.append(b["quantite"])
	_verifier(lingots.min() >= 120 and lingots.max() <= 480 and lingots.all(func(q): return q % 4 == 0),
		"lingot d'or : 4 fois une trouvaille de pièces (%d à %d cuivre)" % [lingots.min(), lingots.max()])
	_verifier(Catalogue.obtenir_objet("epee:legendaire")["degats"] == 30, "épée légendaire : 30 dégâts au lieu de 10")

	print("\n-- Carte d'essai : trois coffres --")
	await _ouvrir("essai")
	var coffres := _de_sorte("")
	_verifier(Catalogue.lister_erreurs().is_empty(), "données valides %s" % [Catalogue.lister_erreurs()])
	_verifier(coffres.size() == 3, "3 coffres posés")
	var hauteurs: Array = coffres.map(func(c): return snappedf(c.global_position.y, 0.01))
	_verifier(hauteurs.all(func(h): return h > -1.0 and h < 3.0), "au sol : hauteurs %s" % [hauteurs])
	for c: Node3D in coffres:
		_verifier_pose(c)
	comptes = _parts(20000)
	_verifier(absf(comptes["legendaire"] / 200.0 - 5.0) < 0.6, "arme légendaire : %.2f %% des coffres (voulu 5)" % (comptes["legendaire"] / 200.0))
	_verifier(["arc", "arbalete", "baton", "cuirasse"].all(func(id): return comptes.has(id)),
		"d'autres équipements aussi, arc et arbalète compris")
	_tester_equipement_des_coffres()
	var touche := InputEventKey.new()
	touche.physical_keycode = KEY_F
	touche.pressed = true
	if GainsFixes.actif():  # sans hasard : son contenu fixe, pris en entier, puis plus jamais rempli
		await _tester_sans_hasard(coffres[0], touche)
	else:
		_tester_jamais_deux(coffres)
		var moi: Node3D = current_scene.get_node("Player")
		var butin: Node = current_scene.get_node("ButinJoueur")
		var coffre: Node3D = coffres[0]
		coffre.butin = {"id": "hache", "rarete": "legendaire", "quantite": 1}
		moi.global_position = coffre.global_position + Vector3(2.5, 0.2, 0)
		for i in 3:
			await physics_frame
			await process_frame
		_verifier(coffre.get_node("SigneButin/Invite").visible, "à portée : « %s »" % coffre.get_node("SigneButin/Invite").text)
		butin._unhandled_input(touche)
		var haches := func() -> int:  # sa tendance se tire au sort
			return joueur.inventaire.cases().filter(func(pile: Dictionary) -> bool: return pile.get("cle", "").begins_with("hache:legendaire")).size()
		_verifier(haches.call() == 1 and coffre.butin.is_empty() and not coffre.has_node("SigneButin"),
			"F : la hache légendaire est dans le sac, le coffre est vide")
		var avant: int = joueur.inventaire.pieces
		butin._unhandled_input(touche)
		_verifier(joueur.inventaire.pieces == avant and haches.call() == 1, "un coffre vide ne redonne rien")
		coffre.remplir()
		coffre.butin = {"id": "lingot_or", "rarete": "commun", "quantite": 300}
		butin._unhandled_input(touche)
		_verifier(joueur.inventaire.pieces == avant + 300, "lingot : +300 à la bourse")
		coffre.remplir()
		coffre.butin = {"id": "lingot_or", "rarete": "commun", "quantite": 100}
		var camera := root.get_camera_3d()
		camera.global_position = coffre.global_position + Vector3(4.0, 3.0, 0.0)
		camera.look_at(coffre.global_position)
		var sur := camera.unproject_position(coffre.global_position + Vector3(0.0, 0.4, 0.0))
		_verifier(butin.corps_sous(sur) == coffre, "clic droit : le coffre est trouvé sous le curseur")
		butin._sur_clic(sur)
		_verifier(joueur.inventaire.pieces == avant + 400 and coffre.butin.is_empty(), "clic droit : il s'ouvre")
		_verifier(float(Catalogue.reglages_coffres()["remplissage_s"]) == 30.0, "il se remplit à nouveau après 30 s")
		_verifier(joueur.inventaire.places_prises({"potion_vie": 21}) == 2, "potions par piles de 20")
	await _tester_coffres_des_tours(touche)
	await _tester_carte_heritiere()

	print("\nBilan : %d / %d tests réussis" % [_nb - _echecs, _nb])
	quit(1 if _echecs > 0 else 0)
