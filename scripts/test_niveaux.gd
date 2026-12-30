extends SceneTree
## =============================================================================
## test_niveaux.gd — Table des niveaux, expérience, ennemis, sauvegarde
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_niveaux.gd

const Joueur := preload("res://scripts/joueur.gd")
const Sauvegarde := preload("res://scripts/sauvegarde.gd")

## Fichier à part : les tests ne touchent jamais à la partie du joueur.
const CHEMIN_TEST := "user://test_niveaux_sauvegarde.json"

var _nb_tests := 0
var _nb_echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Tests des niveaux ===")
	_tester_table()
	_tester_experience()
	_tester_gains()
	_tester_niveaux_donnes()
	_tester_sauvegarde()
	await _tester_en_jeu()
	print("Bilan : %d / %d tests réussis" % [_nb_tests - _nb_echecs, _nb_tests])
	quit(1 if _nb_echecs > 0 else 0)


func _verifier(condition: bool, intitule: String) -> void:
	_nb_tests += 1
	if not condition:
		_nb_echecs += 1
	print("[OK]    " if condition else "[ECHEC] ", intitule)


func _tester_table() -> void:
	var table := Catalogue.lister_niveaux()
	_verifier(table.size() == 60 and Catalogue.niveau_max() == 60, "table : %d lignes" % table.size())
	var sans_trou := true
	var croissants := true
	for i in table.size():
		sans_trou = sans_trou and table[i]["niveau"] == i + 1
		croissants = croissants and (i == 0 or table[i]["seuil"] > table[i - 1]["seuil"])
	_verifier(sans_trou, "niveaux 1 à %d sans trou" % table.size())
	_verifier(table[0]["seuil"] == 0 and croissants, "seuils partant de 0, strictement croissants")
	_verifier(table.all(func(p): return p.gain_pv >= 0 and p.gain_mana >= 0 and p.gain_degats >= 0),
		"gains de PV, mana et dégâts jamais négatifs")
	var squelette := Catalogue.obtenir_pnj("squelette_guerrier")
	_verifier(squelette["niveaux_donnes"] >= 0 and squelette["experience_donnee"] >= 0
		and squelette["niveaux_donnes"] + squelette["experience_donnee"] > 0,
		"squelette : %d niveau(x) et %d d'expérience par mort" % [
		squelette["niveaux_donnes"], squelette["experience_donnee"]])


func _etat(p: Personnage) -> String:
	return "niveau %d, expérience %d / %d" % [
		p.obtenir_niveau(), p.obtenir_experience(), p.obtenir_experience_requise()]


# Les montants attendus viennent de la table : la courbe, les gains et
# l'expérience par ennemi sont des réglages, pas des règles.
func _seuil(niveau: int) -> int:
	return Catalogue.obtenir_palier(niveau)["seuil"]


## Ce que la mort de [param ennemi] doit donner à [param p].
func _tuer_en_theorie(p: Personnage, ennemi: Node) -> void:
	p.gagner_niveaux(ennemi.niveaux_donnes)
	p.ajouter_experience(ennemi.experience_donnee)


func _meme(a: Personnage, b: Personnage) -> bool:
	return a.obtenir_niveau() == b.obtenir_niveau() and a.obtenir_experience() == b.obtenir_experience()


func _tester_experience() -> void:
	var p := Personnage.new()
	var montees: Array[int] = []
	p.niveau_monte.connect(func(n): montees.append(n))
	p.ajouter_experience(_seuil(2) - 1)
	_verifier(p.obtenir_niveau() == 1 and p.obtenir_experience() == _seuil(2) - 1 and montees.is_empty(),
		"%d gagnés : %s" % [_seuil(2) - 1, _etat(p)])
	p.ajouter_experience(1)
	_verifier(p.obtenir_niveau() == 2 and p.obtenir_experience() == 0, "seuil atteint pile : " + _etat(p))
	var surplus := (_seuil(5) - _seuil(4)) / 2
	var gros := _seuil(4) - _seuil(2) + surplus
	p.ajouter_experience(gros)
	_verifier(p.obtenir_niveau() == 4 and p.obtenir_experience() == surplus and montees == [2, 3, 4],
		"%d d'un coup : %s, montées %s" % [gros, _etat(p), montees])
	p.ajouter_experience(-10)
	p.ajouter_experience(0)
	_verifier(p.obtenir_experience() == surplus, "gain nul ou négatif ignoré")

	var maxi_niveau := Catalogue.niveau_max()
	p.ajouter_experience(_seuil(maxi_niveau) + 1000000)
	_verifier(p.obtenir_niveau() == maxi_niveau and p.obtenir_experience() == 0
		and p.obtenir_experience_requise() == 0 and montees.back() == maxi_niveau,
		"gain énorme : arrêt à " + _etat(p))
	var nb := montees.size()
	p.ajouter_experience(500)
	_verifier(p.obtenir_niveau() == maxi_niveau and p.obtenir_experience() == 0 and montees.size() == nb,
		"au maximum, 500 de plus : " + _etat(p))
	p.definir_niveau(999)
	_verifier(p.obtenir_niveau() == maxi_niveau, "definir_niveau(999) borné à %d" % p.obtenir_niveau())


