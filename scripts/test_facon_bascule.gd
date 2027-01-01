extends SceneTree
## =============================================================================
## test_facon_bascule.gd — Une façon de jouer cède la place à une autre arme
## =============================================================================
## Son arme est un objet, à la place de l'arme. Une autre arme équipée le range au sac : vue,
## touches et pointeur normaux, le malus part après ses 1,5 s ; équipé depuis le sac, tout
## revient. Sac plein : rien de perdu. La partie le garde. La longue-vue la baisse, elle revient
## quand on la range. En main, chaque fenêtre (profil, sac, carte, liste
## « À tester », menu) rend le pointeur, qui repart quand elle se ferme ; P ouvre le profil,
## C s'accroupit toujours. Le journal dit chaque entrée et sortie, avec la raison.
##   godot --headless --path . -s res://scripts/test_facon_bascule.gd

const Cartes := preload("res://scripts/cartes.gd")
const SigneButin := preload("res://scripts/signe_butin.gd")
const SigneDepecage := preload("res://scripts/signe_depecage.gd")
const CARNET := "user://test_facon_bascule.cfg"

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
	await _tester_le_pointeur_libre()
	await _tester_la_mort()
	print("=== %d / %d ===" % [_nb - _echecs, _nb])
	quit(1 if _echecs > 0 else 0)


func _alt(enfonce: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = KEY_ALT
	e.keycode = KEY_ALT
	e.location = KEY_LOCATION_LEFT
	e.pressed = enfonce
	_soldat._input(e)


# Comme le jeu : d'abord _input, puis, si l'interface ne l'a pas pris, _unhandled_input.
func _clic_gauche() -> void:
	for enfonce: bool in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = enfonce
		e.position = Vector2(root.size) / 2.0
		_soldat._input(e)
		_soldat._unhandled_input(e)


# Alt gauche, en vue du fusil : le pointeur libre, tenu ou laissé ; la visée revient à sa place.
func _tester_le_pointeur_libre() -> void:
	print("-- Le pointeur libre --")
	_soldat._fenetre_active = true
	_soldat._remplir()
	await _images(3)
	_verifier(InputMap.has_action(_soldat.POINTEUR) and _rig.vue_libre, "l'action %s existe, le pointeur est à la vue" % _soldat.POINTEUR)
	var cap: float = _rig.rotation.y
	var balles: int = _soldat.balles
	_alt(true)
	await _images(3)
	_verifier(_soldat.pointeur_libre() and not _rig.vue_libre, "Alt tenue : le pointeur est libre")
	_clic_gauche()
	await _physique(5)
	_verifier(_soldat.balles == balles, "libre, le clic ne tire pas")
	await _physique(30)
	_alt(false)
	await _images(3)
	_verifier(not _soldat.pointeur_libre() and _rig.vue_libre and is_equal_approx(_rig.rotation.y, cap), "lâchée : la visée revient au même endroit")
	_alt(true)
	_alt(false)
	await _images(3)
	_verifier(_soldat.pointeur_libre() and not _rig.vue_libre and _dit("pointeur : laissé libre"), "un appui bref : il reste libre")
	_clic_gauche()
	await _images(3)
	_verifier(not _soldat.pointeur_libre() and _rig.vue_libre and _soldat.balles == balles, "un clic dans la vue le reprend, sans tirer")
	_alt(true)
	_alt(false)
	_alt(true)
	await _images(2)
	_verifier(not _soldat.pointeur_libre(), "appui bref, puis un autre : repris")
	_alt(false)
	await _images(2)
	_alt(true)
	var chiffre := InputEventKey.new()
	chiffre.physical_keycode = KEY_1
	chiffre.keycode = KEY_1
	chiffre.alt_pressed = true
	chiffre.pressed = true
	_soldat._input(chiffre)
	await _images(2)
	_verifier(not _soldat.pointeur_libre(), "Alt + 1 : les objets gardent leur touche, le pointeur revient")
	_alt(false)
	await _images(2)
	_verifier(not _soldat.pointeur_libre(), "et rien n'est gardé au lâcher")
	_alt(true)
	await _images(2)
	_soldat._notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	_soldat._notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_IN)
	await _images(3)
	_verifier(not _soldat.pointeur_libre() and _rig.vue_libre, "Alt+Tab : au retour, le pointeur est à la vue")
	# L'invite « Clic droit : dépecer » d'un corps se tait en vue du fusil.
	var corps: Node3D = load("res://scenes/ennemi.tscn").instantiate()
	corps.id_pnj = "squelette_guerrier"
	corps.position = _joueur.global_position + Vector3(40, 0, 40)
	_carte.add_child(corps)
	corps.set_physics_process(false)
	await _images(2)
	SigneDepecage.poser(corps, "Clic droit : dépecer (tué à l'arme)")
	var invite := corps.get_node("SigneDepecage/Invite") as Label3D
	invite.visible = true
	SigneButin.poser(corps, "commun", "Clic droit : fouiller")
	var fouille := corps.get_node("SigneButin/Invite") as Label3D
	fouille.visible = true
	await _images(3)
	_verifier(not invite.visible, "en vue du fusil, « Clic droit : dépecer » se tait")
	_verifier(not fouille.visible, "et « Clic droit : fouiller » aussi")
	corps.queue_free()
	await _images(2)


