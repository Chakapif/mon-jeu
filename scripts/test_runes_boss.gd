extends SceneTree
## =============================================================================
## test_runes_boss.gd — Les runes qui punissent les tirs de loin
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_runes_boss.gd
##
## Cethiel et Vorndrak sur la carte d'essai : les flèches de loin allument les
## runes, l'épée et les sorts non, la cinquième lance une salve qui s'esquive, et
## s'approcher les éteint. Rien sur la carte de jeu ni sur Jeanzantest.

const PLACE := Vector3(30.0, 0.0, -20.0)

var _echecs := 0
var _scene: Node
var _joueur: CharacterBody3D
var _combat: Node
var _boss: Node3D
var _donnees: Node
var _personnage: Personnage


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Runes des boss ===")
	var jeu: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(jeu)
	current_scene = jeu
	await _images(5)
	_verifier(not Catalogue.systeme_actif("runes_boss"), "carte de jeu : système éteint")
	jeu.free()
	Catalogue.choisir_reglages("essai+jeanzantest")
	_verifier(not Catalogue.systeme_actif("runes_boss"), "Jeanzantest : système éteint")

	_scene = load("res://scenes/essai.tscn").instantiate()
	for nom: String in ["EvenementManche", "BulleEnnemis", "Ennemis", "BossDragon"]:
		var noeud := _scene.find_child(nom, true, false)
		if noeud != null:
			noeud.free()
	root.add_child(_scene)
	current_scene = _scene
	# La salve qui suit le héros a son test : test_duel_dragons.gd, « parade ». Après la carte,
	# qui relit ses réglages.
	Catalogue.forcer_systeme("runes_a_parer", false)
	await _images(60)
	_joueur = get_first_node_in_group("joueur")
	_joueur.set_physics_process(false)
	_combat = _joueur.get_node("CombatJoueur")
	_donnees = root.get_node("Joueur")
	_personnage = _donnees.personnage

	# Vorndrak attend son tour : ni piqué, ni mur de feu pendant le reste.
	get_first_node_in_group("dragon_combat").get_node("../Attaques").set_physics_process(false)

	_boss = load("res://scenes/boss.tscn").instantiate()
	_boss.position = _au_sol(PLACE)
	_scene.add_child(_boss)
	await _images(5)
	_boss.set_physics_process(false)  # il ne bouge pas, on ne regarde que les runes
	_boss.etat = _boss.Etat.ATTAQUE
	_verifier(_boss.get_node_or_null("Runes") != null, "Cethiel a ses runes")
	await _tirs_et_epee()
	await _salve_et_esquive(_boss, 15.0)
	await _approche(_boss)
	await _dragon_volant()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


# De vraies flèches, de vrais sorts, de vrais coups d'épée.
func _tirs_et_epee() -> void:
	var runes: Node3D = _boss.get_node("Runes")
	_prendre("arc")
	await _placer(15.0)
	await _lancer_et_attendre("tir_puissant")
	_verifier(runes.visible and runes.allumees >= 1, "à l'arc, à 15 m : une rune par flèche (%d)" % runes.allumees)
	for sort: String in ["boule_de_feu", "lancer_poignards", "foudre"]:
		await _placer(15.0)
		_prendre("epee")
		await _images(60)
		runes.allumees = 0
		var pv: int = _boss.personnage.obtenir_pv()
		await _lancer_et_attendre(sort)
		_verifier(_boss.personnage.obtenir_pv() < pv and runes.allumees == 0, "%s : touche, sans allumer de rune" % sort)
	await _placer(0.8)
	runes.allumees = 0
	var avant: int = _boss.personnage.obtenir_pv()
	await _lancer_et_attendre("coup_puissant")
	_verifier(_boss.personnage.obtenir_pv() < avant and runes.allumees == 0, "l'épée touche, sans allumer de rune")
	_prendre("arc")
	await _placer(4.0)
	runes.allumees = 0
	await _lancer_et_attendre("tir_puissant")
	_verifier(runes.allumees == 0, "à l'arc, à 4 m : aucune rune")
	_prendre("epee")
	_joueur.get_node("Ciblage").choisir(null)


func _salve_et_esquive(porteur: Node3D, loin: float) -> void:
	var runes: Node3D = porteur.get_node("Runes")
	for maniere: String in ["immobile", "tout droit", "esquive"]:
		await _placer(loin, porteur)
		runes._oublier()
		var allure := Vector3.ZERO if maniere == "immobile" else Vector3(8.0, 0.0, 0.0)
		for i in 60:
			await _courir(allure)
		var resultat := []
		runes.salve_jugee.connect(func(touche: bool) -> void: resultat.append(touche), CONNECT_ONE_SHOT)
		for n in 5:
			if n == 4:
				_verifier(runes.allumees == 4 and not runes.salve_en_cours(), "quatre runes : pas encore de salve")
			runes.sur_tir(porteur, "auto_attaque")
		_verifier(runes.salve_en_cours(), "la cinquième lance la salve")
		var pv := _personnage.obtenir_pv()
		var images := 0
		while resultat.is_empty() and images < 180:
			images += 1
			# Il voit la zone 0,35 s, puis part à l'opposé.
			await _courir(-allure if maniere == "esquive" and images > 21 else allure)
		_verifier(absf(images / 60.0 - float(runes._reglages["annonce_s"])) < 0.1, "annoncée %.2f s avant" % (images / 60.0))
		var perdus := float(pv - _personnage.obtenir_pv()) / _personnage.obtenir_pv_max()
		var doit := maniere != "esquive"
		_verifier(resultat == [doit] and (perdus > 0.1) == doit, "joueur %s : %s, %d %% de sa vie" % [
			maniere, "touché" if doit else "indemne", roundi(perdus * 100.0)])
		_verifier(_personnage.est_vivant() and runes.allumees == 0, "jamais mortelle à pleine vie, puis tout s'éteint")


