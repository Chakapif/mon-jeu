extends "res://scripts/test_longue_vue.gd"
## =============================================================================
## test_visee_en_pause.gd — Viser à la longue-vue met tout le jeu en pause
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_visee_en_pause.gd
## Reprend les aides de test_longue_vue.gd, qui teste l'objet, le vol et le zoom.

const Projectile := preload("res://scripts/projectile.gd")
const Vagues := preload("res://scripts/vagues.gd")
const EcranFin := preload("res://scripts/ecran_fin.gd")

var _temoin_pause: TemoinPause
var _terminal: Node
var _dossier := ""
var _notees: Array[String] = []  # les lignes [longue_vue] du fichier de partie


## Compte ce que la pause fait à un nœud ordinaire de la carte.
class TemoinPause extends Node:
	var pauses := 0
	var reprises := 0
	var temps := 0.0

	func _notification(quoi: int) -> void:
		pauses += int(quoi == NOTIFICATION_PAUSED)
		reprises += int(quoi == NOTIFICATION_UNPAUSED)

	func _physics_process(delta: float) -> void:
		temps += delta


func _lancer() -> void:
	_donnees = root.get_node("Joueur")
	root.get_node("Sauvegarde").chemin_carnet = CARNET
	print("=== Viser met le jeu en pause ===")
	await _ouvrir("essai")
	_preparer()
	_utiliser()
	await _placer_le_joueur(ICI)
	await _tester_monde_fige()
	await _tester_vue_et_zoom()
	await _tester_vol_fige()
	await _tester_echap()
	await _tester_fenetre_perdue()
	await _tester_menu()
	await _tester_ecran_de_fin()
	await _tester_remarque_puis_relache()
	await _tester_relache_puis_remarque()
	await _tester_chat()
	await _tester_arme_changee_en_ecrivant()
	await _tester_carte_quittee()
	for fichier in DirAccess.get_files_at(_dossier):
		DirAccess.remove_absolute(_dossier.path_join(fichier))
	DirAccess.remove_absolute(_dossier)
	DirAccess.remove_absolute(CARNET)
	print("=== %d / %d ===" % [_nb - _echecs, _nb])
	quit(1 if _echecs > 0 else 0)


func _preparer() -> void:
	_temoin_pause = TemoinPause.new()
	_carte.add_child(_temoin_pause)
	root.get_node("Debug").ligne_notee.connect(func(ligne: String) -> void:
		if ligne.contains("[longue_vue]"):
			_notees.append(ligne))
	_terminal = get_first_node_in_group("terminal")
	_dossier = OS.get_cache_dir().path_join("test_visee_en_pause_%d" % OS.get_process_id())
	_terminal.dossier = _dossier
	_terminal.prendre_image = func() -> Image: return Image.create(64, 36, false, Image.FORMAT_RGB8)


func _compter() -> void:
	_temoin_pause.pauses = 0
	_temoin_pause.reprises = 0


# Une seule pause, une seule reprise depuis _compter(), et le jeu tourne.
func _repris_une_fois() -> bool:
	return not paused and _temoin_pause.pauses == 1 and _temoin_pause.reprises == 1


# --- Ce qui s'arrête ----------------------------------------------------------