# La mort fait perdre le fusil partout : en main, au sac, au coffre du compte.
func _tester_la_mort() -> void:
	print("-- La mort --")
	var donnees := root.get_node("Joueur")
	var fusil: String = _soldat.FUSIL
	var coffre: Inventaire = root.get_node("Sauvegarde").coffre
	var precision: String = _soldat.PRECISION
	coffre.ajouter(fusil, 1)
	donnees.inventaire.ajouter(fusil, 1)
	donnees.inventaire.ajouter(precision, 1)
	_verifier(_soldat.en_main and _soldat.possede(precision), "fusil en main, un autre au sac, un au coffre, le fusil de précision au sac")
	_lignes.clear()
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)
	donnees.personnage.immortel = false
	_combat.tuer(true, "essai")
	await _images(3)
	_verifier(not _soldat.possede_un_fusil() and donnees.personnage.equipement.a_lui("arme") != fusil
		and not donnees.inventaire.possede(fusil, 1) and not coffre.possede(fusil, 1) and not _soldat.possede(precision),
		"mort : plus aucun fusil, ni en main, ni au sac, ni au coffre, ni celui de précision")
	_verifier(_facons.en_cours == "" and not _soldat.en_main, "et le Soldat est rendu")
	_verifier(_dit("[soldat] fusil perdu (mort) : en main, au sac, au coffre"), "le journal le dit : %s" % _lignes.filter(func(l: String) -> bool: return "perdu" in l))
	var epave := _carte.find_child("Epave", true, false)
	if epave != null:
		await _images(3)
		_verifier(epave.fusil.visible and epave.precision != null and epave.precision.visible,
			"les deux fusils attendent de nouveau dans l'épave")
	await _physique(3)


