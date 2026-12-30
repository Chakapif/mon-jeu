extends SceneTree
## =============================================================================
## test_soldat_bascule.gd — Le fusil du Soldat du futur cède la place
## =============================================================================
## Une autre arme équipée repose le fusil : vue, touches et pointeur normaux, le malus part
## après ses 1,5 s ; T le reprend. Fusil en main, chaque fenêtre (profil, sac, carte, liste
## « À tester », menu) rend le pointeur, qui repart quand elle se ferme ; P ouvre le profil,
## C s'accroupit toujours. Le journal dit chaque entrée et sortie, avec la raison.
##   godot --headless --path . -s res://scripts/test_soldat_bascule.gd

const Cartes := preload("res://scripts/cartes.gd")
const CARNET := "user://test_soldat_bascule.cfg"

var _echecs := 0
var _nb := 0
var _carte: Node
var _joueur: CharacterBody3D
var _combat: Node
var _facons: Node
var _soldat: Node
var _hud: Node
var _rig: Node
var _lignes: Array[String] = []


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	_nb += 1
	_echecs += int(not condition)
	print(("[OK]    " if condition else "[ECHEC] ") + texte)


func _physique(n: int) -> void:
	for i in n:
		await physics_frame


func _images(n: int) -> void:
	for i in n:
		await process_frame


func _dit(morceau: String) -> bool:
	return _lignes.any(func(l: String) -> bool: return morceau in l)


func _touche(code: Key) -> void:
	var appui := InputEventKey.new()
	appui.physical_keycode = code
	appui.keycode = code
	appui.pressed = true
	_soldat._shortcut_input(appui)


func _lancer() -> void:
	root.get_node("Sauvegarde").actif = false
	root.get_node("Sauvegarde").chemin_carnet = CARNET
	root.size = Vector2i(1280, 720)
	root.get_node("Debug").ligne_notee.connect(func(l: String) -> void: _lignes.append(l))
	var avant := current_scene
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	for i in 900:
		await process_frame
		if current_scene != null and current_scene != avant and current_scene.is_node_ready():
			break
	_carte = current_scene
	_joueur = _carte.get_node("Player")
	_combat = _joueur.get_node("CombatJoueur")
	_facons = _carte.get_node("FaconsDeJouer")
	_soldat = _facons.get_node("SoldatDuFutur")
	_hud = _carte.get_node("Hud")
	_rig = _joueur.camera_rig
	await _physique(10)
	await _tester_l_autre_arme()
	await _tester_les_fenetres()
	_facons.rendre()
	await _physique(3)
	print("=== %d / %d ===" % [_nb - _echecs, _nb])
	quit(1 if _echecs > 0 else 0)


func _tester_l_autre_arme() -> void:
	print("-- Une autre arme --")
	var equipement: Equipement = root.get_node("Joueur").personnage.equipement
	var d_avant := equipement.a_lui("arme")
	_facons.prendre("soldat")
	await _images(5)
	_verifier(_soldat.en_main and _soldat.vue.current and _rig.vue_libre == _soldat._souris_a_la_vue(), "fusil en main, sa vue")
	_verifier(_dit("[soldat] fusil levé (pris)"), "le journal dit qu'il est pris")
	equipement.equiper_objet("arme", "lance")
	await _images(3)
	_verifier(not _soldat.en_main and _soldat.repose, "la lance équipée : le fusil est reposé")
	_verifier(not _soldat.vue.current and not _rig.vue_libre and not _rig.a_d_de_cote and _hud.barre_sorts.visible,
		"vue, pointeur, touches et barre du héros reviennent")
	_verifier(_dit("[soldat] fusil baissé : reposé : ") and _dit("équipée"), "le journal dit pourquoi : %s" % _lignes.filter(func(l: String) -> bool: return "baissé" in l))
	_verifier(_soldat.malus_actif(), "le malus est encore là un instant")
	await _physique(100)
	_verifier(not _soldat.malus_actif(), "puis il part, après ses 1,5 s")
	_lignes.clear()
	_soldat.basculer()
	await _images(5)
	_verifier(_soldat.en_main and _soldat.vue.current and _soldat.malus_actif(), "T : le fusil revient, et le malus")
	_verifier(_dit("[soldat] fusil levé (après : reposé : "), "le journal dit ce qui l'avait baissé")
	equipement.equiper_objet("arme", d_avant)
	await _images(3)
	_verifier(not _soldat.en_main if d_avant != "" else _soldat.en_main, "rééquiper l'arme d'avant (%s) : %s" % [d_avant, "reposé aussi" if d_avant != "" else "rien ne change"])
	if not _soldat.en_main:
		_soldat.basculer()
		await _images(5)


