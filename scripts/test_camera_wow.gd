extends SceneTree
## =============================================================================
## test_camera_wow.gd — Caméra, souris et déplacement comme dans WoW (#95)
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_camera_wow.gd
##
## La souris et le clavier sont de vrais évènements injectés dans le moteur.
## Sans fenêtre, la capture de la souris n'existe pas : on vérifie ici le cap,
## la caméra et l'état du curseur que tient camera_rig.gd, pas le curseur réel.

const AGENT := preload("res://scripts/debug_agent.gd")
const GAUCHE := MOUSE_BUTTON_LEFT
const DROIT := MOUSE_BUTTON_RIGHT
const MONDE := Vector2(300, 300)  # un point de l'écran sans interface
## Une erreur de script interrompt un test sans le faire échouer : on compte
## les contrôles. À mettre à jour quand on en ajoute.
const NB_CONTROLES := 65
## Une grande dalle vide, loin au-dessus des arbres : rien n'arrête la course.
const ALTITUDE := 60.0

var _scene: Node
var _joueur: CharacterBody3D
var _chevalier: Node3D
var _rig: Node3D
var _combat: Node
var _lecteur: AnimationPlayer
var _ennemi: CharacterBody3D
var _hud: Node
var _echecs := 0
var _controles := 0


## Un autre script qui lit la souris, comme celui des dialogues.
class Ecouteur extends Node:
	var boutons: Array[InputEventMouseButton] = []
	var chemin := 0.0

	func _input(evenement: InputEvent) -> void:
		if evenement is InputEventMouseMotion:
			chemin += evenement.relative.length()

	func _unhandled_input(evenement: InputEvent) -> void:
		if evenement is InputEventMouseButton:
			boutons.append(evenement)


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Tests de la caméra et de la souris ===")
	root.size = Vector2i(1280, 720)
	await _tester_clic_gauche()
	await _tester_clic_gauche_court()
	await _tester_clic_droit()
	await _tester_deux_boutons()
	await _tester_marche_arriere()
	await _tester_pivot_et_pas_de_cote()
	await _tester_retour_de_la_camera()
	await _tester_souris_toujours_rendue()
	await _tester_interface()
	await _tester_clic_droit_bref()
	await _tester_parler_au_pnj()
	await _tester_designer_un_ennemi()
	await _tester_fouiller_un_corps()
	await _tester_attaque()
	await _tester_dash()
	await _tester_vol_plane()
	await _tester_retour_au_spawn()
	await _tester_agent()
	if _controles != NB_CONTROLES:
		_echecs += 1
		print("[ECHEC] %d contrôles faits sur %d : un test s'est arrêté en route" % [_controles, NB_CONTROLES])
	print("=== %d échec(s) sur %d contrôles ===" % [_echecs, _controles])
	quit(1 if _echecs > 0 else 0)


## --- Outils ------------------------------------------------------------------

## Scène neuve, ennemis immobiles et loin du joueur, qui regarde vers -Z, au
## milieu d'une dalle dégagée.
func _charger() -> void:
	if _scene != null:
		_scene.free()
	root.get_node("Joueur").personnage.restaurer_tout()
	_scene = load("res://scenes/main.tscn").instantiate()
	root.add_child(_scene)
	_joueur = _scene.get_node("Player")
	_chevalier = _joueur.get_node("Knight")
	_rig = _joueur.get_node("CameraPivot")
	_combat = _joueur.get_node("CombatJoueur")
	_lecteur = _joueur.get_node("AnimationPlayer")
	_hud = _scene.get_node("Hud")
	for e in _scene.get_node("Ennemis").get_children():
		e.set_physics_process(false)
	_ennemi = _scene.get_node("Ennemis").get_child(0)  # n'importe lequel
	var dalle := StaticBody3D.new()
	var forme := CollisionShape3D.new()
	forme.shape = BoxShape3D.new()
	forme.shape.size = Vector3(200.0, 1.0, 200.0)
	dalle.add_child(forme)
	dalle.position = Vector3(0.0, ALTITUDE - 0.5, 0.0)
	_scene.add_child(dalle)
	_joueur.global_position = Vector3(0.0, ALTITUDE + 0.05, 0.0)
	await _attendre(0.5)


