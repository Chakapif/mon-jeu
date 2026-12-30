extends SceneTree

const Calques := preload("res://scripts/calques.gd")
const Projectile := preload("res://scripts/projectile.gd")
## =============================================================================
## test_cible_dragon.gd — Dragon vert toujours ciblable, cible jamais perdue
## =============================================================================
##   godot --headless --path . --fixed-fps 60 -s res://scripts/test_cible_dragon.gd
##
## Sur la carte d'essai. Code de sortie 1 si un test échoue.

var _scene: Node
var _joueur: CharacterBody3D
var _combat: Node
var _ciblage: Node
var _dragon: Node
var _attaques: Node
var _camera := Camera3D.new()
var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	Catalogue.choisir_reglages("essai")
	root.get_node("Joueur").relire_donnees()  # la carte ne le refera pas : ses réglages sont déjà là
	Catalogue.forcer_systeme("duel_dragons", false)  # la mécanique d'origine ; à deux : test_duel_dragons.gd
	_scene = load("res://scenes/essai.tscn").instantiate()
	root.add_child(_scene)
	var bulle := _scene.get_node_or_null("BulleEnnemis")
	if bulle != null:
		bulle.set_physics_process(false)
	_joueur = _scene.get_node("Player")
	_combat = _joueur.get_node("CombatJoueur")
	_ciblage = _joueur.get_node("Ciblage")
	_scene.add_child(_camera)
	await _attendre(1.0)
	_attaques = get_first_node_in_group("dragon_attaques")
	# Sur la carte d'essai il n'est pas là avant la manche 10 : on le présente.
	await get_first_node_in_group("evenement_manche")._presenter("dragon_volant", true)
	await _attendre(1.0)
	_attaques.reprendre(100000.0)
	_dragon = get_first_node_in_group("evenement_manche")._acteur("dragon_volant").get_node("Combat")
	await _cycle()
	await _sorts()
	await _distances()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


# Un rocher entre le tir et le dragon : posé, le sort s'y arrête ; en vol, non.
func _decor() -> void:
	var cible: CharacterBody3D = _dragon.cible
	var chemin: Node = _dragon.get_parent()
	var combat_dragon: Node = get_first_node_in_group("dragon_combat")
	var figes: Array[Node] = [cible, _dragon, chemin, combat_dragon]
	for n in figes:
		n.set_process(false)
		n.set_physics_process(false)
	cible.touchable = true
	var plancher_avant: int = cible.plancher  # la suite du test s'en sert
	cible.plancher = 0
	var depart := Vector3(0.0, 300.0, 0.0)  # en plein ciel : rien d'autre autour
	cible.global_position = depart + Vector3(0.0, 0.0, -20.0)
	var rocher := StaticBody3D.new()
	var forme := CollisionShape3D.new()
	var boite := BoxShape3D.new()
	boite.size = Vector3(30.0, 30.0, 1.0)
	forme.shape = boite
	rocher.add_child(forme)
	rocher.collision_layer = Calques.DECOR
	_scene.add_child(rocher)
	rocher.global_position = depart + Vector3(0.0, 0.0, -10.0)
	for pose in [true, false]:
		_dragon.reprendre_vie()
		cible.au_sol = pose
		var avant: int = cible.personnage.obtenir_pv()
		var tir := Projectile.new()
		tir.cible = cible
		tir.vitesse = 30.0
		tir.portee = 40.0
		tir.degats = 10
		_scene.add_child(tir)
		tir.global_position = depart + Vector3.UP
		await _attendre(1.5)
		_verifier((cible.personnage.obtenir_pv() == avant) == pose,
				"posé derrière un rocher : le sort est arrêté" if pose
				else "en vol derrière un rocher : le sort passe")
	rocher.queue_free()
	cible.plancher = plancher_avant
	cible.au_sol = false
	for n in figes:
		n.set_process(true)
		n.set_physics_process(true)


