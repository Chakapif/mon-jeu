extends "res://scripts/test_planeur.gd"
## =============================================================================
## test_a_d_tournent.gd — A et D tournent toujours, Q et E restent les pas de côté
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_a_d_tournent.gd
## Système « a_d_tournent » (carte d'essai). Chaque façon de se déplacer, avec et sans la
## souris qui tourne le héros. Ailleurs, la règle de test_camera_wow.gd. Les outils sont
## ceux de test_planeur.gd ; la longue-vue sans vol est dans test_longue_vue.gd.

const DROIT := MOUSE_BUTTON_RIGHT
const GAUCHE := MOUSE_BUTTON_LEFT
const TOUCHES := ["avancer", "pas_gauche", "pas_droite", "pivoter_gauche", "pivoter_droite"]
## Une dalle vide en plein ciel.
const CIEL := Vector3(-60.0, 75.0, 40.0)

var _rig: Node3D
var _combat: Node


func _lancer() -> void:
	root.size = Vector2i(1280, 720)
	root.get_node("Sauvegarde").actif = false
	_donnees = root.get_node("Joueur")
	await _preparer("essai")
	await _tester_partout()
	await _tester_l_addition()
	await _tester_en_visant_un_ennemi()
	await _tester_l_incantation()
	_tester_la_vitesse()
	print("\n-- La carte de jeu --")
	await _preparer("jeu")
	await _tester_ailleurs()
	print("\n-- Une carte qui hérite de la carte d'essai --")
	CarteHeritiere.preparer()
	await _preparer("essai")
	await _tester_ailleurs()
	CarteHeritiere.ranger()
	print("\nBilan : %d / %d tests réussis" % [_nb - _echecs, _nb])
	quit(1 if _echecs > 0 else 0)


func _preparer(carte: String) -> void:
	await _ouvrir(carte)
	_rig = _joueur.camera_rig
	_combat = _joueur.get_node("CombatJoueur")
	var dalle := StaticBody3D.new()
	var forme := CollisionShape3D.new()
	forme.shape = BoxShape3D.new()
	(forme.shape as BoxShape3D).size = Vector3(120.0, 1.0, 120.0)
	dalle.add_child(forme)
	dalle.position = CIEL + Vector3.DOWN * 0.5
	_scene.add_child(dalle)


func _bouton(bouton: MouseButton, enfonce: bool) -> void:
	var clic := InputEventMouseButton.new()
	clic.button_index = bouton
	clic.pressed = enfonce
	clic.position = root.get_final_transform() * Vector2(300, 300)
	Input.parse_input_event(clic)
	Input.flush_buffered_events()


func _tout_lacher() -> void:
	for touche in TOUCHES:
		Input.action_release(touche)
	for bouton in [DROIT, GAUCHE]:
		_bouton(bouton, false)


func _debout(ou := CIEL + Vector3.UP * 0.05) -> void:
	_tout_lacher()
	_vol.arreter()
	_joueur.global_position = ou
	_joueur.velocity = Vector3.ZERO
	_vol._retenir_la_position()
	_joueur.cap = 0.0
	_rig.rotation.y = PI
	_rig.pitch_pivot.rotation.x = deg_to_rad(-12.0)
	await _images(20)


func _en_marche() -> void:
	await _debout()
	Input.action_press("avancer")
	await _images(5)


func _en_planeur() -> void:
	await _debout(CIEL + Vector3.UP * 50.0)
	_vol.arreter()
	_vol.decoller()
	_joueur.velocity = Vector3.ZERO
	_vol._planer()
	await _images(10)


func _en_vol_de_combat() -> void:
	await _debout()
	_vol.decoller({"duree_combat": 30.0, "vitesse_montee": 0.0}, true)
	await _jusqu_a(func() -> bool: return _vol.en_vol_de_combat(), 5.0)


func _a_la_longue_vue() -> void:
	await _debout()
	if _donnees.personnage.equipement.obtenir("arme") != "longue_vue":
		_scene.get_node("Hud").objet_utilise.emit("longue_vue")
		await _images(5)
	_joueur.get_node("VolMJ").allumer()
	await _images(5)


# Tient [param touche] une demi-seconde. Rend de combien le héros a tourné (radians, positif :
# sens anti-horaire vu de dessus) et le plus grand écart de la caméra avec son dos.
func _tenir(touche: String) -> Array:
	var avant: float = _joueur.cap
	Input.action_press(touche)
	await _images(30)
	Input.action_release(touche)
	return [angle_difference(avant, _joueur.cap), absf(angle_difference(_rig.rotation.y, _joueur.cap + PI))]


