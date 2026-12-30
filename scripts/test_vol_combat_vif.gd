extends "res://scripts/test_planeur.gd"
## =============================================================================
## test_vol_combat_vif.gd — Piloter au regard, et dash en vol de combat (carte d'essai)
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_vol_combat_vif.gd
## Les outils sont ceux de test_planeur.gd. Le vol de combat d'avant, celui de la carte de
## jeu, est dans test_vol_combat.gd.

const Barriere := preload("res://scripts/barriere_foudre.gd")
const SuiviQuetes := preload("res://scripts/suivi_quetes.gd")
## En plein ciel, loin de tout.
const CIEL := Vector3(-60.0, 75.0, 40.0)
const EN_BAS := -50.0
const EN_HAUT := 35.0
const AU_REPOS := -20.0  # la vue de départ

var _combat: Node


func _lancer() -> void:
	root.get_node("Sauvegarde").actif = false
	_donnees = root.get_node("Joueur")
	_ouvrir_un_journal()
	await _ouvrir("essai")
	_combat = _joueur.get_node("CombatJoueur")
	_verifier(_vol._vif != null, "carte d'essai : le vol de combat vif est installé")
	await _tester_le_rappel()
	await _tester_le_regard()
	await _tester_la_zone_neutre()
	await _tester_la_descente_piquee()
	await _tester_le_planeur()
	await _tester_fermer_la_voile()
	await _tester_le_plafond()
	await _tester_un_dash()
	await _tester_dix_dashs()
	await _tester_le_mur()
	await _tester_la_barriere()
	await _tester_hors_combat()
	await _tester_l_ile_fermee()
	print("\n-- La carte de jeu --")
	await _ouvrir("jeu")
	await _tester_ailleurs()
	print("\n-- Une carte qui hérite de la carte d'essai --")
	CarteHeritiere.preparer()
	await _ouvrir("essai")
	await _tester_ailleurs()
	CarteHeritiere.ranger()
	var fichier: String = _journal._chemin_fichier
	root.get_node("Debug")._modules.erase("log")
	_journal.free()
	DirAccess.remove_absolute(fichier)
	print("\nBilan : %d / %d tests réussis" % [_nb - _echecs, _nb])
	quit(1 if _echecs > 0 else 0)


func _regarder(degres: float) -> void:
	_joueur.camera_rig.pitch_pivot.rotation.x = deg_to_rad(degres)


func _lacher_les_touches() -> void:
	for touche in ["avancer", "reculer", "pas_gauche", "pas_droite", "sauter", "descendre"]:
		Input.action_release(touche)


# En vol de combat à [param ou], tourné vers [param cap], sans vitesse ni touche.
func _voler(ou := CIEL, cap := 0.0, secondes := 60.0) -> void:
	_lacher_les_touches()
	_vol.arreter()
	await _images(2)
	_vol.decoller({"duree_combat": secondes, "hauteur_saut": 0.1, "vitesse_montee": 0.0}, true)
	await _jusqu_a(func() -> bool: return _vol.etat == _vol.Etat.COMBAT, 5.0)
	_placer(ou, cap)
	if _vol._vif != null:
		_vol._vif.commencer(_vol.reglages)


func _placer(ou: Vector3, cap: float) -> void:
	_joueur.global_position = ou
	_joueur.velocity = Vector3.ZERO
	_vol._retenir_la_position()
	_joueur.cap = cap
	_vol._cap = cap
	_joueur.get_node("StatsVitales").restaurer_mana(100000)
	_combat._recharges["dash"] = 0.0
	_regarder(AU_REPOS)


func _hauteur() -> float:
	return _joueur.global_position.y