func _tester_les_fenetres() -> void:
	print("-- Les fenêtres, fusil en main --")
	_verifier(_soldat.en_main, "fusil en main")
	_soldat._fenetre_active = true  # sans écran, le jeu n'est jamais au premier plan
	await _images(3)
	_verifier(_rig.vue_libre, "le pointeur est à la vue")
	# P : le profil ; C reste à l'accroupi.
	_touche(KEY_C)
	await _images(2)
	_verifier(_soldat.accroupi and _hud.panneau_ouvert == null, "C : il s'accroupit, le profil reste fermé")
	_touche(KEY_C)
	_touche(KEY_P)
	await _images(3)
	_verifier(_hud.panneau_ouvert == _hud.panneau_profil and not _rig.vue_libre and _dit("pointeur rendu : profil"),
		"P : le profil s'ouvre, le pointeur revient, le journal le dit")
	_touche(KEY_P)
	await _images(3)
	_verifier(_hud.panneau_ouvert == null and _rig.vue_libre and _dit("pointeur repris par la vue"), "P encore : fermé, le pointeur repart")
	# Le sac.
	_hud._basculer_panneau(_hud.panneau_sac)
	await _images(3)
	_verifier(not _rig.vue_libre and _dit("pointeur rendu : sac"), "le sac ouvert : le pointeur revient")
	_hud._fermer_tous_les_panneaux()
	await _images(3)
	_verifier(_rig.vue_libre, "fermé : il repart")
	# La carte.
	var carte := _carte.get_node_or_null("Carte")
	if carte != null:
		carte.ouvrir()
		await _images(3)
		_verifier(not _rig.vue_libre and _dit("pointeur rendu : carte"), "la carte ouverte : le pointeur revient")
		carte.fermer()
		await _images(3)
		_verifier(_rig.vue_libre, "fermée : il repart")
	# La liste « À tester ».
	var liste: Node = null
	for chemin: String in ["Essais/PanneauEssais", "PanneauEssais"]:
		if _carte.has_node(chemin):
			liste = _carte.get_node(chemin)
	if liste != null:
		_verifier(not liste.est_ouvert() or _rig.vue_libre, "déjà ouverte quand il lève le fusil, la liste lui laisse le pointeur")
		var tours := 0
		while liste.est_ouvert() and tours < 4:
			liste.basculer()
			tours += 1
		await _images(3)
		liste.basculer()
		await _images(3)
		if liste.est_ouvert():
			_verifier(not _rig.vue_libre and _dit("pointeur rendu : liste « À tester »"), "la liste « À tester » ouverte : le pointeur revient")
			tours = 0
			while liste.est_ouvert() and tours < 4:
				liste.basculer()
				tours += 1
			await _images(3)
			_verifier(_rig.vue_libre, "fermée : il repart")
		else:
			print("        la liste « À tester » est vide sur cette carte : rien à ouvrir")
	# Le menu.
	var menu := _carte.get_node_or_null("MenuPause")
	if menu != null:
		menu.ouvrir()
		await _images(3)
		_verifier(not _rig.vue_libre and not _soldat._souris_a_la_vue(), "le menu ouvert : le pointeur revient")
		menu.fermer()
		await _images(3)
		_verifier(_rig.vue_libre, "fermé : il repart")
	_verifier(_soldat.en_main, "et le fusil est resté en main tout du long")