# Un ennemi qui poursuit, une flèche en l'air, le compte à rebours d'une vague.
func _tester_monde_fige() -> void:
	var poste: Dictionary = _carte.get_node("BulleEnnemis").obtenir_postes().filter(
		func(p): return p["vivant"] and String(p["id_pnj"]).begins_with("squelette"))[0]
	var la: Vector3 = poste["position"]
	_combat.intouchable = true
	await _placer_le_joueur(Vector3(la.x + 9.0, _sol_sous(la) + 0.3, la.z))
	var ennemi: Node3D
	for i in 600:
		await physics_frame
		for e in get_nodes_in_group("ennemis"):
			if str(e.get("id_pnj")).begins_with("squelette") and e.etat == e.Etat.POURSUITE \
					and e.velocity.length() > 1.0:
				ennemi = e
		if ennemi != null:
			break
	_verifier(ennemi != null, "témoin : un ennemi court vers le héros")
	if ennemi == null:
		return
	var fleche := Projectile.new()
	fleche.direction = Vector3(0.3, 1.0, 0.0).normalized()
	fleche.vitesse = 20.0
	fleche.portee = 2000.0
	fleche.position = _joueur.global_position + Vector3.UP * 12.0
	_carte.add_child(fleche)
	var vagues: Node = _carte.get_node_or_null("Vagues")
	var a_nous := vagues == null
	if a_nous:
		vagues = Vagues.new()
		_carte.add_child(vagues)
	vagues._suite_dans = 1000.0  # la première vague ne part pas pendant le test
	vagues.numero = 1
	Input.action_press("avancer")
	await _physique(10)
	_combat.intouchable = false
	_compter()
	_notees.clear()  # « en main », noté en la prenant
	await _tenir_le_droit()
	var avant := _releve(ennemi, fleche, vagues)
	_verifier(paused and _vue.est_ouverte(), "clic droit : la visée s'ouvre et le jeu est en pause")
	_verifier(_combat.intouchable, "le héros est intouchable")
	await _physique(60)
	var pendant := _releve(ennemi, fleche, vagues)
	for quoi in avant:
		_verifier(pendant[quoi] == avant[quoi], "une seconde plus tard, rien n'a bougé : %s (%s, %s)" % [quoi, avant[quoi], pendant[quoi]])
	_droit(false)
	await _physique(2)
	_verifier(_notees.size() == 2 and _notees[0].contains("visée ouverte en ")
		and _notees[1].contains("visée fermée : le jeu reprend"), "deux lignes au journal : %s" % [_notees])
	_verifier(_repris_une_fois() and not _combat.intouchable, "relâché : le jeu reprend, une seule fois (%d, %d)" % [
		_temoin_pause.pauses, _temoin_pause.reprises])
	_combat.intouchable = true
	await _physique(20)
	var apres := _releve(ennemi, fleche, vagues)
	for quoi in avant:
		_verifier(apres[quoi] != avant[quoi], "et ceci repart : %s (%s, %s)" % [quoi, avant[quoi], apres[quoi]])
	_verifier(apres["la flèche"].distance_to(avant["la flèche"]) < 20.0, "la flèche repart d'où elle était")
	Input.action_release("avancer")
	fleche.queue_free()
	vagues.numero = 0
	vagues._suite_dans = -1.0
	if a_nous:
		vagues.queue_free()
	await _placer_le_joueur(ICI)
	_combat.intouchable = false


func _releve(ennemi: Node3D, fleche: Node3D, vagues: Node) -> Dictionary:
	return {"le héros": _joueur.global_position, "l'ennemi": ennemi.global_position,
		"son geste": ennemi.lecteur.current_animation_position, "la flèche": fleche.global_position,
		"le compte à rebours": vagues._suite_dans, "le temps": _temoin_pause.temps}


# --- Ce qui marche encore -----------------------------------------------------

func _tester_vue_et_zoom() -> void:
	await _viser()
	_verifier(paused and _vue._part == 1.0, "en pause, la caméra va jusqu'à la visée")
	var lacet: float = _vue.camera.global_rotation.y
	_souris(Vector2(120.0, 0.0))
	await _images()
	_verifier(absf(angle_difference(_vue.camera.global_rotation.y, lacet)) > 0.1, "la souris tourne la vue")
	var angle: float = _vue.camera.fov
	for i in 4:
		_clic(MOUSE_BUTTON_WHEEL_UP)
	await _images()
	_verifier(_vue.camera.fov < angle * 0.7 and is_equal_approx(_vue.zoom(), pow(1.2, 4)), "la molette zoome")
	_regarder(ICI + Vector3(3.0, -1.0, 6.0))
	_verifier(_vue.vise.get("nom") == "terrain" and _vue._texte.text.contains("terrain"),
		"le bandeau suit : %s" % _vue._texte.text.get_slice("\n", 0))
	_verifier(_carte.find_children("*", "CanvasLayer", true, false).filter(
		func(c): return c.visible).map(func(c): return c.name) == [&"LongueVue"], "le reste de l'interface est caché")
	_verifier(_curseur_cache(), "le curseur est caché")
	_touche(KEY_SPACE)
	await _physique(5)
	await _lacher()
	_verifier(not _vol.actif() and not paused, "Espace pendant la visée : pas d'envol")