func _tester_le_rappel() -> void:
	print("\n-- Le rappel des touches --")
	await _voler()
	var rappel: Label = _vol._vif._rappel
	_verifier(rappel.is_visible_in_tree() and ["Monter", "Piquer", "Dash"].all(func(mot: String) -> bool: return mot in rappel.text),
		"à l'entrée du combat : « %s »" % rappel.text)
	_verifier_sa_place(rappel)
	_verifier("Espace" in rappel.text and not "?" in rappel.text, "avec les touches du joueur")
	_verifier(_nb_de_lignes("[vol] touches rappelées") > 0, "journal : le rappel")
	_verifier(_combat.lancer("dash"), "un dash part")
	await _images(3)
	_verifier(not "Dash" in rappel.text and "Monter" in rappel.text, "le dash a servi, son rappel s'efface : « %s »" % rappel.text)
	await _jusqu_a(func() -> bool: return not _combat.en_dash(), 2.0)  # pendant un dash, la hauteur ne bouge pas
	Input.action_press("sauter")
	await _images(3)
	Input.action_release("sauter")
	_verifier(not "Monter" in rappel.text and "Piquer" in rappel.text, "puis celui de la montée")
	await _images(620)
	_verifier(not rappel.visible and _vol.etat == _vol.Etat.COMBAT, "au bout de 10 s, plus rien")


# Même dans une petite fenêtre (1280 de large), il ne couvre pas le suivi des quêtes.
func _verifier_sa_place(rappel: Label) -> void:
	var large := rappel.get_minimum_size().x
	var suivi: float = SuiviQuetes.PLACE.x + SuiviQuetes.LARGEUR
	_verifier(large > 100.0 and (1280.0 - large) / 2.0 > suivi, "il fait %.0f px de large : à droite du suivi des quêtes (%.0f px)" % [
		large, suivi])


func _tester_le_regard() -> void:
	print("\n-- En combat : piquer et remonter au regard seul --")
	await _voler()
	var barre: Control = _scene.get_node("Hud/Racine/ZoneVitales/BarreVitesse")
	_verifier(not barre.visible, "sans vitesse gagnée : pas de jauge")
	_regarder(EN_BAS)
	await _images(60)
	var bas := _hauteur()
	_verifier(_joueur.velocity.y < -20.0, "en bas, sans aucune touche : il pique à %.0f m/s" % -_joueur.velocity.y)
	_verifier(_a_plat() > 20.0, "et file devant lui à %.0f m/s" % _a_plat())
	_verifier(barre.visible and _vol.jauge() > 0.7, "la jauge se voit (%.0f %%)" % (_vol.jauge() * 100.0))
	_verifier(_vol._voile.visible, "voile ouverte")
	_regarder(EN_HAUT)
	var plus_vite := 0.0
	for i in 60:
		await physics_frame
		plus_vite = maxf(plus_vite, _joueur.velocity.y)
	_verifier(plus_vite > 9.0, "en haut : il remonte jusqu'à %.0f m/s" % plus_vite)
	_verifier(_hauteur() > bas - 4.0, "une seconde après, il a repris sa hauteur (%+.1f m)" % (_hauteur() - bas))
	await _images(90)
	_verifier(is_equal_approx(_vol._vif.allure, 10.0) and absf(_joueur.velocity.y - 6.0) < 0.1,
		"vitesse dépensée : %.0f m/s à plat, et il monte encore à %.1f m/s" % [_vol._vif.allure, _joueur.velocity.y])
	_regarder(EN_BAS)
	Input.action_press("sauter")
	await _images(60)
	_verifier(_joueur.velocity.y > 5.9, "« sauter » l'emporte sur un regard vers le bas")
	_lacher_les_touches()
	_regarder(EN_BAS)
	await _images(60)
	Input.action_press("reculer")
	await _images(12)
	_verifier(_joueur.velocity.y > -15.0 and _joueur.velocity.dot(_joueur.devant()) > 0.0, "« reculer » redresse, sans repartir d'un coup en arrière")
	await _images(90)
	_verifier(absf(_joueur.velocity.y) < 0.1 and _joueur.velocity.dot(_joueur.devant()) < -9.0, "puis il recule, à la même hauteur")
	_lacher_les_touches()
	_vol.arreter()
	_verifier(_nb_de_lignes("[vol] vol de combat de") > 0, "journal : le bilan du vol de combat")


func _a_plat() -> float:
	return Vector2(_joueur.velocity.x, _joueur.velocity.z).length()


