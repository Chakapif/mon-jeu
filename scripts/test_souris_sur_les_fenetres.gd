extends SceneTree
## =============================================================================
## test_souris_sur_les_fenetres.gd — Une fenêtre ouverte : rien derrière ne réagit à la souris
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_souris_sur_les_fenetres.gd
## Carte d'essai, devant un mur du château qui se casse. Chaque fenêtre ouverte (talents, sac,
## profil, journal, carte, marchand, coffre, F1, « À tester », options), la souris posée
## dessus : ni la barre de vie du mur, ni rien au journal ; un ennemi derrière ni le curseur
## ni le clic ne le prennent ; un habitant derrière, ni son nom ni le clic. Fenêtre fermée,
## tout revient. Une seule règle : souris_sur_le_jeu.gd.

const Cartes := preload("res://scripts/cartes.gd")
const BarreDeSolidite := preload("res://scripts/barre_de_solidite.gd")
const Apparition := preload("res://scripts/apparition.gd")

var _echecs := 0
var _lignes: Array[String] = []
var _scene: Node
var _camera: Camera3D
var _barre: CanvasLayer
var _ennemi: Node3D
var _pnj: Node3D
var _dialogue: Node
var _cliques := []


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	root.size = Vector2i(1280, 720)
	root.get_node("Sauvegarde").actif = false
	root.get_node("Debug").ligne_notee.connect(func(ligne: String) -> void: _lignes.append(ligne))
	var chemin: String = Cartes.CARTES["essai"]["scene"]
	change_scene_to_file(chemin)
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == chemin and current_scene.is_node_ready():
			break
	await _images(30)
	_scene = current_scene
	_barre = get_first_node_in_group(BarreDeSolidite.NOM)
	var chateau := get_first_node_in_group("chateau_cassable")
	_verifier(_barre != null and chateau != null, "le château cassable pose sa barre")
	if _barre == null or chateau == null:
		quit(1)
		return
	root.get_node("Joueur").personnage.immortel = true
	for nom in ["Ennemis", "BulleEnnemis"]:
		if _scene.has_node(nom):
			_scene.get_node(nom).process_mode = Node.PROCESS_MODE_DISABLED
	_dialogue = _scene.get_node("Dialogue")
	_dialogue.personnage_clique.connect(func(qui: Node3D) -> void: _cliques.append(qui))
	_pnj = _scene.get_node("Pnjs/Gaspard")
	_pnj.process_mode = Node.PROCESS_MODE_DISABLED
	_ennemi = Apparition.creer("squelette_guerrier")
	_scene.add_child(_ennemi)
	_ennemi.process_mode = Node.PROCESS_MODE_DISABLED

	# Tout près d'un pan de mur, face à lui : il remplit l'écran.
	var murs: Array = chateau.murs.values().filter(func(m: Node3D) -> bool: return m._arche.is_empty())
	var mur: Node3D = murs[0] if not murs.is_empty() else chateau.murs.values()[0]
	var sur_le_mur: Vector3 = mur.milieu(1) + Vector3.UP * 2.0
	var face: Vector3 = mur.pan.global_basis.z.normalized()
	_camera = Camera3D.new()
	_scene.add_child(_camera)
	_camera.make_current()
	var heros: CharacterBody3D = _scene.get_node("Player")
	for sens: float in [1.0, -1.0]:
		_camera.look_at_from_position(sur_le_mur + face * 4.0 * sens, sur_le_mur)
		await _images(5)
		if not _barre.sous(Vector2(640, 360)).is_empty():
			break
	heros.global_position = Vector3(_camera.global_position.x, heros.global_position.y, _camera.global_position.z)
	heros.process_mode = Node.PROCESS_MODE_DISABLED
	_ecarter()

	print("\n-- Sans fenêtre --")
	await _souris(Vector2(640, 360))
	_verifier(_barre._cadre.visible and _barre._titre.text.begins_with("le mur — "),
		"la souris sur le mur : sa barre (%s)" % _barre._titre.text)
	_verifier(_barre._titre.text.contains("— intact") and not _barre._titre.text.contains("intacte"),
		"le mur intact, au masculin : « %s »" % _barre._titre.text)

	for fenetre: Array in _fenetres():
		await _essayer(fenetre[0], fenetre[1], fenetre[2], fenetre[3])
	print("\n=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


# [nom, ouvrir, fermer, la fenêtre qui se voit]
func _fenetres() -> Array:
	var hud: CanvasLayer = _scene.get_node("Hud")
	var liste := [
		["sac", hud._basculer_panneau.bind(hud.panneau_sac), hud._fermer_tous_les_panneaux, hud.panneau_sac],
		["profil", hud._basculer_panneau.bind(hud.panneau_profil), hud._fermer_tous_les_panneaux, hud.panneau_profil],
		["journal", hud._basculer_panneau.bind(hud.panneau_journal), hud._fermer_tous_les_panneaux, hud.panneau_journal],
	]
	if hud.panneau_talents != null:
		liste.push_front(["talents", hud._basculer_panneau.bind(hud.panneau_talents), hud._fermer_tous_les_panneaux, hud.panneau_talents])
	var carte: CanvasLayer = _scene.get_node("Carte")
	liste.append(["carte", hud.bouton_carte.pressed.emit, carte.fermer, carte.panneau])
	var boutique: CanvasLayer = _scene.get_node("Boutique")
	liste.append(["marchand", _dialogue._ouvrir.bind(_pnj), func() -> void: boutique.fermer(); _dialogue.fermer(), boutique.panneau])
	if _scene.has_node("Essais/CoffrePersonnel"):
		# Il ne s'ouvre qu'à portée : posé près du héros, derrière la caméra.
		var meuble: Node3D = _scene.get_node("Essais/CoffrePersonnel")
		var coffre: CanvasLayer = meuble.fenetre
		var approcher := func() -> void:
			var heros: Node3D = _scene.get_node("Player")
			meuble.global_position = heros.global_position + _camera.global_basis.z.normalized() * 1.2
			coffre.ouvrir()
		liste.append(["coffre", approcher, coffre.fermer, coffre.panneau])
	for nom: String in ["PanneauF1", "PanneauEssais"]:
		if _scene.has_node("Essais/" + nom):
			var panneau: CanvasLayer = _scene.get_node("Essais/" + nom)
			liste.append([nom, panneau.basculer, func() -> void: if panneau.est_ouvert(): panneau.basculer(), panneau])
	if _scene.has_node("MenuPause"):
		var menu: CanvasLayer = _scene.get_node("MenuPause")
		liste.append(["options", menu.ouvrir, func() -> void: if menu.est_ouvert(): menu.fermer(), menu])
	return liste


func _essayer(nom: String, ouvrir: Callable, fermer: Callable, fenetre: Node) -> void:
	print("\n-- %s --" % nom)
	_ecarter()
	ouvrir.call()
	await _images(10)
	var rect := _rectangle(fenetre)
	var ou := rect.get_center()
	await _souris(ou)
	var dessus := root.gui_get_hovered_control()
	_verifier(rect.size.x > 0.0 and dessus != null, "ouverte, la souris dessus en %s (%s)" % [ou, dessus.name if dessus != null else "rien"])
	var avant := _lignes.size()
	await _images(10)
	var ecrit := _lignes.slice(avant).filter(func(l: String) -> bool: return l.contains("[solidite]"))
	# Le menu d'Échap fige le jeu et se pose par-dessus tout (calque plus haut) : rien ne bouge derrière.
	var fige: bool = paused and fenetre is CanvasLayer and fenetre.layer > _barre.layer
	_verifier((not _barre._cadre.visible or fige) and ecrit.is_empty(), "le mur derrière : ni barre ni journal %s%s" % [ecrit, " (jeu figé)" if fige else ""])

	_poser_sous(_ennemi, ou)
	await _images(10)
	var curseur: Node = _scene.get_node("Curseur")
	_verifier(curseur.forme == "normal", "un ennemi derrière : le curseur ne change pas (%s)" % curseur.forme)
	var ciblage: Node = _scene.get_node("Player/Ciblage")
	var cible_avant: Node = ciblage.cible_actuelle()
	await _clic(ou, MOUSE_BUTTON_LEFT)
	_verifier(ciblage.cible_actuelle() == cible_avant, "clic gauche : il n'est pas pris pour cible")
	_ennemi.global_position += Vector3.DOWN * 200.0

	_poser_sous(_pnj, ou)
	await _images(10)
	_verifier(not _dialogue.invite.visible, "un habitant derrière : son nom ne s'affiche pas")
	_cliques.clear()
	await _clic(ou, MOUSE_BUTTON_RIGHT)
	_verifier(_cliques.is_empty(), "clic droit : il ne lui parle pas %s" % [_cliques])
	_ecarter()

	fermer.call()
	await _images(10)
	await _souris(ou + Vector2(1, 0))
	await _images(5)
	_verifier(_barre._cadre.visible, "fermée : la barre du mur revient")


# Le plus grand contrôle visible de la fenêtre.
func _rectangle(fenetre: Node) -> Rect2:
	var meilleur := Rect2()
	var tous: Array = [fenetre] + fenetre.find_children("*", "Control", true, false)
	for c in tous:
		if c is Control and c.is_visible_in_tree() and c.mouse_filter != Control.MOUSE_FILTER_IGNORE:
			var r: Rect2 = c.get_global_rect().intersection(root.get_visible_rect())  # ce qui est à l'écran
			if r.get_area() > meilleur.get_area() and r.size.x < 1279.0:
				meilleur = r
	return meilleur


func _poser_sous(corps: Node3D, point: Vector2) -> void:
	var la := _camera.project_position(point, 2.5)
	corps.global_position = la + Vector3.DOWN * 1.0
	corps.reset_physics_interpolation()


func _ecarter() -> void:
	_ennemi.global_position = Vector3(0.0, -200.0, 0.0)
	# Derrière la caméra, près du héros : sa boutique reste ouverte.
	var heros: Node3D = _scene.get_node("Player")
	_pnj.global_position = heros.global_position + _camera.global_basis.z.normalized() * 1.5
	_pnj.reset_physics_interpolation()


func _souris(point: Vector2) -> void:
	var geste := InputEventMouseMotion.new()
	geste.position = point
	geste.global_position = point
	Input.warp_mouse(point)
	root.push_input(geste, true)
	await _images(8)


func _clic(point: Vector2, bouton: MouseButton) -> void:
	for enfonce in [true, false]:
		var clic := InputEventMouseButton.new()
		clic.button_index = bouton
		clic.position = point
		clic.global_position = point
		clic.pressed = enfonce
		root.push_input(clic, true)
		await process_frame
	await _images(6)


func _images(n: int) -> void:
	for i in n:
		await process_frame


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1