func _tester_vol_fige() -> void:
	_touche(KEY_SPACE)
	Input.action_press("sauter")
	await _physique(60)
	var vitesse := _joueur.velocity
	_verifier(_vol.actif() and vitesse.y > 5.0, "témoin : il monte (%.0f m/s)" % vitesse.y)
	await _viser()  # il monte encore tant que le clic n'est pas compté comme tenu
	var haut := _joueur.global_position.y
	await _physique(60)
	var pendant := _joueur.global_position.y
	_verifier(paused and pendant - haut < 1.0, "en plein vol, il reste en l'air (%.2f m)" % (pendant - haut))
	await _lacher()
	_verifier(_vol.actif() and _joueur.velocity.is_equal_approx(vitesse), "relâché : le vol reprend à la même vitesse")
	await _physique(30)
	Input.action_release("sauter")
	_verifier(_joueur.global_position.y > pendant + 5.0, "il monte toujours")
	await _placer_le_joueur(ICI + Vector3.UP)
	Input.action_press("marcher")
	await _attendre_le_sol()
	Input.action_release("marcher")


# --- Les sorties --------------------------------------------------------------

func _tester_echap() -> void:
	var menu: Node = _carte.get_node("MenuPause")
	_compter()
	await _viser()
	_touche(KEY_ESCAPE)
	await _images(20)
	_verifier(not _vue.est_ouverte() and _repris_une_fois() and not menu.est_ouvert(),
		"Échap : la visée se ferme, le jeu reprend, sans menu")
	await _lacher()
	_verifier(_repris_une_fois(), "le clic droit relâché ensuite ne change plus rien")


func _tester_fenetre_perdue() -> void:
	_compter()
	await _viser()
	root.propagate_notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	await _images()
	_verifier(not _vue.est_ouverte() and _repris_une_fois() and not _curseur_cache(),
		"une autre fenêtre devant : la visée se ferme, le jeu n'est pas bloqué, le curseur est rendu")
	root.propagate_notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_IN)
	await _lacher()
	_verifier(not paused, "au retour, le jeu tourne")
	_verifier(not _curseur_cache(), "et le curseur se voit : il ne se cache qu'en visant")
	# Pendant la saisie, la remarque reste ouverte, et la pause avec elle.
	_compter()
	await _viser()
	await _ecrire()
	root.propagate_notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	_droit(false)
	await _images()
	root.propagate_notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_IN)
	await _images()
	_verifier(_terminal.est_ouvert() and paused, "pendant une remarque : elle reste ouverte, le jeu en pause")
	_touche(KEY_ESCAPE)
	await _attendre_la_camera_du_jeu()
	_verifier(_repris_une_fois() and not _vue.est_ouverte(), "puis tout reprend")
	_verifier(not _curseur_cache(), "et le curseur est rendu")
	await _marche_encore()
	await _viser()
	_verifier(_vue.est_ouverte() and paused and _curseur_cache(), "la longue-vue sert de nouveau")
	await _lacher()


func _tester_menu() -> void:
	var menu: Node = _carte.get_node("MenuPause")
	menu.ouvrir()
	await _images()
	_vue.ouvrir()
	_verifier(paused and not _vue.est_ouverte(), "menu ouvert : on ne vise pas")
	menu.fermer()
	_verifier(not paused, "témoin : le menu lève sa pause")
	await _viser()
	_touche(KEY_ESCAPE)
	await _lacher()
	_touche(KEY_ESCAPE)
	await _images(20)
	_verifier(paused and menu.est_ouvert(), "Échap après une visée : le menu s'ouvre, et le jeu reste en pause")
	menu.fermer()
	await _images()
	await _viser()
	menu.ouvrir()
	_droit(false)
	await _images(20)
	_verifier(paused and menu.est_ouvert() and not _vue.est_ouverte(), "menu ouvert pendant la visée : relâcher ne lève pas sa pause")
	menu.fermer()
	await _attendre_la_camera_du_jeu()
	await _images()
	_verifier(not paused, "le menu fermé, le jeu reprend")
	_verifier(not _curseur_cache(), "et le curseur se voit")
	await _marche_encore()


func _tester_ecran_de_fin() -> void:
	await _viser()
	var fin := EcranFin.new()
	_joueur.get_node("RetourAuSpawn").add_child(fin)
	paused = true
	_droit(false)
	await _images(20)
	_verifier(paused and not _vue.est_ouverte(), "écran de fin pendant la visée : relâcher ne lève pas sa pause")
	fin.free()
	paused = false
	await _attendre_la_camera_du_jeu()