func _tester_la_zone_neutre() -> void:
	print("\n-- En combat : la zone neutre --")
	for essai: Array in [["", -28.0], ["", 0.0], ["", 13.0], ["avancer", -28.0], ["avancer", 13.0], ["pas_droite", 0.0],
			["reculer", EN_BAS], ["reculer", EN_HAUT]]:
		await _voler()
		_regarder(essai[1])
		if essai[0] != "":
			Input.action_press(essai[0])
		await _images(60)
		_verifier(absf(_hauteur() - CIEL.y) < 0.05 and _vol._voile.visible,
			"« %s », regard à %.0f° : la hauteur ne change pas (%+.2f m)" % [essai[0], essai[1], _hauteur() - CIEL.y])
		if essai[0] == "":
			_verifier(_joueur.global_position.distance_to(CIEL) < 0.05, "et il reste sur place")


# Après les secondes de combat : on pique encore, sans jamais remonter.
func _tester_la_descente_piquee() -> void:
	print("\n-- La descente qui suit le combat --")
	for essai: Array in [["regard en bas", EN_BAS, ""], ["« descendre »", AU_REPOS, "descendre"]]:
		await _voler(CIEL, 0.0, 0.2)
		await _jusqu_a(func() -> bool: return _vol.etat == _vol.Etat.RETOUR, 3.0)
		_placer(CIEL, 0.0)
		_regarder(essai[1])
		if essai[2] != "":
			Input.action_press(essai[2])
		await _images(50)
		_verifier(_joueur.velocity.y < -10.0 and _vol._voile.visible, "%s : il pique à %.0f m/s, voile ouverte" % [essai[0], -_joueur.velocity.y])
		_lacher_les_touches()
		_regarder(EN_HAUT)
		var monte := 0.0
		for i in 60:
			await physics_frame
			monte = maxf(monte, _joueur.velocity.y)
		_verifier(monte <= 0.0 and absf(_joueur.velocity.y + 7.0) < 0.1, "regard en haut : la descente ordinaire, sans remonter")
	_vol.arreter()


# --- Le planeur ordinaire ------------------------------------------------------------

func _planer_ici(degres := AU_REPOS) -> void:
	_lacher_les_touches()
	_vol.arreter()
	await _images(2)
	_vol.decoller()
	_placer(CIEL + Vector3.UP * 60.0, PI)  # vers le milieu de la carte
	_vol._planer()
	_regarder(degres)