# La cible tient pendant un piqué entier : vol, descente, sol, décollage.
func _cycle() -> void:
	_ciblage.choisir(_dragon.cible)
	_attaques.lancer_pique()
	await _attendre(1.5)
	# Hors de la zone rouge : mourir rechargerait la carte.
	_joueur.global_position = _attaques._sol(_joueur.global_position + Vector3(14.0, 20.0, 0.0))
	var perdue := 0
	var au_sol := false
	for i in 40:
		await _attendre(0.5)
		_personnage().restaurer_tout()
		au_sol = au_sol or _attaques.est_au_sol()
		if _ciblage.cible_actuelle() != _dragon.cible:
			perdue += 1
	_verifier(perdue == 0 and au_sol, "cible gardée pendant un piqué complet (perdue %d fois)" % perdue)
	_attaques.annuler()
	_attaques.attente = 100000.0


func _sorts() -> void:
	var cible: CharacterBody3D = _dragon.cible
	var portee: float = Catalogue.obtenir_capacite("boule_de_feu")["portee"]
	await _attendre(2.0)
	# Clic à 60 m de haut.
	var pied := _sous_le_dragon()
	_camera.global_position = pied + Vector3(0.0, 2.0, 40.0)
	cible.set_process(false)
	_dragon.set_physics_process(false)
	var chemin: Node = _dragon.get_parent()
	chemin.set_process(false)
	cible.global_position = pied + Vector3.UP * 60.0
	_camera.current = true
	_camera.look_at(cible.global_position + Vector3.UP)
	await _attendre(0.1)
	_ciblage.choisir(null)
	_ciblage.choisir(_ciblage.ennemi_sous(_camera.unproject_position(
			cible.global_position + Vector3.UP) + Vector2(38.0, 0.0)))
	_verifier(_ciblage.cible_actuelle() == cible, "clic à 38 pixels, dragon à 60 m de haut")
	var mana: int = _personnage().obtenir_mana()
	var parti: bool = _combat.lancer("boule_de_feu")
	_verifier(not parti and _personnage().obtenir_mana() == mana
			and _combat.recharge_restante("boule_de_feu") == 0.0,
			"à %.0f m : refusé, sans mana ni recharge" % cible.distance_reelle(_joueur.global_position))
	chemin.set_process(true)
	_dragon.set_physics_process(true)
	# Tirs sur le dragon en vol, depuis le sol, à portée.
	var tirs := 0
	var touches := 0
	var hauteur := 0.0
	for i in 60:
		if tirs >= 12:
			break
		await _attendre(1.0)
		_joueur.global_position = _sous_le_dragon()
		_personnage().restaurer_tout()
		_dragon.reprendre_vie()
		cible = _dragon.cible
		_ciblage.choisir(cible)
		if cible.distance_reelle(_joueur.global_position) > portee:
			continue
		var avant: int = cible.personnage.obtenir_pv()
		var haut: float = cible.global_position.y - _joueur.global_position.y
		if not _combat.lancer("boule_de_feu"):
			continue
		tirs += 1
		hauteur = maxf(hauteur, haut)
		var au_lancement: float = cible.distance_reelle(_joueur.global_position)
		var au_depart := -1.0  # reste à -1 si l'incantation est annulée
		while _combat.incante():
			au_depart = cible.distance_reelle(_joueur.global_position)
			await _attendre(0.05)
		if _combat.recharge_restante("boule_de_feu") == 0.0:
			au_depart = -1.0
		# Jusqu'au bout : tout le trajet de la boule.
		for image in 150:
			await _attendre(0.1)
			if image > 30 and get_nodes_in_group("projectiles_joueur").is_empty():
				break
		var issue := "annulé"
		if cible.personnage.obtenir_pv() < avant:
			touches += 1
			issue = "touché"
		elif au_depart >= 0.0:
			issue = "perdu en route"
		print("tir %d : %.0f m au lancement, %.0f m au départ, %s" % [tirs, au_lancement, au_depart, issue])
	_verifier(tirs > 0 and touches >= tirs * 0.9,
			"tirs sur le dragon en vol : %d touchés sur %d (jusqu'à %.0f m de haut, portée %.0f m)"
			% [touches, tirs, hauteur, portee])
	await _decor()
	# Au palier, le coup ne baisse plus la vie.
	cible.personnage.definir_pv(cible.plancher)
	cible.subir_degats(100)
	_verifier(cible.personnage.obtenir_pv() == cible.plancher and cible.plancher > 0,
			"au palier (%d) la vie ne baisse plus" % cible.plancher)
	_dragon.reprendre_vie()
	# Pendant la scène : ciblable, pas blessable.
	var evenement := get_first_node_in_group("evenement_manche")
	evenement._en_cours = true
	await _attendre(0.2)
	_verifier(not cible.touchable and _ciblage.cible_actuelle() == cible,
			"pendant la scène : cible gardée, rien ne le blesse")
	evenement._en_cours = false
	# Temps à portée pour un joueur au bord du lac.
	var bord: Vector3 = _attaques._sol(_attaques._bord_du_lac(_joueur.global_position) + Vector3.UP * 30.0)
	var a_portee := 0
	for i in 120:
		await _attendre(0.5)
		if cible.distance_reelle(bord) <= portee:
			a_portee += 1
	print("au bord du lac %v : à moins de %.0f m pendant %.1f s sur 60 s de vol en cercle"
			% [bord, portee, a_portee * 0.5])


