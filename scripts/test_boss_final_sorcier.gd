extends SceneTree
## Tests headless du Sorcier dans le Néant (ombre, vide, néant).
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_boss_final_sorcier.gd
## Le combat final n'est pas lancé : une dalle, des punitions, un Sorcier. Chaque
## attaque est demandée à la main, sauf dans « Le rythme », où il joue seul.

const Cartes := preload("res://scripts/cartes.gd")
const DalleNeant := preload("res://scripts/boss_final/ossature/dalle_neant.gd")
const Fantomes := preload("res://scripts/boss_final/ossature/fantomes.gd")
const Dalle := preload("res://scripts/gestes/dalle.gd")
const SORCIER := "res://scenes/boss_final/sorcier/sorcier.tscn"
const HAUT := Vector3(0.0, 900.0, 0.0)
const JAMAIS := 100000.0

var _echecs := 0
var _joueur: CharacterBody3D
var _combat: Node
var _personnage: Personnage
var _neant: Node3D
var _sorcier: Node3D
var _punitions: Punitions
var _erreurs: Array = []


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, intitule: String) -> void:
	if not condition:
		_echecs += 1
	print(("[OK]    " if condition else "[ECHEC] ") + intitule)


func _images(n: int) -> void:
	for i in n:
		await physics_frame


func _secondes(s: float) -> void:
	await _images(roundi(s * 60.0))