func _tester_le_planeur() -> void:
	print("\n-- Le planeur ordinaire --")
	_vol._vif._appris.clear()
	await _planer_ici()
	var rappel: Label = _vol._vif._rappel
	_verifier(rappel.visible and ["Piquer", "Monter", "Fermer la voile", "deux fois"].all(func(mot: String) -> bool: return mot in rappel.text),
		"au début du vol : « %s »" % rappel.text)
	_verifier_sa_place(rappel)
	await _images(60)
	_verifier(is_equal_approx(_joueur.velocity.y, -4.0) and absf(_a_plat() - 20.0) < 0.1, "la vue de départ ne pique pas")
	var camera: Camera3D = _joueur.get_node("CameraPivot/PitchPivot/SpringArm3D/Camera3D")
	var vue := camera.fov
	_regarder(EN_BAS)
	await _images(75)
	_verifier(_joueur.velocity.y < -35.0 and _joueur.velocity.length() > 40.0, "regard en bas, sans aucune touche : %.0f m/s vers le bas, %.0f à plat" % [
		-_joueur.velocity.y, _a_plat()])
	_verifier(camera.fov > vue + 10.0 and _vol._planeur._aile.scale.x < 0.95 and _vol._vent.speed_scale > 1.7,
		"la vue s'ouvre de %.0f°, la toile se tend, l'air file" % (camera.fov - vue))
	_verifier(not "Piquer" in rappel.text and "Monter" in rappel.text, "le rappel du piqué s'efface")
	var bas := _hauteur()
	_regarder(EN_HAUT)
	await _images(20)
	bas = minf(bas, _hauteur())
	await _images(70)
	_verifier(_hauteur() > bas + 4.0, "regard en haut : il remonte de %.1f m" % (_hauteur() - bas))
	_verifier(not rappel.visible, "piqué et remonté une fois : plus de rappel")
	await _images(240)
	_verifier(is_equal_approx(_joueur.velocity.y, -4.0) and absf(_a_plat() - 20.0) < 0.1, "vitesse dépensée : il replane, sans hauteur gratuite")

	await _planer_ici()
	_verifier(not rappel.visible, "au vol suivant, il ne revient pas")
	await _images(30)
	Input.action_press("sauter")
	await _images(60)
	_verifier(_joueur.velocity.y <= -3.9 and _vol.actif(), "« sauter » sans élan : rien de gratuit, et la voile reste ouverte")
	_lacher_les_touches()
	_verifier(_nb_de_lignes("sans effet : Pique d'abord") == 1, "et on lui dit de piquer d'abord")
	for i in 4:
		await _images(40)
		await _taper(20, 1, 2)
	_verifier(_nb_de_lignes("sans effet : Pique d'abord") == 2, "deux fois au plus par vol")
	_lacher_les_touches()
	Input.action_press("descendre")
	await _images(75)
	_verifier(_joueur.velocity.y < -12.0 and _vol.jauge() > 0.4, "« descendre » : il descend à %.0f m/s et prend de l'élan" % -_joueur.velocity.y)
	_lacher_les_touches()
	Input.action_press("sauter")
	var monte := 0.0
	for i in 60:
		await physics_frame
		monte = maxf(monte, _joueur.velocity.y)
	_verifier(monte > 4.0, "« sauter » : il remonte, à %.0f m/s" % monte)
	_lacher_les_touches()

	await _planer_ici()
	Input.action_press("avancer")
	await _images(60)
	_verifier(absf(_a_plat() - 23.0) < 0.3 and absf(_joueur.velocity.y + 5.0) < 0.1, "« avancer » : %.0f m/s, en descendant un peu plus" % _a_plat())
	_lacher_les_touches()
	_regarder(EN_BAS)
	await _images(60)
	Input.action_press("reculer")
	var cap: float = _vol._cap
	await _images(150)
	_verifier(is_equal_approx(_joueur.velocity.y, -4.0) and absf(_a_plat() - 13.0) < 0.3 and absf(angle_difference(cap, _vol._cap)) < 0.01,
		"« reculer » : il redresse et freine à %.0f m/s, sans faire demi-tour" % _a_plat())
	_lacher_les_touches()

	# Regarder autour, clic gauche maintenu.
	await _planer_ici()
	await _images(20)
	var rig: Node3D = _joueur.camera_rig
	var clic := InputEventMouseButton.new()
	clic.button_index = MOUSE_BUTTON_LEFT
	clic.position = root.get_final_transform() * Vector2(300, 300)
	clic.pressed = true
	Input.parse_input_event(clic)
	await _images(2)
	cap = _vol._cap
	_regarder(EN_BAS)
	await _images(60)
	_verifier(rig.clic_gauche and _joueur.velocity.y < -30.0 and absf(angle_difference(cap, _vol._cap)) < 0.01,
		"clic gauche maintenu, regard en bas : il pique (%.0f m/s), sans changer de cap" % -_joueur.velocity.y)
	clic = clic.duplicate()
	clic.pressed = false
	Input.parse_input_event(clic)
	_regarder(AU_REPOS)
	await _images(60)
	_verifier(_joueur.velocity.y > -4.5 and absf(rad_to_deg(rig.pitch_pivot.rotation.x) - AU_REPOS) < 0.1,
		"relâché, la vue remise : il ne pique plus")
	_vol.arreter()


func _taper(images: int, fois: int, entre: int) -> void:
	for i in fois:
		Input.action_press("sauter")
		await _images(images)
		Input.action_release("sauter")
		await _images(entre)