func _tester_niveaux_donnes() -> void:
	var p := Personnage.new()
	var montees: Array[int] = []
	p.niveau_monte.connect(func(n): montees.append(n))
	var surplus := mini(_seuil(2), _seuil(5) - _seuil(4)) / 2
	p.ajouter_experience(surplus)
	p.gagner_niveaux(3)
	_verifier(p.obtenir_niveau() == 4 and p.obtenir_experience() == surplus and montees == [2, 3, 4],
		"3 niveaux donnés : %s, montées %s" % [_etat(p), montees])
	p.definir_niveau(59)
	p.ajouter_experience((_seuil(60) - _seuil(59)) / 2)
	montees.clear()
	p.gagner_niveaux(5)
	_verifier(p.obtenir_niveau() == 60 and p.obtenir_experience() == 0
		and p.obtenir_experience_requise() == 0 and montees == [60],
		"5 niveaux depuis le 59 : " + _etat(p))
	p.gagner_niveaux(1)
	_verifier(p.obtenir_niveau() == 60 and montees == [60], "au niveau 60, rien ne bouge")


## Change la table en mémoire seulement, puis la relit.
func _tester_gains() -> void:
	var origine: int = Catalogue.obtenir_palier(2)["gain_pv"]
	for niveau in [2, 3]:
		var palier := Catalogue.obtenir_palier(niveau)
		palier["gain_pv"] = 7
		palier["gain_mana"] = 3
		palier["gain_degats"] = 2
	var p := Personnage.new("Essai", 1, 100, 50)
	p.ajouter_experience(_seuil(3))
	_verifier(p.obtenir_niveau() == 3 and p.obtenir_pv_max() == 114 and p.obtenir_mana_max() == 56,
		"gains non nuls, 2 niveaux : PV max 100 -> %d, mana max 50 -> %d" % [
		p.obtenir_pv_max(), p.obtenir_mana_max()])
	Catalogue.recharger()
	_verifier(Catalogue.obtenir_palier(2)["gain_pv"] == origine, "table d'origine rechargée")


func _tester_sauvegarde() -> void:
	var sauvegarde := Sauvegarde.new()
	sauvegarde.chemin = CHEMIN_TEST
	var joueur := Joueur.new()
	var surplus := (_seuil(4) - _seuil(3)) / 4
	joueur.personnage.ajouter_experience(_seuil(3) + surplus)
	_verifier(sauvegarde.sauvegarder(Vector3.ZERO, joueur), "sauvegarde écrite")
	var relu := Joueur.new()
	var resultat := sauvegarde.charger(relu)
	_verifier(resultat["reussite"] and relu.personnage.obtenir_niveau() == 3
		and relu.personnage.obtenir_experience() == surplus,
		"aller-retour : %s -> %s" % [_etat(joueur.personnage), _etat(relu.personnage)])

	for version in [1, 2]:
		var fichier := FileAccess.open(CHEMIN_TEST, FileAccess.WRITE)
		fichier.store_string(JSON.stringify({"version": version,
			"joueur": {"personnage": {"nom": "Vétéran", "niveau": 4}}}))
		fichier.close()
		# Le joueur a déjà de l'expérience : elle ne doit pas rester.
		var ancien := Joueur.new()
		ancien.personnage.ajouter_experience(60)
		_verifier(sauvegarde.charger(ancien)["reussite"] and ancien.personnage.obtenir_niveau() == 4
			and ancien.personnage.obtenir_experience() == 0,
			"version %d convertie : %s" % [version, _etat(ancien.personnage)])
		ancien.free()

	DirAccess.remove_absolute(CHEMIN_TEST)
	joueur.free()
	relu.free()
	sauvegarde.free()