func _distances() -> void:
	# Sur un plateau en plein ciel, loin du décor.
	var sol := StaticBody3D.new()
	var forme := CollisionShape3D.new()
	var boite := BoxShape3D.new()
	boite.size = Vector3(4.0, 1.0, 4.0)
	forme.shape = boite
	sol.add_child(forme)
	_scene.add_child(sol)
	sol.global_position = Vector3(0.0, 199.5, 0.0)
	_joueur.global_position = Vector3(0.0, 200.05, 0.0)
	_ciblage.choisir(null)
	var ennemi: CharacterBody3D = load("res://scenes/ennemi.tscn").instantiate()
	ennemi.id_pnj = "squelette_guerrier"
	_scene.add_child(ennemi)
	ennemi.set_physics_process(false)
	for d in [80.0, 150.0]:
		ennemi.global_position = _joueur.global_position + Vector3(0.0, 0.0, -d)
		_camera.global_position = _joueur.global_position + Vector3(0.0, 3.0, 4.0)
		_camera.look_at(ennemi.global_position + Vector3.UP)
		_camera.current = true
		await _attendre(0.2)
		_ciblage.choisir(null)
		_ciblage.choisir(_ciblage.ennemi_sous(_camera.unproject_position(
				ennemi.global_position + Vector3.UP)))
		_verifier(_ciblage.cible_actuelle() == ennemi, "clic à %.0f m" % d)
	ennemi.global_position = _joueur.global_position + Vector3(0.0, 0.0, -300.0)
	await _attendre(0.3)
	ennemi.global_position = _joueur.global_position + Vector3(0.0, 0.0, -10.0)
	await _attendre(0.3)
	_verifier(_ciblage.cible_actuelle() == ennemi, "gardée en s'éloignant à 300 m puis en revenant")
	_ciblage.choisir(null)
	ennemi.global_position = _joueur.global_position + Vector3(0.0, 0.0, -55.0)
	_camera.look_at(ennemi.global_position + Vector3.UP)
	await _attendre(2.2)
	_ciblage.changer_de_cible()
	_verifier(_ciblage.cible_actuelle() == ennemi, "Tab à 55 m")
	# Coût avec 20 ennemis de plus.
	for i in 20:
		var autre: CharacterBody3D = load("res://scenes/ennemi.tscn").instantiate()
		autre.id_pnj = "squelette_guerrier"
		_scene.add_child(autre)
		autre.set_physics_process(false)
		autre.global_position = _joueur.global_position + Vector3(i - 10.0, 0.0, -30.0)
	await _attendre(0.2)
	var debut := Time.get_ticks_usec()
	for i in 1000:
		_ciblage._process(0.016)
	var par_image := (Time.get_ticks_usec() - debut) / 1000.0
	debut = Time.get_ticks_usec()
	for i in 100:
		_ciblage.changer_de_cible()
	print("20 ennemis : %.3f ms de ciblage par image, %.3f ms par appui sur Tab"
			% [par_image / 1000.0, (Time.get_ticks_usec() - debut) / 100000.0])
	_verifier(par_image < 100.0, "le suivi de la cible ne coûte rien (%.0f µs par image)" % par_image)


func _sous_le_dragon() -> Vector3:
	var corps: Vector3 = _dragon.cible.global_position
	return _attaques._sol(Vector3(corps.x, corps.y, corps.z)) + Vector3.UP * 0.1


func _personnage() -> Personnage:
	return root.get_node("Joueur").personnage


func _verifier(ok: bool, texte: String) -> void:
	print("[OK] " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _attendre(duree: float) -> void:
	await create_timer(duree, true, true).timeout