func _tester_partout() -> void:
	for situation: Array in [["debout", _debout, DROIT], ["en marche", _en_marche, DROIT],
			["en planeur", _en_planeur, DROIT], ["en vol de combat", _en_vol_de_combat, DROIT],
			["en vol à la longue-vue", _a_la_longue_vue, GAUCHE]]:
		print("\n-- %s --" % situation[0])
		for souris: bool in [false, true]:
			var avec: String = situation[0] + (", clic maintenu" if souris else "")
			for touche: Array in [["pivoter_gauche", "A", 1.0], ["pivoter_droite", "D", -1.0]]:
				await situation[1].call()
				if souris:
					_bouton(situation[2], true)
					await _images(2)
					_verifier(_rig.tourne_le_heros(), "%s : la souris tient le héros" % avec)
				var ici := _joueur.global_position
				var tourne: Array = await _tenir(touche[0])
				_verifier(tourne[0] * touche[2] > 1.2 and tourne[0] * touche[2] < 2.2,
					"%s, %s : tourne de %.0f° du bon côté" % [avec, touche[1], rad_to_deg(tourne[0] * touche[2])])
				_verifier(tourne[1] < 0.05, "la caméra tourne avec lui")
				if situation[0] == "debout":
					_verifier(_joueur.global_position.distance_to(ici) < 0.05, "sans se décaler")
			for touche: Array in [["pas_gauche", "Q", 1.0], ["pas_droite", "E", -1.0]]:
				if situation[0] == "en planeur":
					continue  # l'aile vire vers la touche tenue, comme avant
				await situation[1].call()
				if souris:
					_bouton(situation[2], true)
					await _images(2)
				var ici := _joueur.global_position
				var gauche: Vector3 = Vector3.UP.cross(_joueur.devant())
				var tourne: Array = await _tenir(touche[0])
				var pas := (_joueur.global_position - ici).dot(gauche) * float(touche[2])
				_verifier(pas > 1.5 and absf(tourne[0]) < 0.01, "%s, %s : pas de côté de %.1f m, sans tourner" % [avec, touche[1], pas])
	_tout_lacher()
	if _donnees.personnage.equipement.obtenir("arme") == "longue_vue":
		_scene.get_node("Hud").objet_utilise.emit("longue_vue")
	await _images(10)
	await _jusqu_a(func() -> bool: return not _joueur.get_node("VolMJ").actif(), 5.0)


# La souris et la touche ensemble : la somme des deux, sans saut.
func _tester_l_addition() -> void:
	print("\n-- La souris et la touche ensemble --")
	var resultats := []
	var saut := 0.0
	for cas: Array in [[true, 0.0], [false, -5.0], [true, -5.0], [true, 5.0]]:
		await _debout()
		_bouton(DROIT, true)
		await _images(2)
		if cas[0]:
			Input.action_press("pivoter_gauche")
		var total := 0.0
		var avant: float = _joueur.cap
		for i in 30:
			if cas[1] != 0.0:
				var mouvement := InputEventMouseMotion.new()
				mouvement.relative = root.get_final_transform().basis_xform(Vector2(cas[1], 0.0))
				Input.parse_input_event(mouvement)
			await process_frame
			var pas := angle_difference(avant, _joueur.cap)
			total += pas
			saut = maxf(saut, absf(pas))
			avant = _joueur.cap
		_tout_lacher()
		resultats.append(total)
	_verifier(resultats[1] > 0.3 and absf(resultats[2] - resultats[0] - resultats[1]) < 0.12,
		"du même côté, elles s'ajoutent (%.2f et %.2f donnent %.2f)" % [resultats[0], resultats[1], resultats[2]])
	_verifier(absf(resultats[3] - resultats[0] + resultats[1]) < 0.12, "de l'autre, elles se retranchent (%.2f)" % resultats[3])
	_verifier(saut < 0.12, "aucun à-coup : %.3f radian par image au plus" % saut)


func _tester_en_visant_un_ennemi() -> void:
	print("\n-- Tourner en tirant --")
	await _debout()
	var ennemi: CharacterBody3D = load("res://scenes/ennemi.tscn").instantiate()
	ennemi.id_pnj = "squelette_guerrier"
	ennemi.position = CIEL + Vector3(0.0, 0.05, 9.0)
	_scene.add_child(ennemi)
	ennemi.set_physics_process(false)
	await _images(5)
	var ciblage: Node = _joueur.get_node("Ciblage")
	ciblage.choisir(ennemi)
	_bouton(DROIT, true)
	await _images(2)
	_verifier(_combat.lancer("lancer_poignards"), "le tir part")
	var tourne: Array = await _tenir("pivoter_gauche")
	_verifier(tourne[0] > 1.2 and ciblage.cible_actuelle() == ennemi, "il tourne de %.0f° et garde sa cible" % rad_to_deg(tourne[0]))
	_tout_lacher()
	ciblage.perdre()
	ennemi.free()


func _tester_l_incantation() -> void:
	print("\n-- Tourner pendant une incantation --")
	await _debout()
	_joueur.get_node("StatsVitales").restaurer_mana(100000)
	_bouton(DROIT, true)
	await _images(2)
	_verifier(_combat.lancer("boule_de_feu") and _combat.incante(), "une boule de feu se prépare")
	await _tenir("pivoter_droite")
	_verifier(_combat.incante(), "tourner n'est pas bouger : elle continue")
	Input.action_press("pas_droite")
	await _images(3)
	_verifier(not _combat.incante(), "un pas de côté la coupe")
	_tout_lacher()


func _tester_la_vitesse() -> void:
	print("\n-- La vitesse, dans F1 --")
	var panneau := get_first_node_in_group("panneau_f1")
	_verifier(is_equal_approx(_rig.vitesse_pivot_clavier, Catalogue.reglage("fins_rotation_clavier")), "au départ, celle des données")
	var bouton := panneau.find_child("Rotation_240", true, false) as Button
	_verifier(bouton != null, "un bouton pour 240° par seconde")
	if bouton != null:
		bouton.pressed.emit()
	_verifier(is_equal_approx(_rig.vitesse_pivot_clavier, deg_to_rad(240.0)), "tout de suite")


# Clic droit maintenu, A et D y restent des pas de côté.
func _tester_ailleurs() -> void:
	_verifier(not Catalogue.systeme_actif("a_d_tournent"), "système éteint")
	for touche in ["pivoter_gauche", "pivoter_droite"]:
		await _debout()
		_bouton(DROIT, true)
		await _images(2)
		var ici := _joueur.global_position
		var tourne: Array = await _tenir(touche)
		_verifier(absf(tourne[0]) < 0.01 and _joueur.global_position.distance_to(ici) > 1.5,
			"clic droit maintenu, « %s » : pas de côté, sans tourner" % touche)
	_tout_lacher()