func _approche(porteur: Node3D) -> void:
	var runes: Node3D = porteur.get_node("Runes")
	await _placer(15.0, porteur)
	for n in 4:
		runes.sur_tir(porteur, "auto_attaque")
	await _images(60)
	_verifier(runes.allumees == 4, "de loin, elles restent allumées")
	await _placer(3.0, porteur)
	var pas := float(runes._reglages["extinction_s"])
	await _images(int(pas * 60.0) + 3)
	_verifier(runes.allumees in [2, 3], "de près, elles s'éteignent une à une (%d)" % runes.allumees)
	await _images(int(pas * 60.0) * 4)
	_verifier(runes.allumees == 0, "puis toutes")


func _dragon_volant() -> void:
	var combat := get_first_node_in_group("dragon_combat")
	_verifier(combat != null and is_instance_valid(combat.cible), "le dragon volant est là")
	var cible: Node3D = combat.cible
	var runes: Node3D = cible.get_node_or_null("Runes")
	_verifier(runes != null, "il a ses runes")
	combat.set_physics_process(false)
	combat.get_node("../Attaques").set_physics_process(false)
	cible.touchable = true
	cible.toujours_ciblable = true
	# Posé au sol : la même règle que Cethiel.
	cible.au_sol = true
	cible.global_position = _au_sol(PLACE + Vector3(0.0, 0.0, 40.0))
	_boss.etat = _boss.Etat.REPOS
	await _salve_et_esquive(cible, 15.0)
	# En vol : la distance se compte en hauteur aussi, et le contact est plus près.
	cible.au_sol = false
	cible.global_position = _joueur.global_position + Vector3(0.0, 20.0, 0.0)
	runes._oublier()
	runes.sur_tir(cible, "auto_attaque")
	_verifier(runes.allumees == 1, "20 m au-dessus : une rune s'allume")
	cible.global_position = _joueur.global_position + Vector3(0.0, 1.0, 5.0)
	runes.sur_tir(cible, "auto_attaque")
	_verifier(runes.allumees == 1, "au contact en vol : aucune")
	await _images(60)
	_verifier(runes.allumees == 0, "voler près de lui les éteint")


# --- Outils --------------------------------------------------------------------

# À tant de mètres du bord du corps, face à lui, bien en vue, en pleine forme.
func _placer(bord: float, porteur: Node3D = null) -> void:
	if porteur == null:
		porteur = _boss
	_personnage.restaurer_tout()
	for angle: float in [0.0, 0.5, -0.5, 1.0, -1.0, 1.5, -1.5, 2.2, -2.2, PI]:
		var sens := Vector3.BACK.rotated(Vector3.UP, angle)
		var loin: float = porteur.rayon_corps + bord
		for i in 8:
			_joueur.global_position = _au_sol(porteur.global_position + sens * loin)
			loin += bord - porteur.distance_bord(_joueur.global_position)
		_joueur.cap = atan2(-sens.x, -sens.z)
		_joueur.velocity = Vector3.ZERO
		await _images(5)
		if _combat._en_vue(porteur):
			break
	await _images(20)


func _prendre(arme: String) -> void:
	if _personnage.equipement.obtenir("arme") != arme and not _donnees.inventaire.possede(arme):
		_donnees.inventaire.ramasser(arme)
	if not _donnees.equiper("arme", arme):
		_verifier(false, "%s en main" % arme)


func _lancer_et_attendre(sort: String) -> void:
	_joueur.get_node("Ciblage").choisir(_boss)
	_personnage.restaurer_tout()
	var parti := false
	for i in 120:
		parti = _combat.lancer(sort)
		if parti:
			break
		await physics_frame
	if not parti:
		print("  %s refusé : %s" % [sort, _combat._refus_de_visee(_boss, Catalogue.obtenir_capacite(sort))])
	await _images(210)


func _courir(allure: Vector3) -> void:
	_joueur.velocity = Vector3(allure.x, 0.0 if _joueur.is_on_floor() else _joueur.velocity.y - 0.3, allure.z)
	_joueur.move_and_slide()
	await physics_frame


func _au_sol(point: Vector3) -> Vector3:
	var touche := root.get_world_3d().direct_space_state.intersect_ray(
		PhysicsRayQueryParameters3D.create(point + Vector3.UP * 20.0, point + Vector3.DOWN * 20.0, 1, [_joueur.get_rid()]))
	return touche.get("position", point) + Vector3.UP * 0.1


func _images(nombre: int) -> void:
	for i in nombre:
		await physics_frame


func _verifier(ok: bool, texte: String) -> void:
	print(("  [OK] " if ok else "  [ECHEC] ") + texte)
	if not ok:
		_echecs += 1