# Seuls deux appuis brefs, isolés, ferment la voile du planeur.
func _tester_fermer_la_voile() -> void:
	print("\n-- Fermer la voile --")
	for essai: Array in [["un appui bref", 2, 1, 4], ["trois appuis rapides", 2, 3, 4], ["dix appuis rapides", 2, 10, 4],
			["deux appuis tenus", 25, 2, 4], ["un appui tenu, puis un bref", 0, 0, 0]]:
		await _planer_ici()
		await _images(60)
		if essai[1] > 0:
			await _taper(essai[1], essai[2], essai[3])
		else:
			await _taper(40, 1, 4)
			await _taper(2, 1, 4)
		await _images(60)
		_verifier(_vol.etat == _vol.Etat.PLANE and _vol._voile.visible, "%s : la voile reste ouverte" % essai[0])
	await _planer_ici()
	await _images(60)
	await _taper(2, 2, 4)
	await _images(30)
	_verifier(not _vol.actif() and not _vol._voile.visible, "deux appuis brefs : elle se ferme")
	# Les mêmes, pressés et lâchés entre deux pas de calcul.
	await _planer_ici()
	await _images(60)
	for i in 2:
		Input.action_press("sauter")
		await physics_frame
		await physics_frame
		Input.action_release("sauter")
		for j in 4:
			await physics_frame
	await _images(30)
	_verifier(not _vol.actif() and _vol.fermee_par_le_joueur, "pareil d'un pas de calcul à l'autre, et l'on sait que c'est lui qui l'a fermée")
	await _voler()
	for fois: int in [2, 3, 8]:
		await _taper(2, fois, 4)
		await _images(40)
	_verifier(_vol.etat == _vol.Etat.COMBAT and _vol._voile.visible, "en plein combat, deux, trois ou huit appuis rapides : elle reste ouverte")
	await _voler(CIEL, 0.0, 0.2)
	await _jusqu_a(func() -> bool: return _vol.etat == _vol.Etat.RETOUR, 3.0)
	_placer(CIEL, 0.0)
	await _taper(2, 2, 4)
	await _images(30)
	_verifier(_vol.etat == _vol.Etat.RETOUR and _vol._voile.visible, "pendant la descente aussi")
	_verifier(_nb_de_lignes("sans effet : Le vol de combat est fini") == 2, "on lui dit qu'on ne remonte plus, une fois par appui")
	_vol.arreter()


# Jamais plus haut que « sauter » tenu depuis le début.
func _tester_le_plafond() -> void:
	print("\n-- Le plafond --")
	await _voler()
	Input.action_press("avancer")
	var depasse := -INF
	var ouverte := true
	for i in 600:
		# Un piqué, une remontée, et ainsi de suite ; « sauter » s'y ajoute à la fin.
		_regarder(EN_BAS if i % 90 < 30 and i < 400 else EN_HAUT)
		if i == 400:
			Input.action_press("sauter")
		await physics_frame
		depasse = maxf(depasse, _hauteur() - (CIEL.y + 6.0 * _vol._vif._temps))
		ouverte = ouverte and _vol._voile.visible
	_verifier(depasse < 0.05, "dix secondes de piqués et de remontées : jamais au-dessus (%.2f m)" % depasse)
	_verifier(ouverte and _vol.etat == _vol.Etat.COMBAT, "voile ouverte tout du long")
	_lacher_les_touches()


func _tester_un_dash() -> void:
	print("\n-- Un dash --")
	var fiche := Catalogue.obtenir_capacite("dash")
	var stats: Node = _joueur.get_node("StatsVitales")
	await _voler()
	var devant: Vector3 = _joueur.devant()
	var droite := devant.cross(Vector3.UP)
	for essai: Array in [["", devant], ["avancer", devant], ["reculer", -devant], ["pas_droite", droite], ["pas_gauche", -droite]]:
		_lacher_les_touches()
		_placer(CIEL, 0.0)
		await _images(30)
		_placer(CIEL, 0.0)
		if essai[0] != "":
			Input.action_press(essai[0])
		var mana: int = stats.mana_courante
		var parti: bool = _combat.lancer("dash")
		var cout: int = mana - stats.mana_courante
		var ouverte := true
		var images := 0
		while _combat.en_dash() and images < 60:
			await physics_frame
			images += 1
			ouverte = ouverte and _vol._voile.visible
		await physics_frame
		var ecart := _joueur.global_position - CIEL
		_verifier(parti and ecart.dot(essai[1]) > float(fiche["distance"]) - 0.4 and ecart.dot(essai[1]) < float(fiche["distance"]) + 0.6,
			"« %s » : %.1f m du bon côté" % [essai[0], ecart.dot(essai[1])])
		_verifier(absf(ecart.y) < 0.02 and ouverte and _vol.etat == _vol.Etat.COMBAT, "même hauteur (%+.2f m), voile ouverte" % ecart.y)
		_verifier(cout == int(fiche["cout_mana"]) and _combat.recharge_restante("dash") > float(fiche["delai_recharge"]) - 0.5,
			"même coût (%d) et même attente (%.1f s) qu'au sol" % [cout, _combat.recharge_restante("dash")])
	_verifier(not _combat.lancer("dash"), "pas deux fois de suite")
	_verifier(_nb_de_lignes("[vol] dash en vol : ") >= 5, "journal : une ligne par dash")
	_lacher_les_touches()
	_placer(CIEL, 0.0)
	await _images(40)
	_placer(CIEL, 0.0)
	_combat.lancer("dash")
	await _images(3)
	_combat.interrompre()
	await _images(3)
	_verifier(_vol._dash == Vector3.ZERO and _vol._voile.visible and _vol.etat == _vol.Etat.COMBAT, "coupé en route : il vole toujours")