func _tester_l_autre_arme() -> void:
	print("-- Le fusil, un objet --")
	var donnees := root.get_node("Joueur")
	var equipement: Equipement = donnees.personnage.equipement
	var sac: Inventaire = donnees.inventaire
	var fusil: String = _soldat.FUSIL
	_verifier(not Catalogue.lister_equipements().any(func(o: Dictionary) -> bool: return o["id"] == fusil),
		"ni butin ni marchand : il n'est pas dans la liste des équipements à tirer")
	sac.ajouter("lance", 1)
	donnees.equiper("arme", "lance")
	_facons.prendre("soldat")
	await _images(5)
	_verifier(equipement.a_lui("arme") == fusil and equipement.obtenir("arme") == fusil and not sac.possede(fusil, 1),
		"pris : le fusil est à la place de l'arme (le profil le montre)")
	_verifier(sac.possede("lance", 1) and _dit("[soldat] fusil donné") and _dit("[soldat] fusil équipé, à la place de : Lance"),
		"la lance d'avant est au sac, le journal le dit")
	_verifier(_soldat.en_main and _soldat.vue.current, "fusil en main, sa vue")
	_verifier(_dit("[soldat] fusil levé (pris)"), "le journal dit qu'il est pris")
	# Une autre arme : le fusil va au sac.
	_lignes.clear()
	donnees.equiper("arme", "lance")
	await _images(3)
	_verifier(not _soldat.en_main and sac.possede(fusil, 1) and equipement.a_lui("arme") == "lance", "la lance équipée : le fusil est rangé au sac")
	_verifier(not _soldat.vue.current and not _rig.vue_libre and not _rig.a_d_de_cote and _hud.barre_sorts.visible,
		"vue, pointeur, touches et barre du héros reviennent")
	_verifier(_dit("[soldat] fusil rangé au sac : Lance équipée") and _dit("[soldat] fusil baissé : rangé : Lance équipée"),
		"le journal dit pourquoi")
	_verifier(_soldat.malus_actif(), "le malus est encore là un instant")
	await _physique(100)
	_verifier(not _soldat.malus_actif() and _facons.en_cours == "", "puis il part, après ses 1,5 s, et le Soldat est rendu")
	# Repris depuis le sac : tout revient.
	_lignes.clear()
	donnees.equiper("arme", fusil)
	await _images(5)
	_verifier(_facons.en_cours == "soldat" and _soldat.en_main and _soldat.vue.current and _soldat.malus_actif(),
		"équipé depuis le sac : le Soldat revient, sa vue et le malus aussi")
	_verifier(_dit("[soldat] le Soldat revient : fusil équipé depuis le sac") and sac.possede("lance", 1), "le journal le dit ; la lance est au sac")
	_soldat.basculer()
	await _images(3)
	_verifier(not _soldat.en_main and _soldat.repose, "T : reposé, le fusil reste équipé")
	_soldat.basculer()
	await _images(3)
	_verifier(_soldat.en_main, "T : repris")
	# Rendu : le fusil au sac, la lance revient.
	_facons.rendre()
	await _images(3)
	_verifier(equipement.a_lui("arme") == "lance" and sac.possede(fusil, 1) and _dit("[soldat] fusil rangé au sac, le Soldat rendu ; en main : Lance"),
		"rendu : le fusil au sac, la lance en main, le journal le dit")
	# Sac plein : un message, rien de perdu.
	sac.retirer(fusil, 1)
	for i in 100:  # une arme par case
		if sac.place_pour(fusil) <= 0:
			break
		sac.ajouter("baton", 1)
	var avant := sac.vers_dictionnaire()
	var refus: String = _facons.prendre("soldat")
	_verifier(sac.place_pour(fusil) <= 0 and refus != "" and _facons.en_cours == "" and equipement.a_lui("arme") == "lance" and sac.vers_dictionnaire() == avant,
		"sac plein : « %s », rien ne change, rien n'est perdu" % refus)
	sac.charger_dictionnaire({})
	# La partie le garde : relue, le Soldat revient.
	_facons.prendre("soldat")
	await _images(5)
	var partie: Dictionary = JSON.parse_string(JSON.stringify(donnees.vers_dictionnaire()))
	_verifier(fusil in JSON.stringify(partie), "la partie garde le fusil")
	donnees.charger_dictionnaire(partie)
	await _images(8)
	_verifier(_facons.en_cours == "soldat" and _soldat.en_main and equipement.a_lui("arme") == fusil, "relue : le fusil équipé, le Soldat revient")
	# La longue-vue le baisse, et il revient quand on la range.
	sac.ajouter("longue_vue", 1)
	_lignes.clear()
	var prise: bool = donnees.prendre_la_longue_vue("longue_vue")
	await _images(5)
	_verifier(prise and not _soldat.en_main and _dit("[soldat] fusil baissé : longue-vue"), "la longue-vue en main : le fusil est baissé, le journal le dit")
	donnees.tenir_la_longue_vue(false)
	for i in 300:
		await process_frame
		if _soldat.en_main:
			break
	_verifier(_soldat.en_main and _dit("[soldat] fusil levé (après : longue-vue)"), "rangée : il revient tout seul en main, le journal le dit")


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