## Loin des troncs du départ : à 10 m/s, une seconde de course les atteint.
func _en_plaine() -> void:
	_joueur.global_position = Vector3(30.0, 0.1, -20.0)
	_joueur.reset_physics_interpolation()
	await _attendre(0.3)


func _verifier(ok: bool, texte: String) -> void:
	_controles += 1
	print("[OK] " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


## Temps de JEU (images physiques), indépendant de la vitesse de la machine.
func _attendre(duree: float) -> void:
	for i in roundi(duree * Engine.physics_ticks_per_second):
		await physics_frame
	await process_frame


func _bouton(bouton: MouseButton, appuye: bool, position := MONDE) -> void:
	var clic := InputEventMouseButton.new()
	clic.button_index = bouton
	clic.pressed = appuye
	clic.position = root.get_final_transform() * position
	Input.parse_input_event(clic)
	await process_frame


## Déplace la souris de [param pixels], en [param nombre] évènements.
func _bouger(pixels: Vector2, position := MONDE, nombre := 10) -> void:
	for i in nombre:
		var mouvement := InputEventMouseMotion.new()
		mouvement.position = root.get_final_transform() * position
		mouvement.relative = root.get_final_transform().basis_xform(pixels / nombre)
		Input.parse_input_event(mouvement)
		await process_frame


## Déplacement horizontal de souris, depuis l'appui, qui tourne la caméra de
## [param degres] : les premiers pixels, jusqu'au seuil, ne la tournent pas.
func _pixels(degres: float) -> Vector2:
	return Vector2(deg_to_rad(degres) / _rig.sensibilite + signf(degres) * _seuil(), 0.0)


func _seuil() -> float:
	return Catalogue.reglage("souris_seuil_rotation_px")


func _touche(code: Key, appuyee: bool) -> void:
	var touche := InputEventKey.new()
	touche.physical_keycode = code
	touche.pressed = appuyee
	Input.parse_input_event(touche)
	await process_frame


func _plat(v: Vector3) -> Vector2:
	return Vector2(v.x, v.z)


## Déplacement horizontal (x, z) pendant [param duree] secondes.
func _trajet(duree: float) -> Vector2:
	var depart := _joueur.global_position
	await _attendre(duree)
	return _plat(_joueur.global_position - depart)


func _regard_camera() -> Vector2:
	return _plat(-_rig.global_basis.z).normalized()


func _regard_chevalier() -> Vector2:
	return _plat(_chevalier.global_basis.z).normalized()


func _cap() -> Vector2:
	return _plat(_joueur.devant())


## Angle en degrés entre deux directions.
func _ecart(a: Vector2, b: Vector2) -> float:
	return absf(rad_to_deg(a.angle_to(b)))


## --- Tests -------------------------------------------------------------------

func _tester_clic_gauche() -> void:
	await _charger()
	await _en_plaine()
	await _touche(KEY_W, true)
	await _attendre(0.3)
	await _bouton(GAUCHE, true)
	_bouger(_pixels(179.0))
	var trajet := await _trajet(1.0)
	_verifier(_ecart(trajet, Vector2.UP) < 1.0 and absf(trajet.length() - _joueur.vitesse) < 0.2,
		"W + clic gauche : la route ne change pas (%.1f° d'écart, %.2f m en 1 s)" % [
		_ecart(trajet, Vector2.UP), trajet.length()])
	_verifier(_ecart(_regard_camera(), _regard_chevalier()) > 178.0,
		"on voit son visage : caméra et chevalier face à face (%.1f°)" % [
		_ecart(_regard_camera(), _regard_chevalier())])
	await _attendre(1.0)
	_verifier(_ecart(_regard_camera(), _regard_chevalier()) > 178.0,
		"tant que le clic est tenu, la caméra ne revient pas (%.1f°)" % [
		_ecart(_regard_camera(), _regard_chevalier())])
	await _bouton(GAUCHE, false)
	await _touche(KEY_W, false)


func _tester_clic_gauche_court() -> void:
	await _charger()
	_ennemi.global_position = _joueur.global_position + Vector3(0.0, 0.0, -1.5)
	await _attendre(0.1)
	var mana: int = _combat.stats.mana_courante
	var pv: int = _ennemi.personnage.obtenir_pv()
	await _bouton(GAUCHE, true)
	await _bouton(GAUCHE, false)
	await _attendre(1.0)
	_verifier(_combat.stats.mana_courante == mana and _ennemi.personnage.obtenir_pv() == pv
		and _lecteur.current_animation == "kaykit/Idle_A",
		"clic gauche court, ennemi à portée : aucune attaque (mana %d -> %d, PV ennemi %d -> %d)" % [
		mana, _combat.stats.mana_courante, pv, _ennemi.personnage.obtenir_pv()])
	_verifier(_ecart(_regard_camera(), Vector2.UP) < 0.1 and _ecart(_cap(), Vector2.UP) < 0.1,
		"clic gauche court : ni la caméra ni le héros ne tournent")


func _tester_clic_droit() -> void:
	await _charger()
	await _bouton(GAUCHE, true)
	await _bouger(_pixels(90.0))
	await _bouton(GAUCHE, false)
	var vue := _regard_camera()
	_verifier(_ecart(_cap(), Vector2.UP) < 0.1 and _ecart(vue, Vector2.RIGHT) < 0.5,
		"immobile, clic gauche : la caméra regarde à droite, le cap reste")
	await _bouton(DROIT, true)
	_verifier(_ecart(_cap(), vue) < 0.1,
		"appui sur le clic droit : le héros s'aligne sur la caméra (%.1f°)" % _ecart(_cap(), vue))
	await _bouger(_pixels(60.0))
	_verifier(_ecart(_regard_camera(), vue) > 59.0 and _ecart(_cap(), _regard_camera()) < 0.1,
		"clic droit + souris : caméra et cap tournent ensemble de %.1f°" % _ecart(_cap(), vue))
	await _touche(KEY_W, true)
	var trajet := await _trajet(0.5)
	await _touche(KEY_W, false)
	_verifier(_ecart(trajet, _regard_camera()) < 1.0 and _ecart(_regard_chevalier(), _cap()) < 1.0,
		"W part dans le nouveau cap, le chevalier regarde devant lui")
	await _bouton(DROIT, false)


func _tester_deux_boutons() -> void:
	for ordre in [[GAUCHE, DROIT], [DROIT, GAUCHE]]:
		await _charger()
		await _en_plaine()
		var nom := "gauche puis droit" if ordre[0] == GAUCHE else "droit puis gauche"
		await _bouton(ordre[0], true)
		var seul := await _trajet(0.3)
		await _bouton(ordre[1], true)
		var trajet := await _trajet(1.0)
		_verifier(seul.length() < 0.01 and _ecart(trajet, _cap()) < 1.0
			and absf(trajet.length() - _joueur.vitesse) < 0.2,
			"%s : un seul bouton %.2f m, les deux %.2f m en 1 s" % [
			nom, seul.length(), trajet.length()])
		await _bouton(ordre[0], false)
		await _attendre(0.1)
		var arret := await _trajet(0.5)
		await _bouton(ordre[1], false)
		_verifier(arret.length() < 0.01, "%s : il s'arrête dès qu'un bouton est lâché" % nom)


func _tester_marche_arriere() -> void:
	await _charger()
	await _en_plaine()
	await _touche(KEY_S, true)
	await _attendre(0.2)
	var trajet := await _trajet(1.0)
	var animation := _lecteur.current_animation
	var attendu: float = _joueur.vitesse * _joueur.part_recul
	_verifier(_ecart(trajet, Vector2.DOWN) < 1.0 and absf(trajet.length() - attendu) < 0.1,
		"S : recule de %.2f m en 1 s, contre %.2f m en avant" % [trajet.length(), _joueur.vitesse])
	_verifier(_ecart(_regard_chevalier(), Vector2.UP) < 0.5 and _ecart(_cap(), Vector2.UP) < 0.1
		and animation == "recul/Walking_Backwards",
		"S : ne se retourne pas (%.1f°), animation %s" % [
		_ecart(_regard_chevalier(), Vector2.UP), animation])
	await _touche(KEY_S, false)
	await _attendre(0.3)
	_verifier(_lecteur.current_animation == "kaykit/Idle_A" and _lecteur.get_playing_speed() == 1.0,
		"S lâché : retour au repos")


func _tester_pivot_et_pas_de_cote() -> void:
	await _charger()
	await _touche(KEY_D, true)
	var trajet := await _trajet(0.4)
	await _touche(KEY_D, false)
	await _attendre(0.3)
	var angle := rad_to_deg(Vector2.UP.angle_to(_cap()))
	_verifier(trajet.length() < 0.01 and angle > 40.0 and _ecart(_cap(), _regard_camera()) < 0.1
		and _ecart(_regard_chevalier(), _cap()) < 1.0,
		"D : le héros tourne de %.0f° à droite sur place, la caméra suit" % angle)
	await _touche(KEY_A, true)
	await _attendre(0.4)
	await _touche(KEY_A, false)
	_verifier(_ecart(_cap(), Vector2.UP) < 15.0, "A : il revient vers la gauche")

	for cas in [[KEY_Q, false, "Q", -1.0], [KEY_E, false, "E", 1.0],
			[KEY_A, true, "clic droit + A", -1.0], [KEY_D, true, "clic droit + D", 1.0]]:
		await _charger()
		if cas[1]:
			await _bouton(DROIT, true)
		await _touche(cas[0], true)
		trajet = await _trajet(0.5)
		await _touche(cas[0], false)
		if cas[1]:
			await _bouton(DROIT, false)
		_verifier(_ecart(trajet, Vector2(cas[3], 0.0)) < 1.0 and trajet.length() > 2.0
			and _ecart(_cap(), Vector2.UP) < 0.1 and _ecart(_regard_chevalier(), Vector2.UP) < 0.5,
			"%s : pas de côté de %.2f m, sans tourner" % [cas[2], trajet.x])


func _tester_retour_de_la_camera() -> void:
	await _charger()
	await _bouton(GAUCHE, true)
	await _bouger(_pixels(120.0))
	await _bouton(GAUCHE, false)
	await _attendre(1.0)
	_verifier(absf(_ecart(_regard_camera(), _cap()) - 120.0) < 0.5,
		"immobile : la caméra reste où on l'a laissée (%.1f°)" % _ecart(_regard_camera(), _cap()))
	await _touche(KEY_W, true)
	var plus_grand_pas := 0.0
	var temps := 0.0
	var avant := _regard_camera()
	while _ecart(_regard_camera(), _cap()) > 5.0 and temps < 6.0:
		await physics_frame
		temps += 1.0 / Engine.physics_ticks_per_second
		plus_grand_pas = maxf(plus_grand_pas, _ecart(avant, _regard_camera()))
		avant = _regard_camera()
	_verifier(_ecart(_regard_camera(), _cap()) <= 5.0 and temps > 0.5 and plus_grand_pas < 10.0
		and _ecart(_cap(), Vector2.UP) < 0.1,
		"en marche : elle revient derrière lui en %.1f s, sans saut (%.1f° au plus par image)" % [
		temps, plus_grand_pas])
	await _touche(KEY_W, false)


## La capture elle-même ne se voit pas sans fenêtre : on lit l'état du rig.
func _tester_souris_toujours_rendue() -> void:
	await _charger()
	await _bouton(GAUCHE, true)
	var avant_mouvement: bool = _rig.curseur_cache
	await _bouger(_pixels(10.0))
	_verifier(not avant_mouvement and _rig.curseur_cache
		and _rig.position_curseur.distance_to(MONDE) < 0.5,
		"curseur caché dès que la caméra tourne, position retenue %s" % _rig.position_curseur)
	await _bouton(GAUCHE, false)
	_verifier(not _rig.curseur_cache, "clic lâché : curseur rendu")

	# Les gestes de #74 : le sac est ouvert, le curseur capturé est au centre,
	# donc sur le panneau, et les boutons sont lâchés dans les deux ordres.
	_hud._basculer_panneau(_hud.panneau_sac)
	await process_frame
	var sur_le_sac: Vector2 = _hud.panneau_sac.get_global_rect().get_center()
	for ordre in [[DROIT, GAUCHE], [GAUCHE, DROIT]]:
		await _bouton(DROIT, true)
		await _bouger(_pixels(10.0), sur_le_sac)
		await _bouton(GAUCHE, true, sur_le_sac)
		await _bouton(ordre[0], false, sur_le_sac)
		var encore: bool = _rig.curseur_cache
		await _bouton(ordre[1], false, sur_le_sac)
		var vue := _regard_camera()
		await _bouger(_pixels(40.0), sur_le_sac)
		_verifier(encore and not _rig.curseur_cache and not _rig.en_rotation()
			and _ecart(vue, _regard_camera()) < 0.01,
			"boutons lâchés sur le sac, %s d'abord : curseur rendu, caméra arrêtée" % [
			"droit" if ordre[0] == DROIT else "gauche"])

	await _bouton(DROIT, true)
	await _bouger(_pixels(10.0))
	_rig.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	_verifier(not _rig.curseur_cache and not _rig.en_rotation(), "fenêtre quittée (Alt+Tab) : curseur rendu")
	await _bouton(DROIT, false)

	# Relâchement jamais reçu : l'appui passe par la fenêtre sans passer par
	# Input, qui sait donc que le bouton n'est pas tenu.
	var appui := InputEventMouseButton.new()
	appui.button_index = DROIT
	appui.pressed = true
	appui.position = MONDE
	root.push_input(appui, true)
	var tenu: bool = _rig.en_rotation()
	await process_frame
	await process_frame
	_verifier(tenu and not _rig.en_rotation(), "relâchement perdu : le filet de sécurité rend la souris")

	await _bouton(DROIT, true)
	await _bouger(_pixels(10.0))
	var parent := _rig.get_parent()
	parent.remove_child(_rig)
	_verifier(not _rig.curseur_cache and not _rig.en_rotation(), "scène quittée : curseur rendu")
	parent.add_child(_rig)
	await _bouton(DROIT, false)


func _tester_interface() -> void:
	await _charger()
	_hud._basculer_panneau(_hud.panneau_sac)
	await process_frame
	var minimap: Control = _scene.get_node("Minimap/ZoneMinimap/Cadre")
	var cibles := {"panneau": _hud.panneau_sac, "minimap": minimap,
		"bouton": _hud.bouton_profil, "case 1": _hud.emplacements_sorts[0]}
	for nom in cibles:
		for bouton in [GAUCHE, DROIT]:
			var mana: int = _combat.stats.mana_courante
			var vue := _regard_camera()
			var ouvert: Panel = _hud.panneau_ouvert
			var centre: Vector2 = cibles[nom].get_global_rect().get_center()
			await _bouton(bouton, true, centre)
			await _bouger(_pixels(30.0))  # glisse dans le monde, puis revient
			await _bouger(_pixels(-10.0), centre)
			var tourne: bool = _rig.en_rotation() or _ecart(vue, _regard_camera()) > 0.01
			await _bouton(bouton, false, centre)
			await _attendre(0.1)
			var effet := true
			if bouton == GAUCHE and nom == "case 1":
				effet = _combat.stats.mana_courante < mana
			elif bouton == GAUCHE and nom == "bouton":
				effet = _hud.panneau_ouvert != ouvert
			_verifier(not tourne and effet, "clic %s qui commence sur %s : la caméra ne tourne pas%s" % [
				"gauche" if bouton == GAUCHE else "droit", nom,
				", le clic garde son effet" if bouton == GAUCHE else ""])

	# Curseur caché, l'autre bouton ne doit rien déclencher sous lui.
	_hud._fermer_tous_les_panneaux()
	await _bouton(DROIT, true)
	await _bouger(_pixels(10.0))
	var sur_le_bouton: Vector2 = _hud.bouton_sac.get_global_rect().get_center()
	await _bouton(GAUCHE, true, sur_le_bouton)
	var trajet := await _trajet(0.3)
	await _bouton(GAUCHE, false, sur_le_bouton)
	await _bouton(DROIT, false, sur_le_bouton)
	_verifier(_hud.panneau_ouvert == null and trajet.length() > 1.0,
		"curseur caché au-dessus d'un bouton : le second clic fait avancer, sans ouvrir de panneau")


## Un clic droit bref doit rester lisible par les autres scripts (parler à un
## PNJ, désigner un ennemi) : appui, petit mouvement et relâchement.
func _tester_clic_droit_bref() -> void:
	await _charger()
	var ecouteur := Ecouteur.new()
	_scene.add_child(ecouteur)
	_scene.move_child(ecouteur, 0)  # avant Player : il reçoit _input après la caméra
	for pixels in [0.0, 5.0]:
		ecouteur.boutons.clear()
		ecouteur.chemin = 0.0
		await _bouton(DROIT, true)
		if pixels > 0.0:
			await _bouger(Vector2(pixels, 0.0))
		await _bouton(DROIT, false)
		var recus := ecouteur.boutons
		_verifier(recus.size() == 2 and recus[0].pressed and not recus[1].pressed
			and recus[0].position.distance_to(MONDE) < 0.5
			and absf(ecouteur.chemin - pixels) < 0.1 and not _rig.curseur_cache,
			"clic droit bref, %.0f pixels : les autres scripts voient %d évènements de bouton et %.1f pixels" % [
			pixels, recus.size(), ecouteur.chemin])


## Clic bref pendant lequel la souris glisse de [param pixels]. Tout part dans la
## même image : la durée du geste ne dépend pas de la vitesse de la machine.
func _clic_bref(bouton: MouseButton, position: Vector2, pixels: float) -> void:
	_bouton(bouton, true, position)
	_bouger(Vector2(pixels, 0.0), position, 1)
	await _bouton(bouton, false, position)
	await process_frame


## Le vrai geste sur Maëlle et Gaspard : glisser tourne la caméra, un clic bref
## (la main tremble de 4 pixels) ouvre le dialogue ou la boutique.
func _tester_parler_au_pnj() -> void:
	for cas in [["Maelle", "Dialogue"], ["Gaspard", "Boutique"]]:
		await _charger()
		var pnj: Node3D = _scene.get_node("Pnjs/" + cas[0])
		var fenetre: CanvasLayer = _scene.get_node(cas[1])
		# Face au PNJ, du côté où il regarde : rien ne le cache.
		_joueur.global_position = pnj.global_position + (
			Vector3(0.0, 0.05, 2.5) if cas[0] == "Maelle" else Vector3(-2.5, 0.05, 0.0))
		var vers := _plat(pnj.global_position - _joueur.global_position)
		_rig.rotation.y = atan2(-vers.x, -vers.y)
		_rig.aligner_le_heros()
		await _attendre(0.3)
		for glisse in [40.0, 4.0]:
			var vue := _regard_camera()
			var sur_lui := root.get_camera_3d().unproject_position(
				pnj.global_position + Vector3(0.0, 1.2, 0.0))
			await _clic_bref(DROIT, sur_lui, glisse)
			var tourne := _ecart(vue, _regard_camera())
			var attendu := rad_to_deg(maxf(glisse - _seuil(), 0.0) * _rig.sensibilite)
			_verifier(fenetre.est_ouvert() == (glisse <= _seuil()) and absf(tourne - attendu) < 0.1
				and not _rig.en_rotation() and not _rig.curseur_cache,
				"clic droit sur %s, souris déplacée de %.0f pixels : %s ouvert=%s, caméra tournée de %.1f°, curseur rendu" % [
				cas[0], glisse, cas[1], fenetre.est_ouvert(), tourne])


## Le même geste sur un ennemi le prend pour cible (ciblage.gd), et tourner la
## caméra ensuite ne la fait pas perdre.
func _tester_designer_un_ennemi() -> void:
	await _charger()
	var ciblage: Node = _joueur.get_node("Ciblage")
	_ennemi.global_position = _joueur.global_position + Vector3(-1.5, 0.0, -5.0)
	await _attendre(0.2)
	for glisse in [40.0, 4.0]:
		var vue := _regard_camera()
		var sur_lui := root.get_camera_3d().unproject_position(
			_ennemi.global_position + Vector3(0.0, 1.2, 0.0))
		await _clic_bref(DROIT, sur_lui, glisse)
		var tourne := _ecart(vue, _regard_camera())
		_verifier((ciblage.cible_actuelle() == _ennemi) == (glisse <= _seuil())
			and absf(tourne - rad_to_deg(maxf(glisse - _seuil(), 0.0) * _rig.sensibilite)) < 0.1
			and _ecart(_cap(), _regard_camera()) < 0.1
			and not _rig.en_rotation() and not _rig.curseur_cache,
			"clic droit sur un ennemi, souris déplacée de %.0f pixels : cible=%s, caméra tournée de %.1f°, curseur rendu" % [
			glisse, ciblage.cible_actuelle() != null, tourne])
	for bouton in [GAUCHE, DROIT]:
		await _bouton(bouton, true)
		await _bouger(_pixels(60.0))
		await _bouton(bouton, false)
	await _bouton(GAUCHE, true)
	await _bouton(GAUCHE, false)
	_verifier(ciblage.cible_actuelle() == _ennemi,
		"tourner la caméra à gauche, à droite, puis un clic gauche court : la cible reste")
	await _clic_bref(DROIT, MONDE, 0.0)
	_verifier(ciblage.cible_actuelle() == null, "clic droit bref dans le vide : cible perdue")


## Sur un corps, le clic droit bref fouille même si la souris glisse ; maintenu,
## il ne fait que tourner la caméra (butin_joueur.gd).
func _tester_fouiller_un_corps() -> void:
	await _charger()
	var inventaire: Inventaire = root.get_node("Joueur").inventaire
	_ennemi.global_position = _joueur.global_position + Vector3(-1.0, 0.0, -1.8)
	_ennemi.subir_degats(100000)
	_ennemi.butin = {"id": "epee", "rarete": "rare", "quantite": 1}
	await _attendre(0.2)
	var avant := inventaire.compter("epee:rare")
	for maintenu in [true, false]:
		var vue := _regard_camera()
		var sur_lui := root.get_camera_3d().unproject_position(
			_ennemi.global_position + Vector3(0.0, 0.4, 0.0))
		if maintenu:
			_bouton(DROIT, true, sur_lui)
			await _bouger(Vector2(20.0, 0.0), sur_lui)
			# Temps réel : c'est lui que mesure la fouille.
			await create_timer(0.1 + Catalogue.reglages_butin()["appui_fouille_max_ms"] / 1000.0,
				true, false, true).timeout
			await _bouton(DROIT, false, sur_lui)
		else:
			await _clic_bref(DROIT, sur_lui, 20.0)
		var pris := inventaire.compter("epee:rare") - avant
		_verifier(pris == (0 if maintenu else 1) and _ennemi.butin.is_empty() == (pris == 1)
			and _ecart(vue, _regard_camera()) > 2.0 and not _rig.curseur_cache,
			"clic droit %s sur un corps : %d objet pris, curseur rendu" % [
			"maintenu" if maintenu else "bref", pris])


func _tester_attaque() -> void:
	await _charger()
	# Ennemi à droite du héros, qui court tout droit.
	_ennemi.global_position = _joueur.global_position + Vector3(1.6, 0.0, 0.0)
	await _attendre(0.1)
	await _touche(KEY_1, true)
	await _touche(KEY_1, false)
	await _attendre(0.2)
	_verifier(_ecart(_regard_chevalier(), Vector2.RIGHT) < 5.0 and _ecart(_cap(), Vector2.UP) < 0.1,
		"attaque : le chevalier regarde l'ennemi, le cap ne change pas")
	await _touche(KEY_W, true)
	var trajet := await _trajet(0.2)
	_verifier(_ecart(trajet, Vector2.UP) < 1.0 and _ecart(_regard_chevalier(), Vector2.UP) > 45.0,
		"W pendant le coup : il court dans son cap, tourné vers l'ennemi")
	await _touche(KEY_W, false)
	await _attendre(0.8)
	_verifier(_ecart(_regard_chevalier(), Vector2.UP) < 1.0,
		"après le coup : il regarde de nouveau devant lui (%.1f°)" % _ecart(_regard_chevalier(), Vector2.UP))


func _tester_dash() -> void:
	await _charger()
	await _touche(KEY_D, true)
	await _attendre(0.5)
	await _touche(KEY_D, false)
	await _bouton(GAUCHE, true)
	await _bouger(_pixels(100.0))
	var depart := _joueur.global_position
	await _touche(KEY_3, true)
	await _touche(KEY_3, false)
	await _attendre(0.7)
	await _bouton(GAUCHE, false)
	var trajet := _plat(_joueur.global_position - depart)
	_verifier(_ecart(trajet, _cap()) < 1.0 and absf(trajet.length() - 4.0) < 0.1
		and _ecart(_cap(), Vector2.UP) > 40.0,
		"dash : %.2f m dans le cap du héros, pas dans celui de la caméra" % trajet.length())


## En vol plané aussi, le clic gauche regarde autour sans changer la route, et
## le clic droit dirige.
func _tester_vol_plane() -> void:
	await _charger()
	var vol: Node3D = _joueur.get_node("VolPlane")
	await _bouton(DROIT, true)
	await _bouger(_pixels(60.0))
	await _bouton(DROIT, false)
	await _touche(KEY_W, true)
	await _attendre(0.2)
	# Chute lente, le temps de tout essayer en l'air : decoller() relit vol.json,
	# les valeurs propres à ce vol se passent en paramètre.
	vol.decoller({"chute_par_seconde": 0.2})
	await _touche(KEY_W, false)
	while vol.etat == vol.Etat.MONTEE:
		await physics_frame
	await _attendre(0.5)
	var route := _cap()
	await _bouton(GAUCHE, true)
	await _bouger(_pixels(150.0))
	await _attendre(0.3)
	var trajet := await _trajet(0.7)
	_verifier(vol.actif() and _ecart(trajet, route) < 1.0 and _ecart(route, Vector2.UP) > 59.0
		and _ecart(_regard_camera(), route) > 149.0,
		"vol plané, clic gauche : la route ne change pas (%.1f° d'écart), on voit son visage" % _ecart(trajet, route))
	await _bouton(GAUCHE, false)
	await _attendre(2.0)
	_verifier(vol.actif() and _ecart(_regard_camera(), route) < 5.0,
		"vol plané, clic lâché : la caméra revient derrière lui (%.1f°)" % _ecart(_regard_camera(), route))
	await _bouton(DROIT, true)
	await _bouger(_pixels(40.0))
	await _attendre(1.0)
	trajet = await _trajet(0.3)
	_verifier(vol.actif() and _ecart(trajet, _regard_camera()) < 2.0 and _ecart(trajet, route) > 35.0,
		"vol plané, clic droit : il vole où regarde la caméra (%.1f° d'écart)" % _ecart(trajet, _regard_camera()))
	await _touche(KEY_A, true)
	await _attendre(0.2)
	trajet = await _trajet(0.2)
	await _touche(KEY_A, false)
	await _bouton(DROIT, false)
	_verifier(vol.actif() and rad_to_deg(_cap().angle_to(trajet)) < -5.0,
		"vol plané, clic droit + A : il part vers la gauche (%.1f°)" % rad_to_deg(_cap().angle_to(trajet)))
	vol.arreter()
	await _attendre(0.5)
	await _touche(KEY_W, true)
	trajet = await _trajet(0.3)
	await _touche(KEY_W, false)
	_verifier(not vol.actif() and _ecart(trajet, _regard_camera()) < 5.0
		and _ecart(_regard_chevalier(), trajet) < 5.0,
		"fin du vol : le héros, sa route et la caméra gardent la même direction")


func _tester_retour_au_spawn() -> void:
	await _charger()
	await _bouton(DROIT, true)
	await _bouger(_pixels(70.0))
	await _bouton(DROIT, false)
	_ennemi.global_position = _joueur.global_position + Vector3(0.0, 0.0, 1.6)
	await _attendre(0.1)
	await _touche(KEY_1, true)
	await _touche(KEY_1, false)
	await _attendre(0.1)
	_combat.recevoir_degats(1000)
	await _attendre(0.6)
	_verifier(_ecart(_cap(), _regard_camera()) < 0.1 and _ecart(_regard_chevalier(), _cap()) < 1.0,
		"mort en pleine attaque, retour au spawn : héros, cap et caméra dans la même direction")
	await _touche(KEY_W, true)
	var trajet := await _trajet(0.5)
	await _touche(KEY_W, false)
	_verifier(_ecart(trajet, _regard_camera()) < 1.0, "puis W avance droit devant la caméra")


func _tester_agent() -> void:
	await _charger()
	var agent: Node = AGENT.new()
	agent.ecouter_tcp = false
	root.add_child(agent)
	await agent._executer_ligne("tourner 90")
	var depart := _joueur.global_position
	await agent._executer_ligne("avancer 0.5")
	var trajet := _plat(_joueur.global_position - depart)
	_verifier(_ecart(trajet, Vector2.RIGHT) < 1.0 and trajet.length() > 2.0,
		"agent : « tourner 90 » puis « avancer » part à droite")
	var resultat: Dictionary = await agent._executer_ligne("aller_vers 0 0 0 10")
	_verifier(resultat.ok, "agent : « aller_vers » revient au départ (reste %.2f m)" % resultat.distance_restante)
	agent.free()