# De suite, sans attente : dix pendant le combat, puis dix pendant la descente.
func _tester_dix_dashs() -> void:
	print("\n-- Dix dashs de suite --")
	_combat.sans_recharge = true
	for descente: bool in [false, true]:
		await _voler(CIEL, 0.0, 0.2 if descente else 60.0)
		if descente:
			await _jusqu_a(func() -> bool: return _vol.etat == _vol.Etat.RETOUR, 3.0)
			_placer(CIEL, 0.0)
			await _images(30)
		var etat: int = _vol.etat
		var avant := _hauteur()
		var monte := 0.0
		var ouverte := true
		var tenue := true
		var partis := 0
		for i in 600:
			if partis < 10 and not _combat.en_action():
				_lacher_les_touches()
				Input.action_press("pas_gauche" if partis % 2 == 0 else "pas_droite")
				_joueur.get_node("StatsVitales").restaurer_mana(100000)
				partis += 1 if _combat.lancer("dash") else 0
			elif partis == 10 and not _combat.en_action():
				break
			await physics_frame
			monte = maxf(monte, _hauteur() - avant)
			avant = _hauteur()
			ouverte = ouverte and _vol._voile.visible and _vol.etat == etat
			tenue = tenue and _vol._planeur.tenu()
		var ou := "descente" if descente else "combat"
		_verifier(partis == 10 and ouverte, "%s : %d dashs, voile ouverte avant, pendant et après" % [ou, partis])
		_verifier(monte < 0.02, "%s : aucune hauteur gagnée (%.2f m)" % [ou, monte])
		if descente:
			_verifier(tenue, "descente : les mains ne quittent pas la barre")
			_lacher_les_touches()
			await _images(30)
			_verifier(absf(_joueur.velocity.y + 7.0) < 0.1, "puis la descente reprend (%.1f m/s)" % _joueur.velocity.y)
	_lacher_les_touches()


# Dix dashs vers [param cap] depuis CIEL ; rend le plus loin atteint dans cette direction.
func _insister(cap: float) -> float:
	await _voler(CIEL, cap)
	var sens: Vector3 = _joueur.devant()
	var loin := -INF
	var partis := 0
	for i in 600:
		if not _combat.en_action():
			if partis == 10:
				break
			_joueur.get_node("StatsVitales").restaurer_mana(100000)
			partis += 1 if _combat.lancer("dash") else 0
		await physics_frame
		loin = maxf(loin, (_joueur.global_position - CIEL).dot(sens))
	_verifier(partis == 10 and _vol._voile.visible and _vol.etat == _vol.Etat.COMBAT, "dix dashs partis, voile ouverte")
	return loin


