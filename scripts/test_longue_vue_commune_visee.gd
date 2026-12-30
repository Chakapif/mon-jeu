extends "res://scripts/test_visee_en_pause.gd"
## =============================================================================
## test_longue_vue_commune_visee.gd — Celle du marchand fige le jeu, sans faire voler
## =============================================================================
##   godot --headless --path . -s res://scripts/test_longue_vue_commune_visee.gd
## Le combat figé est le même essai que pour la divine, l'autre en main.

const COMMUNE := "longue_vue_commune"


func _lancer() -> void:
	_donnees = root.get_node("Joueur")
	root.get_node("Sauvegarde").chemin_carnet = CARNET
	print("=== La longue-vue du marchand ===")
	await _ouvrir("essai")
	_preparer()
	_donnees.inventaire.ramasser(COMMUNE)
	_prendre(COMMUNE)
	await _placer_le_joueur(ICI)
	await _tester_monde_fige()
	await _tester_sans_vol()
	await _tester_visee_sans_vol()
	await _tester_zoom_borne()
	for fichier in DirAccess.get_files_at(_dossier):
		DirAccess.remove_absolute(_dossier.path_join(fichier))
	DirAccess.remove_absolute(_dossier)
	DirAccess.remove_absolute(CARNET)
	print("=== %d / %d ===" % [_nb - _echecs, _nb])
	quit(1 if _echecs > 0 else 0)


# Sans la touche, qui se maintient ici : comme un clic sur elle dans le profil.
func _prendre(cle: String) -> void:
	_donnees.equiper(OBJET, cle)
	_donnees.tenir_la_longue_vue(true)
	_verifier(_donnees.longue_vue_portee() == cle and _donnees.longue_vue_en_main, "témoin : %s en main" % cle)
	_notees.clear()


func _tester_sans_vol() -> void:
	print("-- Pas de vol --")
	await _placer_le_joueur(ICI)
	_prendre(COMMUNE)
	var sol := _joueur.global_position.y
	await _s_envoler()
	await _physique(90)
	_verifier(not _vol.actif() and absf(_joueur.global_position.y - sol) < 0.3, "Espace maintenu : un saut, puis le sol")
	_verifier(not _combat.intouchable and not _vol._touches.text.contains("envoler") and _vol._touches.text.contains("viser"),
		"l'aide ne parle pas de vol")
	_prendre(OBJET)
	await _s_envoler()
	_verifier(_vol.actif(), "témoin : la divine, elle, s'envole")
	_prendre(COMMUNE)
	_verifier(_vol.etat != _vol.Etat.VOL, "l'échanger en plein vol : le vol s'arrête")
	for i in 600:
		await physics_frame
		if not _vol.actif():
			break
	_verifier(not _vol.actif(), "et le héros se pose")


func _tester_visee_sans_vol() -> void:
	print("-- Les touches de vol pendant la visée --")
	await _placer_le_joueur(ICI)
	_prendre(COMMUNE)
	await _viser()
	var vue: Vector3 = _vue._pose.origin
	var heros := _joueur.global_position
	await _presser_les_touches_de_vol()
	_verifier(paused and _vue.est_ouverte() and _vue._pose.origin == vue and _joueur.global_position == heros, "la vue et le héros ne bougent pas")
	await _lacher()
	_verifier(not paused and not _vol.actif(), "rangée : le jeu repart, le héros au sol")


func _tester_zoom_borne() -> void:
	print("-- Le zoom --")
	var bornes: Dictionary = _reglages_vol()["modeles"][COMMUNE]
	await _placer_le_joueur(ICI)
	_prendre(COMMUNE)
	await _viser()
	_vue.zoomer(500.0)
	_verifier(is_equal_approx(_vue.zoom(), bornes["zoom_max"]), "au plus fort : ×%.1f" % _vue.zoom())
	_verifier(_vue._pose.origin.distance_to(_vue._origine) < 0.001, "la vue reste à l'œil du héros")
	await _tester_recul(bornes["zoom_min"])
	_prendre(OBJET)
	await _viser()
	_vue.zoomer(500.0)
	_verifier(_vue.zoom() > float(bornes["zoom_max"]) * 2.0, "témoin : la divine va plus loin (×%.0f)" % _vue.zoom())
	_vue.zoomer(-500.0)
	_verifier(_vue.zoom() < float(bornes["zoom_min"]) / 2.0, "et recule plus loin (×%.6f)" % _vue.zoom())
	await _lacher()


# La molette recule jusqu'à la borne ; de là-haut, aucune touche ne déplace la vue.
func _tester_recul(borne: float) -> void:
	_vue.zoomer(-_vue._cran)
	_verifier(is_equal_approx(_vue.zoom(), 1.0), "témoin : à l'œil nu")
	var crans := 0
	while crans < 200:
		var avant: float = _vue.zoom()
		_clic(MOUSE_BUTTON_WHEEL_DOWN)
		if is_equal_approx(_vue.zoom(), avant):
			break
		crans += 1
	_verifier(is_equal_approx(_vue.zoom(), borne) and crans > 5, "la molette recule %d crans, puis s'arrête à ×%.3f" % [crans, _vue.zoom()])
	await _images(5)
	var vue: Vector3 = _vue._pose.origin
	_verifier(vue.distance_to(_vue._origine) > 5.0, "la vue a reculé de %.0f m" % vue.distance_to(_vue._origine))
	await _presser_les_touches_de_vol()
	_verifier(paused and _vue._pose.origin == vue and _vue.camera.global_position.distance_to(vue) < 0.01, "au plus loin, les touches de vol ne la déplacent pas")
	await _lacher()
	await _physique(5)
	_verifier(not paused and not _vue.camera.current and root.get_camera_3d().global_position.distance_to(_joueur.global_position) < 12.0,
		"rangée : la caméra revient derrière le héros, le jeu repart")


func _presser_les_touches_de_vol() -> void:
	for action: String in ["sauter", "avancer", "marcher"]:
		Input.action_press(action)
	_touche(KEY_SPACE)
	_touche(KEY_2)
	await _physique(60)
	for action: String in ["sauter", "avancer", "marcher"]:
		Input.action_release(action)