func _tester_en_jeu() -> void:
	var p: Personnage = root.get_node("Joueur").personnage
	var scene: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	await process_frame
	var ennemis := scene.get_node("Ennemis").get_children()

	var attendu := Personnage.new()  # suit le joueur, d'après ce que vaut chaque mort
	var e: Node = ennemis[0]
	e.subir_degats(1)
	_verifier(_meme(p, attendu), "ennemi blessé : " + _etat(p))
	var avant := _etat(p)
	_tuer_en_theorie(attendu, e)
	e.subir_degats(e.pv_max)
	_verifier(not e.est_vivant() and _meme(p, attendu), "ennemi tué : %s -> %s" % [avant, _etat(p)])
	e.subir_degats(100)
	e.personnage.modifier_pv(-1)  # le modèle réémet 0 PV
	_verifier(_meme(p, attendu), "le même corps ne redonne rien")

	# Un ennemi apparu en cours de partie compte aussi.
	var nouveau: Node = load("res://scenes/ennemi.tscn").instantiate()
	scene.get_node("Ennemis").add_child(nouveau)
	nouveau.subir_degats(nouveau.pv_max)
	_tuer_en_theorie(attendu, nouveau)
	_verifier(_meme(p, attendu),
		"ennemi apparu ensuite, tué : %s -> %s" % [avant, _etat(p)])

	await _tester_capacites(scene, p, ennemis)
	await _tester_mort(scene, p)
	Catalogue.recharger()
	scene.free()


## Kills au coup puissant et aux poignards, puis bonus de dégâts sur les deux.
func _tester_capacites(scene: Node, p: Personnage, ennemis: Array) -> void:
	var combat: Node = scene.get_node("Player/CombatJoueur")
	for ennemi in scene.get_node("Ennemis").get_children():
		ennemi.set_physics_process(false)  # ils ne bougent plus, mais restent touchables
	var gains: Array[int] = []
	p.niveau_monte.connect(func(n): gains.append(n))
	var theorie: Array[int] = []
	var essais := [["coup_puissant", 1.5, ennemis[1]], ["lancer_poignards", 6.0, ennemis[2]]]

	for essai in essais:
		var cible: Node = essai[2]
		cible.personnage.definir_pv(10)
		gains.clear()
		var reference := Personnage.new()
		reference.definir_niveau(p.obtenir_niveau())
		reference.ajouter_experience(p.obtenir_experience())
		theorie.clear()
		reference.niveau_monte.connect(func(n): theorie.append(n))
		_tuer_en_theorie(reference, cible)
		await _lancer_sur(scene, essai[0], cible, essai[1])
		var tue: bool = not cible.est_vivant()
		cible.subir_degats(100)
		await _lancer_sur(scene, essai[0], cible, essai[1])
		_verifier(tue and gains == theorie,
			"tué par %s : niveaux gagnés %s (une seule fois)" % [essai[0], gains])


	# Une valeur non nulle, au niveau 2 de la table, pour la frappe et le projectile.
	Catalogue.obtenir_palier(2)["gain_degats"] = 4
	p.definir_niveau(2)
	var survivant: Node = ennemis[3]
	for essai in essais:
		survivant.personnage.definir_pv(survivant.pv_max)
		await _lancer_sur(scene, essai[0], survivant, essai[1])
		var base: int = Catalogue.obtenir_capacite(essai[0])["degats"]
		var retire: int = survivant.pv_max - survivant.personnage.obtenir_pv()
		# Le bonus est la somme des gains de tous les niveaux atteints.
		var bonus: int = Catalogue.obtenir_palier(1)["gain_degats"] + 4
		_verifier(combat.bonus_degats == bonus and retire == base + bonus,
			"gain de dégâts +%d, %s : %d au lieu de %d" % [bonus, essai[0], retire, base])


## Mort dans la vraie scène : c'est retour_au_spawn.gd qui ramène le joueur,
## et il ne doit rien lui faire perdre.
func _tester_mort(scene: Node, p: Personnage) -> void:
	var joueur: Node3D = scene.get_node("Player")
	var depart: Vector3 = scene.get_node("SpawnPoint").global_position
	p.definir_niveau(3)
	p.ajouter_experience((_seuil(4) - _seuil(3)) / 2)
	var avant := [p.obtenir_niveau(), p.obtenir_experience(), p.obtenir_pv_max(), p.obtenir_mana_max()]
	var etat_avant := _etat(p)
	joueur.global_position = depart + Vector3(0.0, 0.0, -10.0)
	p.definir_pv(0)
	for i in 10:
		await physics_frame
	var apres := [p.obtenir_niveau(), p.obtenir_experience(), p.obtenir_pv_max(), p.obtenir_mana_max()]
	_verifier(p.est_vivant() and joueur.global_position.distance_to(depart) < 1.0 and apres == avant,
		"mort puis retour au départ, rien de perdu : %s -> %s" % [etat_avant, _etat(p)])


func _lancer_sur(scene: Node, id: String, cible: Node3D, distance: float) -> void:
	var joueur: Node3D = scene.get_node("Player")
	var combat: Node = joueur.get_node("CombatJoueur")
	root.get_node("Joueur").personnage.restaurer_tout()
	cible.global_position = joueur.global_position + Vector3(0.0, 0.0, -distance)
	for i in 10:
		await physics_frame
	combat._recharges.clear()
	_verifier(combat.lancer(id), "%s lancé" % id)
	for i in 2 * Engine.physics_ticks_per_second:
		await physics_frame