func _tester_le_mur() -> void:
	print("\n-- Un mur --")
	var mur := StaticBody3D.new()
	var forme := CollisionShape3D.new()
	forme.shape = BoxShape3D.new()
	(forme.shape as BoxShape3D).size = Vector3(20.0, 20.0, 0.4)
	mur.add_child(forme)
	mur.position = CIEL + Vector3(0.0, 0.0, 3.0)
	_scene.add_child(mur)
	var arretes := _nb_de_lignes("arrêté par un obstacle")
	var loin := await _insister(0.0)
	_verifier(loin > 1.5 and loin < 2.8, "le mur est à 2,8 m, il s'arrête à %.2f m" % loin)
	_verifier(_nb_de_lignes("arrêté par un obstacle") >= arretes + 10, "journal : arrêté par un obstacle")
	mur.free()


func _tester_la_barriere() -> void:
	print("\n-- Une barrière de foudre fermée --")
	var barriere := Barriere.new()
	barriere.position = CIEL + Vector3(0.0, -3.0, -3.0)  # son +Z regarde le héros
	_scene.add_child(barriere)
	await _voler()
	barriere.fermer()
	await _images(5)
	var loin := await _insister(PI)
	_verifier(loin > 1.0 and loin < 3.0, "elle est à 3 m, il s'arrête à %.2f m" % loin)
	barriere.free()


func _tester_hors_combat() -> void:
	print("\n-- Le vol plané ordinaire --")
	_vol.arreter()
	await _images(2)
	_vol.decoller()
	_verifier(not _combat.lancer("dash"), "pendant la montée : pas de dash")
	_placer(CIEL, 0.0)
	_vol._planer()
	await _images(10)
	_verifier(_vol.etat == _vol.Etat.PLANE and not _combat.lancer("dash"), "en planant : pas de dash")
	_verifier(not "Dash" in _vol._vif._rappel.text, "ni rappel du dash")
	_vol.arreter()


# Venu en volant se poser sur une île fermée, dash compris : la foudre tombe.
func _tester_l_ile_fermee() -> void:
	print("\n-- Une île fermée --")
	var evenement := _scene.get_node("Essais/EvenementManche")
	var iles := _scene.get_node("Essais/IlesVolantes")
	evenement.set_process(false)
	iles.faire_surgir()
	await _jusqu_a(func() -> bool: return iles.presentes, 30.0)
	evenement._presenter("iles", true)
	evenement._fermer_le_chemin()
	await _images(10)
	_verifier(_vol._iles_fermees(), "la foudre ferme les îles")
	var ile: Vector3 = iles.to_global(iles.centre(0))
	var vers := Vector3(1.0, 0.0, 0.0)
	var depart := ile - vers * (float(iles.positions[0].w) + 3.0) + Vector3.UP * 3.0
	var foudres := _nb_de_lignes("foudroyé")
	await _voler(depart, atan2(vers.x, vers.z))
	_verifier(_combat.lancer("dash"), "il dashe vers l'île")
	await _images(30)
	Input.action_press("avancer")
	Input.action_press("descendre")
	await _jusqu_a(func() -> bool: return not _vol.actif(), 10.0)
	_lacher_les_touches()
	await _images(20)
	_verifier(iles.pose_dessus(_joueur.global_position) and _nb_de_lignes("foudroyé") == foudres + 1,
		"posé dessus : foudroyé une fois (%d)" % (_nb_de_lignes("foudroyé") - foudres))


# Les autres cartes gardent le vol de combat d'avant.
func _tester_ailleurs() -> void:
	_combat = _joueur.get_node("CombatJoueur")
	_verifier(not Catalogue.systeme_actif("vol_combat_vif") and _vol._vif == null, "système éteint")
	await _voler()
	_verifier(not _combat.lancer("dash"), "pas de dash en vol de combat")
	_regarder(EN_BAS)
	Input.action_press("avancer")
	await _images(60)
	_verifier(absf(_hauteur() - CIEL.y) < 0.05 and absf(Vector2(_joueur.velocity.x, _joueur.velocity.z).length() - 10.0) < 0.1,
		"le regard ne change ni la hauteur ni la vitesse")
	_lacher_les_touches()
	_vol.arreter()
	await _planer_ici(EN_BAS)
	await _images(60)
	_verifier(is_equal_approx(_joueur.velocity.y, -4.0), "en planeur, le regard seul ne pique pas")
	await _taper(2, 1, 2)
	_verifier(not _vol.actif(), "et un seul appui sur « sauter » ferme la voile")