# --- La remarque --------------------------------------------------------------

func _ecrire() -> void:
	_clic(MOUSE_BUTTON_LEFT)
	for i in 60:
		await process_frame
		if _terminal.est_ouvert():
			break
	await _images(1)


func _tester_remarque_puis_relache() -> void:
	_compter()
	await _viser()
	await _ecrire()
	_verifier(_terminal.est_ouvert() and paused and not _curseur_cache(), "clic gauche en visant : la saisie s'ouvre, le curseur revient")
	var lacet: float = _vue._lacet
	_souris(Vector2(200.0, 0.0))
	_terminal._ligne.text = "première remarque"
	_touche(KEY_ENTER)
	await _images(10)
	_verifier(not _terminal.est_ouvert() and _vue.est_ouverte() and paused and _temoin_pause.reprises == 0,
		"envoyée, clic droit encore tenu : on vise toujours, le jeu reste en pause")
	_verifier(_curseur_cache() and _vue._lacet == lacet, "le curseur se cache de nouveau, la vue n'a pas bougé")
	_souris(Vector2(50.0, 0.0))
	_verifier(_vue._lacet != lacet, "et la souris tourne de nouveau la vue")
	await _lacher()
	_verifier(_repris_une_fois() and _derniere_ligne(_dossier).get("texte") == "première remarque",
		"relâché : le jeu reprend, une seule fois")
	await _marche_encore()


func _tester_relache_puis_remarque() -> void:
	_compter()
	await _viser()
	await _ecrire()
	_droit(false)
	await _images(20)
	_verifier(_terminal.est_ouvert() and _vue.est_ouverte() and paused, "relâché en écrivant : la pause dure")
	_terminal._ligne.text = "deuxième remarque"
	_touche(KEY_ENTER)
	await _attendre_la_camera_du_jeu()
	_verifier(_repris_une_fois() and not _vue.est_ouverte(), "envoyée : le jeu reprend, une seule fois")
	_verifier(not _curseur_cache(), "et le curseur se voit")
	_verifier(_derniere_ligne(_dossier).get("texte") == "deuxième remarque" and _derniere_ligne(_dossier).has("point_vise"),
		"elle est partie avec son point visé")
	await _marche_encore()


# Entrée pendant la visée : le chat s'ouvre, et ne lève pas la pause de la visée.
func _tester_chat() -> void:
	_compter()
	await _viser()
	_touche(KEY_ENTER)
	await _images()
	_verifier(_terminal.est_ouvert() and paused and not _curseur_cache(), "Entrée en visant : le chat s'ouvre")
	_touche(KEY_ESCAPE)
	await _images(5)
	_verifier(not _terminal.est_ouvert() and _vue.est_ouverte() and paused and _curseur_cache(), "fermé : on vise encore, en pause")
	await _lacher()
	_verifier(_repris_une_fois(), "relâché : le jeu reprend")
	_terminal.ouvrir()
	_verifier(paused, "témoin : hors de la visée, le chat met en pause")
	_terminal.fermer()
	_verifier(not paused, "et la lève lui-même")


# L'assistant peut changer l'arme pendant qu'on écrit : la visée se ferme, pas la saisie.
func _tester_arme_changee_en_ecrivant() -> void:
	_compter()
	await _viser()
	await _ecrire()
	_utiliser()
	await _images(5)
	_verifier(not _vue.est_ouverte() and _terminal.est_ouvert() and paused and _temoin_pause.reprises == 0,
		"arme changée en écrivant : la visée se ferme, la pause reste à la saisie")
	_droit(false)
	_touche(KEY_ESCAPE)
	await _images()
	_verifier(_repris_une_fois() and not _curseur_cache(), "saisie fermée : le jeu reprend, une seule fois")
	_utiliser()
	await _attendre_la_camera_du_jeu()


func _tester_carte_quittee() -> void:
	await _viser()
	await _ouvrir("essai")
	_verifier(not paused and _joueur.can_process(), "carte rechargée en visant : le jeu n'est pas en pause")
	_droit(false)
	await _marche_encore()


func _marche_encore() -> void:
	var ici := _joueur.global_position
	Input.action_press("avancer")
	await _physique(20)
	Input.action_release("avancer")
	_verifier(_joueur.global_position.distance_to(ici) > 1.0, "le héros marche de nouveau")
	await _placer_le_joueur(ICI)