func _lancer() -> void:
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	await _images(60)
	root.get_node("Sauvegarde").actif = false
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)  # mourir rechargerait la carte
	_joueur = current_scene.get_node("Player")
	_combat = _joueur.get_node("CombatJoueur")
	_personnage = root.get_node("Joueur").personnage
	var seuls := OS.get_cmdline_user_args()  # … -- le_regard : ce test seulement
	for nom: String in ["le_terrain", "l_ombre", "ton_ombre", "le_vide", "la_bascule", "le_neant",
			"le_sceau", "le_regard", "la_coupure", "la_vue", "le_rythme", "les_fantomes"]:
		if seuls.is_empty() or nom in seuls:
			await call("_tester_" + nom)
	print("\n%s" % ("TOUT EST OK" if _echecs == 0 else "%d ECHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


## Un combat neuf, à la phase voulue. Rien ne part tout seul.
func _dresser(phase: int, seul := false) -> void:
	if _neant != null:
		_neant.free()
	_personnage.definir_pv_max(100000)
	_personnage.restaurer_tout()
	_combat.interrompre()
	_combat._recharges.clear()
	_neant = DalleNeant.new()
	current_scene.add_child(_neant)
	_neant.global_position = HAUT
	_punitions = Punitions.new()
	_neant.add_child(_punitions)
	_punitions.commencee.connect(func(_j, esprit: String, erreur: String, _m) -> void: _erreurs.append(esprit + "." + erreur))
	_sorcier = (load(SORCIER) as PackedScene).instantiate()
	_neant.add_child(_sorcier)
	_sorcier.preparer([_joueur], 100000, _punitions)
	_sorcier.elements = ReglagesBossFinal.ELEMENTS.slice(0, phase)
	_punitions.acquis = ReglagesBossFinal.ELEMENTS.duplicate()
	_sorcier.touchable = true
	_poser(Vector3(0.0, 0.0, 12.0))
	await _images(5)
	_sorcier.se_battre()
	if not seul:
		_figer()
	_oublier()


func _figer() -> void:
	_sorcier._attente = JAMAIS
	_sorcier._avant_grand = JAMAIS
	_sorcier._avant_bascule = JAMAIS
	_sorcier.reglages = _sorcier.reglages.duplicate(true)
	_sorcier.reglages["deplacement"]["vitesse"] = 0.0


func _oublier() -> void:
	_punitions.tout_lever()
	_erreurs.clear()


## Un point de la dalle, tourné vers le Sorcier.
func _poser(point: Vector3) -> void:
	_joueur.global_position = HAUT + point + Vector3.UP * 0.05
	_joueur.velocity = Vector3.ZERO
	var vers: Vector3 = (_sorcier.global_position if _sorcier != null else HAUT) - _joueur.global_position
	_joueur.cap = atan2(vers.x, vers.z)
	_joueur.knight.rotation.y = _joueur.cap
	_joueur.camera_rig.rotation.y = _joueur.cap + PI
	_joueur.reset_physics_interpolation()


func _parer() -> void:
	_combat._recharges.clear()
	_combat.lancer("blocage")


func _tester_le_terrain() -> void:
	print("\n-- Le terrain --")
	await _dresser(3)
	await _images(20)
	_verifier(_joueur.is_on_floor() and absf(_joueur.global_position.y - HAUT.y) < 0.1, "on marche sur la nouvelle dalle, à la même hauteur")
	_verifier(_neant.collision_layer == 0, "le disque de l'ossature ne porte plus")
	var bas: Dalle = _sorcier.terrain.bas
	var peintes := {}
	for case in bas.cases():
		peintes[bas._images[case].material_override.albedo_color] = true
	_verifier(peintes.size() >= 5, "les secteurs des trois éléments sont peints sur le sol (%d teintes)" % peintes.size())
	# Posé au-dessus d'un trou par le combat : décalé.
	bas.effacer(Dalle.rectangle(Vector3(0.0, 0.0, -18.0), Vector3.RIGHT, 6.0, 6.0))
	_poser(Vector3(0.0, 0.0, -18.0))
	await _images(20)
	_verifier(_joueur.is_on_floor() and _joueur.global_position.distance_to(HAUT + Vector3(0, 0, -18)) < 12.0,
		"posé au-dessus d'un trou : mis à côté")
	# Une bande de 4 m se saute ; de 8 m, non.
	var ici := HAUT + Vector3(0, 0, -10)
	var la := HAUT + Vector3(0, 0, 18)
	bas.effacer(Dalle.rectangle(Vector3.ZERO, Vector3.RIGHT, 4.0, 60.0))
	_verifier(_sorcier.terrain.place_a_portee(la, ici).distance_to(la) < 2.0, "un trou de 4 m : on peut aller de l'autre côté")
	bas.effacer(Dalle.rectangle(Vector3(0, 0, 4), Vector3.RIGHT, 4.0, 60.0))
	var place: Vector3 = _sorcier.terrain.place_a_portee(la, ici)
	_verifier(place.z < HAUT.z - 1.0 and place.distance_to(la) < 24.0, "un trou de 8 m : le passage s'ouvrira de notre côté %s" % place)


func _tester_l_ombre() -> void:
	print("\n-- L'ombre : lances et griffe --")
	await _dresser(0)
	_sorcier._annoncer("ombre", "rouge")
	await _secondes(2.3)
	_verifier(_erreurs.is_empty(), "rien avant 2,5 s")
	await _secondes(0.3)
	_verifier(_erreurs == ["eau.lances"], "resté devant : touché par les lances %s" % [_erreurs])
	_oublier()
	_sorcier._annoncer("ombre", "rouge")
	await _secondes(1.0)
	_poser(Vector3(12.0, 0.0, 0.0))
	await _secondes(1.8)
	_verifier(_erreurs.is_empty(), "écarté : rien")
	_poser(Vector3(0.0, 0.0, 12.0))
	_sorcier._annoncer("ombre", "jaune")
	await _secondes(2.0)
	_parer()
	await _secondes(0.7)
	_verifier(_erreurs.is_empty(), "griffe parée : rien")
	_combat.interrompre()
	_sorcier._annoncer("ombre", "jaune")
	await _secondes(2.7)
	_verifier(_erreurs == ["eau.griffe"], "griffe sans parer : touché %s" % [_erreurs])


func _tester_ton_ombre() -> void:
	print("\n-- Ton ombre --")
	await _dresser(0)
	_sorcier.magies["ombre"].lancer_le_grand()
	await _secondes(1.0)
	var trace := _joueur.global_position
	_poser(Vector3(4.0, 0.0, 12.0))
	var ombre: Node3D = _sorcier.magies["ombre"].ton_ombre
	_verifier(not ombre.est_la(), "elle n'est pas là tout de suite")
	await _secondes(2.3)
	_verifier(ombre.est_la() and ombre._copie.global_position.distance_to(trace) < 0.3, "2,5 s plus tard, elle est où tu étais")
	await _secondes(0.4)
	_verifier(ombre._copie.global_position.distance_to(_joueur.global_position) < 0.3 and _erreurs == ["feu.ombre"],
		"resté sur place : elle te rejoint et te touche %s" % [_erreurs])
	# Un coup rejoué : le joueur frappe le Sorcier, puis s'en va.
	await _dresser(0)
	_sorcier.magies["ombre"].lancer_le_grand()
	_poser(Vector3(0.0, 0.0, 2.0))
	await _secondes(1.0)
	_combat._recharges.clear()
	_joueur.get_node("Ciblage").choisir(_sorcier)
	_verifier(_combat.lancer("coup_puissant"), "le joueur frappe")
	await _secondes(1.0)
	_joueur.get_node("Ciblage").perdre()
	var vie: int = _sorcier.personnage.obtenir_pv()
	_poser(Vector3(10.0, 0.0, 10.0))
	await _secondes(1.0)
	_verifier(_sorcier.personnage.obtenir_pv() == vie, "le coup n'est pas encore rejoué")
	await _secondes(1.6)
	var perdu: int = vie - _sorcier.personnage.obtenir_pv()
	_verifier(perdu > 0 and _sorcier.magies["ombre"].ton_ombre.coups_sur_lui == 1, "l'ombre refait le coup : le Sorcier perd %d" % perdu)
	for i in 2:
		_sorcier.magies["ombre"].ton_ombre._toucher_le_sorcier(1)
	_verifier(_sorcier.moment == _sorcier.Moment.A_TERRE and _sorcier.examen.ouvert(), "au troisième coup d'elle, il est à terre")
	await _secondes(8.1)
	_verifier(_sorcier.moment == _sorcier.Moment.COMBAT and not _sorcier.examen.ouvert(), "8 s plus tard, il se relève")


func _tester_le_vide() -> void:
	print("\n-- Le vide : implosion et orbe --")
	await _dresser(1)
	_sorcier._annoncer("vide", "rouge")
	await _images(2)
	_poser(Vector3(8.0, 0.0, 12.0))
	var avant := _joueur.global_position
	await _secondes(0.5)
	_verifier(avant.distance_to(_joueur.global_position) > 1.0 and _joueur.is_on_floor(),
		"le point aspire (%.1f m en une demi-seconde)" % avant.distance_to(_joueur.global_position))
	_poser(Vector3(0.0, 0.0, 12.0))
	await _secondes(2.2)
	_verifier(_erreurs == ["terre.implosion"], "resté dedans : touché %s" % [_erreurs])
	_oublier()
	_sorcier._annoncer("vide", "jaune")
	await _secondes(1.5)
	var tir := Node3D.new()
	tir.add_to_group("projectiles_joueur")
	current_scene.add_child(tir)
	tir.global_position = _sorcier.magies["vide"]._coeur.global_position
	await _images(3)
	_verifier(not is_instance_valid(tir), "l'orbe avale les tirs")
	await _secondes(0.6)
	_parer()
	var vie: int = _sorcier.personnage.obtenir_pv()
	await _secondes(1.2)
	_verifier(_erreurs.is_empty() and _sorcier.personnage.obtenir_pv() == vie - 1000, "paré, il repart sur le Sorcier")
	_combat.interrompre()
	_sorcier._annoncer("vide", "jaune")
	await _secondes(2.7)
	_verifier(_erreurs == ["terre.orbe"], "sans parer : touché %s" % [_erreurs])


# Un point sous la dalle du haut, ou sous un de ses trous.
func _place(couvert: bool) -> Vector3:
	var terrain: Node3D = _sorcier.terrain
	for p in terrain.bas.places():
		var monde: Vector3 = terrain.bas.to_global(p)
		if p.length() < 18.0 and p.length() > 4.0 and terrain.couvert(monde) == couvert \
				and terrain.entoure(terrain.haut, terrain.haut.to_local(monde)) == couvert:
			return monde
	return Vector3.INF


func _tester_la_bascule() -> void:
	print("\n-- La bascule --")
	for couvert in [true, false]:
		await _dresser(1)
		var terrain: Node3D = _sorcier.terrain
		_sorcier.global_position = _place(couvert)
		_poser(_place(true) - HAUT)
		_sorcier._avant_bascule = 2.55
		await _images(5)
		_verifier(terrain.eclaire(), "le violet s'allume 2,5 s avant")
		await _secondes(4.0)
		_verifier(terrain.fois == 1 and not terrain.en_retournement, "les dalles sont retournées")
		if couvert:
			await _secondes(0.8)
			_verifier(_sorcier.moment == _sorcier.Moment.COMBAT and absf(_sorcier.global_position.y - HAUT.y) < 0.05,
				"sous une dalle, le Sorcier se pose dessus")
			_verifier(_joueur.is_on_floor() and absf(_joueur.global_position.y - HAUT.y) < 0.2, "le joueur aussi")
		else:
			_verifier(_sorcier.moment == _sorcier.Moment.CHUTE and _sorcier.global_position.y < HAUT.y + 7.0, "rien au-dessus de lui : il tombe")
			await _secondes(1.6)
			_verifier(_sorcier.moment == _sorcier.Moment.A_TERRE and _sorcier.touchable and _sorcier.examen.ouvert()
				and terrain.porte(_sorcier.global_position), "il ressort sonné, sur du sol, et l'examen s'ouvre")


func _tester_le_neant() -> void:
	print("\n-- Le néant : le rayon --")
	await _dresser(2)
	var terrain: Node3D = _sorcier.terrain
	var bas: Dalle = terrain.bas
	var pleine := bas.surface()
	_sorcier._annoncer("neant", "rouge")
	await _secondes(1.0)
	_verifier(terrain.rayon_annonce() and bas.porte(bas.to_local(_joueur.global_position)), "annoncé en rouge, le sol est encore là")
	_poser(Vector3(8.0, 0.0, 12.0))
	await _secondes(1.7)
	var perdu := pleine - bas.surface()
	_verifier(perdu > 70.0 and perdu < 80.5, "une bande de 4 m sur 20 m est effacée (%.0f m²)" % perdu)
	_verifier(not bas.porte(Vector3(0.0, 0.0, 12.0)) and not bas.porte(Vector3(0.0, 0.0, 1.0)), "du Sorcier jusque là où était le joueur")
	_verifier(_sorcier.cause_de_chute(_joueur) == "sol_efface", "esquivé : une chute, ensuite, viendrait d'un trou")
	_verifier(not _sorcier.magies["neant"].prete("rayon") and _sorcier.magies["neant"].prete("sceau"), "pas d'autre rayon avant 20 s")
	_poser(Vector3(0.0, 0.0, -14.0))
	_sorcier.magies["neant"]._avant_rayon = 0.0
	_sorcier._annoncer("neant", "rouge")
	await _secondes(2.6)
	_verifier(_sorcier.cause_de_chute(_joueur) == "rayon", "resté dessous : il tombe à cause du rayon")
	await _secondes(0.5)
	_verifier(_erreurs == ["air.rayon"], "l'Esprit du vent le dit %s" % [_erreurs])
	_poser(Vector3(14.0, 0.0, 0.0))
	await _secondes(3.1)
	_oublier()
	_poser(Vector3(27.0, -1.3, 0.0))  # plus haut, on le croirait posé là par le combat
	await _secondes(0.6)
	_verifier(_erreurs == ["air.bord"], "plus loin que la dalle : tombé du bord %s" % [_erreurs])
	_sorcier.elements = []
	_oublier()
	_poser(Vector3(0.0, 0.0, 14.0))
	await _images(3)
	_poser(Vector3(27.0, -1.3, 0.0))  # plus haut, on le croirait posé là par le combat
	await _secondes(0.6)
	_verifier(_erreurs.is_empty(), "sans l'air, aucun esprit ne parle")
	perdu = pleine - bas.surface()
	_sorcier.cesser()
	_sorcier.se_battre()
	_figer()
	_verifier(is_equal_approx(pleine - bas.surface(), perdu), "une barrière plus tard, le sol manque toujours")


func _tester_le_sceau() -> void:
	print("\n-- Le néant : le sceau --")
	await _dresser(2)
	_poser(Vector3(0.0, 0.0, 9.0))
	_verifier(_combat.lancer("lancer_poignards"), "le joueur lance un sort")
	await _secondes(1.0)
	_combat.lancer("dash")
	await _secondes(1.0)
	_sorcier._annoncer("neant", "jaune")
	await _secondes(2.6)
	_verifier(_combat.recharge_restante("lancer_poignards") > 9.5, "touché : ce sort est effacé 10 s (%.1f)" % _combat.recharge_restante("lancer_poignards"))
	_verifier(_combat.recharge_restante("dash") < 5.0 and _erreurs.is_empty(), "ni le dash, ni la vie")
	_sorcier._annoncer("ombre", "rouge")
	_poser(Vector3(12.0, 0.0, 0.0))
	await _secondes(2.6)
	_sorcier.magies["ombre"].lancer_le_grand()
	_sorcier._annoncer("neant", "jaune")
	await _secondes(2.0)
	_parer()
	await _secondes(0.6)
	_verifier(_sorcier._scelles.has("ombre") and not _sorcier._scelles.has("neant"), "paré : il perd la magie d'avant %s" % [_sorcier._scelles])
	_verifier(_sorcier.magies["ombre"].ton_ombre == null and _sorcier._magie_pour("rouge") != "ombre", "ton ombre disparaît, plus de lances")
	_sorcier.sceller("vide")
	_sorcier._avant_bascule = 2.6
	await _secondes(1.0)
	_verifier(not _sorcier.terrain.eclaire() and _sorcier._avant_bascule > 25.0, "vide effacé : la bascule prévue n'a pas lieu")
	await _secondes(9.5)
	_verifier(_sorcier._scelles.is_empty(), "10 s plus tard, tout lui revient")


func _tester_le_regard() -> void:
	print("\n-- Le néant : le regard --")
	await _dresser(2)
	var neant: Node3D = _sorcier.magies["neant"]
	var terrain: Node3D = _sorcier.terrain
	_poser(Vector3(0.0, 0.0, 12.0))
	await _images(5)
	_verifier(neant.lancer_le_grand() and neant.incantation.vu(), "il est à l'écran quand il commence")
	await _secondes(1.0)
	_verifier(terrain.bas.nombre_de_cases_montrees() < terrain.bas.cases().size(), "le sol hors de l'écran s'éteint")
	await _secondes(1.3)
	_joueur.camera_rig.tourner(PI, 0.0, true)
	await _secondes(2.9)
	_verifier(_sorcier.moment == _sorcier.Moment.CHUTE, "retourné au gong : il perd son sol")
	_verifier(terrain.bas.nombre_de_cases_montrees() == terrain.bas.cases().size(), "tout le sol revient")
	await _secondes(1.6)
	_verifier(_sorcier.moment == _sorcier.Moment.A_TERRE, "puis il est à terre 8 s")
	# Au corps à corps, il recule d'abord : sinon la caméra le verrait encore dans le dos.
	await _dresser(2)
	_poser(_sorcier.global_position - HAUT + Vector3(0.0, 0.0, 3.0))
	await _images(5)
	_sorcier.magies["neant"].lancer_le_grand()
	await _secondes(2.4)
	_joueur.camera_rig.tourner(PI, 0.0, true)
	await _secondes(2.9)
	_verifier(_sorcier.moment == _sorcier.Moment.CHUTE, "à 3 m de lui, se retourner suffit aussi")
	await _dresser(2)
	neant = _sorcier.magies["neant"]
	terrain = _sorcier.terrain
	await _images(5)
	var pleine: float = terrain.bas.surface()
	var ici := _joueur.global_position
	neant.lancer_le_grand()
	await _secondes(1.0)
	_joueur.camera_rig.tourner(PI, 0.0, true)
	await _images(3)
	_verifier(neant.incantation.en_cours() and neant.incantation.vu() and neant.incantation._temps < 0.2, "trop tôt : il se replace devant et recommence")
	await _secondes(3.2)
	_verifier(not neant.incantation.en_cours() and absf(pleine - terrain.bas.surface() - 16.0) < 0.5, "trop tard : 16 m² de sol en moins, pour toujours")
	_verifier(not terrain.porte(ici) and _joueur.global_position.y < HAUT.y - 0.2, "sous le joueur, qui tombe")


func _tester_la_coupure() -> void:
	print("\n-- La barrière coupe tout --")
	await _dresser(4)
	_sorcier.global_position = HAUT + Vector3(6.0, 0.0, 0.0)
	_sorcier.magies["ombre"].lancer_le_grand()
	_sorcier._annoncer("ombre", "jaune")
	await _secondes(1.0)
	_sorcier.incanter()
	await _images(3)
	_verifier(_sorcier.magies["ombre"].ton_ombre == null and _sorcier.magies["ombre"].get_child_count() == 0, "ni attaque, ni ombre")
	_verifier(_sorcier.global_position.distance_to(HAUT) < 0.1, "il est revenu au milieu")
	await _secondes(3.0)
	_verifier(_erreurs.is_empty(), "rien ne touche plus")
	_sorcier.se_battre()
	_figer()
	_sorcier._avant_bascule = 0.05
	await _secondes(0.5)
	_sorcier.cesser()
	await _images(2)
	_verifier(not _sorcier.terrain.en_retournement and _sorcier.terrain.bas.global_basis.y.y > 0.999, "une bascule en cours se finit d'un coup, d'aplomb")


func _tester_la_vue() -> void:
	print("\n-- La vue recule quand il grandit --")
	await _dresser(4)
	var vue: Node3D = _joueur.camera_rig
	var avant: float = vue.spring_arm.spring_length
	_sorcier.grandir(15.0)
	await _secondes(5.0)
	var recul := 10.0 * float(_sorcier.reglages["camera"]["recul_par_metre"])
	_verifier(is_equal_approx(vue.spring_arm.spring_length, avant + recul), "à 15 m de haut, la vue est %.0f m plus loin" % recul)
	# Un joueur qui n'a rien réglé : 5 m derrière, 20° de plongée. La barre finit à 8 % du haut.
	vue.spring_arm.spring_length = 5.0 + recul
	vue.pitch_pivot.rotation.x = deg_to_rad(-20.0)
	for taille: float in [6.75, 10.1]:
		_sorcier.grandir(taille)
		await _secondes(4.0)
		var loin: Dictionary = _sorcier.reglages["deplacement"]
		_sorcier.global_position = _joueur.global_position - vue.global_basis.z * Vector3(1, 0, 1) * (float(loin["distance"]) + float(loin["distance_par_metre"]) * taille)
		await _images(3)
		var camera: Camera3D = vue.get_node("PitchPivot/SpringArm3D/Camera3D")
		var tete := camera.unproject_position(_sorcier.global_position + Vector3.UP * taille)
		var part := tete.y / camera.get_viewport().get_visible_rect().size.y
		_verifier(part > 0.08 and part < 0.5, "haut de %.0f m, sa tête est sous sa barre de vie (à %.0f %% du haut)" % [taille, part * 100.0])
	_sorcier.grandir(15.0)
	await _secondes(5.0)
	avant = vue.spring_arm.spring_length - recul
	vue._zoomer(-vue.zoom_pas)
	_verifier(is_equal_approx(vue.spring_arm.spring_length, avant + recul - vue.zoom_pas), "la molette marche toujours")
	_neant.free()
	_neant = null
	_verifier(is_equal_approx(vue.spring_arm.spring_length, avant - vue.zoom_pas) and is_zero_approx(vue.recul_ajoute), "combat fini : la vue du joueur est rendue")


## Il joue seul une minute à chaque phase. On note chaque attaque et chaque bascule.
func _tester_le_rythme() -> void:
	print("\n-- Le rythme --")
	seed(7)
	await _dresser(0, false)
	for magie: Node3D in _sorcier.magies.values():
		for attaque: String in magie.attaques("rouge") + magie.attaques("jaune"):
			_verifier(magie.has_method("_annoncer_" + attaque) and magie.has_method("_frapper_" + attaque), "%s sait s'annoncer et frapper" % attaque)
	_sorcier.magies["ombre"].reglages["essai"] = {"couleur": "rouge"}
	_sorcier._faites.clear()
	var tirees := range(6).map(func(_i: int) -> String: return _sorcier._prochaine_attaque("ombre", "rouge"))
	_sorcier.magies["ombre"].reglages.erase("essai")
	_verifier(tirees.count("essai") == 3 and tirees.count("lances") == 3, "deux formes d'une même attaque sortent autant l'une que l'autre %s" % [tirees])
	for phase in 6:
		await _dresser(phase, true)
		var fiche: Dictionary = _sorcier.reglages["phases"][phase]
		var vues := {}
		var jaunes: Array = []
		var bascules := 0
		var rayons := 0
		var pendant_la_lueur := 0
		var vide := 0
		var plus_long_vide := 0
		var avant := ""
		var eclairait := false
		var grands := {}
		var cycles: Array = [""]  # une lettre par attaque, coupé après chaque jaune
		for i in 62 * 60:
			await _images(1)
			if i % 6 == 0:  # il court en rond : ni chute, ni place fixe
				_personnage.restaurer_tout()
				var angle := i / 60.0 * 0.5
				if _joueur.global_position.y < HAUT.y - 1.0 or not _sorcier.terrain.porte(_joueur.global_position):
					_poser(_sorcier.terrain.place_sure(HAUT) - HAUT)
				elif not _sorcier.terrain.en_retournement and _joueur.is_on_floor() and not _sorcier.magies["neant"].l_occupe():
					var but: Vector3 = _sorcier.terrain.place_sure(HAUT + Vector3(cos(angle), 0.0, sin(angle)) * 12.0)
					_joueur.global_position = _joueur.global_position.move_toward(but, 1.0)
			var sorte: String = _sorcier._sorte
			var eclaire: bool = _sorcier.terrain.eclaire()
			if sorte != "" and avant == "":
				vues[_sorcier._magie_en_cours] = vues.get(_sorcier._magie_en_cours, 0) + 1
				cycles[-1] += _sorcier._magie_en_cours[0] + sorte[0] + " "
				if sorte == "jaune":
					cycles.append("")
					jaunes.append(i / 60.0)
				elif _sorcier._magie_en_cours == "neant":
					rayons += 1
			pendant_la_lueur += int(sorte != "" and eclaire)
			if eclaire and not eclairait:
				bascules += 1
			if _sorcier.magies["ombre"].ton_ombre != null:
				grands["ombre"] = true
			if _sorcier.magies["neant"].l_occupe():
				grands["neant"] = true
			var occupe: bool = sorte != "" or eclaire or _sorcier.terrain.en_retournement or _sorcier.magies["neant"].l_occupe() \
				or _sorcier.moment != _sorcier.Moment.COMBAT
			vide = 0 if occupe else vide + 1
			plus_long_vide = maxi(plus_long_vide, vide)
			avant = sorte
			eclairait = eclaire
		print("        phase %d : %s, jaunes à %s, %d rayon(s), %d bascule(s), grands %s, plus long calme %.1f s" % [
			phase + 1, vues, jaunes, rayons, bascules, grands.keys(), plus_long_vide / 60.0])
		_verifier(vues.keys().all(func(nom: String) -> bool: return fiche["magies"].has(nom)) and vues.size() == fiche["magies"].size(),
			"phase %d : ses magies, et elles seules" % (phase + 1))
		_verifier(range(1, jaunes.size()).all(func(k: int) -> bool: return jaunes[k] - jaunes[k - 1] >= 7.49), "au moins 7,5 s entre deux jaunes")
		_verifier(range(1, cycles.size()).all(func(k: int) -> bool: return cycles[k] != cycles[k - 1]), "jamais deux cycles pareils de suite %s" % [cycles])
		_verifier((bascules >= 1) == fiche["bascule"] and bascules <= 2, "bascule : %s" % fiche["bascule"])
		_verifier(rayons <= 4 and pendant_la_lueur == 0, "au plus un rayon toutes les 20 s, et aucune attaque pendant la lueur")
		_verifier(plus_long_vide <= 155, "jamais plus de 2,5 s de calme")
		_verifier(fiche["grands"].size() == 0 or not grands.is_empty(), "un grand sort au moins %s" % [grands.keys()])


## Ce que le Sorcier regarde dans combat_final.gd.
class FauxCombat extends Node3D:
	var fantomes: Fantomes


# Trois fantômes, dont celui du Phénix : son attaque se pare aussi.
func _tester_les_fantomes() -> void:
	print("\n-- Avec les fantômes --")
	seed(7)
	await _dresser(3, true)
	var combat := FauxCombat.new()
	combat.add_to_group("boss_final")
	combat.fantomes = Fantomes.new()
	combat.fantomes.mannequins = true
	combat.fantomes.joueurs = [_joueur]
	combat.add_child(combat.fantomes)
	_neant.add_child(combat)
	for element: String in ["air", "eau", "feu"]:
		combat.fantomes.ajouter(element, HAUT + Vector3(0.0, 5.0, -20.0))
	combat.fantomes.activer(true)
	var phenix: Fantome = combat.fantomes.de("feu")
	var coups := []  # [seconde où il faut parer, par qui]
	var avant := ""
	var attaquait := false
	for i in 90 * 60:
		await _images(1)
		_personnage.restaurer_tout()
		if _joueur.global_position.y < HAUT.y - 1.0 or not _sorcier.terrain.porte(_joueur.global_position):
			_poser(_sorcier.terrain.place_sure(HAUT) - HAUT)
		if _sorcier._sorte == "jaune" and avant != "jaune":
			coups.append([i / 60.0 + 2.5, "lui"])
		if phenix.en_attaque() and not attaquait:
			coups.append([i / 60.0 + 2.5, "fantôme"])
		avant = _sorcier._sorte
		attaquait = phenix.en_attaque()
	print("        à parer : ", coups)
	var nombre := func(qui: String) -> int: return coups.filter(func(coup: Array) -> bool: return coup[1] == qui).size()
	_verifier(nombre.call("fantôme") >= 3 and nombre.call("lui") >= 3, "le Sorcier et le fantôme demandent tous deux de parer")
	_verifier(range(1, coups.size()).all(func(k: int) -> bool: return coups[k][0] - coups[k - 1][0] >= 7.4),
		"toujours le temps de relever le bouclier entre deux")
