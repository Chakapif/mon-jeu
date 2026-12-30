extends SceneTree
## =============================================================================
## test_portes_se_ferment.gd — Une porte se ferme toujours (carte d'essai)
## =============================================================================
##   godot --headless --fixed-fps 60 --path . --script res://scripts/test_portes_se_ferment.gd
##
## Toutes les portes de la carte, et une porte de maison contre un mur, de dehors et de
## dedans, le héros de 0 à 2,5 m : si l'écran propose de la fermer, un vrai clic droit sur ce
## texte la ferme, et F aussi. Dans le passage, au milieu ou contre le montant, il est écarté
## du côté où il était, jamais dans la porte ni dans un mur. Un ennemi la bloque, et l'écran le
## dit. Sur Jeanzantest, rien ne change.

const Cartes := preload("res://scripts/cartes.gd")
const Apparition := preload("res://scripts/apparition.gd")
const Calques := preload("res://scripts/calques.gd")
const ToucheFouiller := preload("res://scripts/touche_fouiller.gd")
const PORTE := preload("res://scenes/porte_battante.tscn")
const MAISON := Vector2(1.5, 2.85)  # maison.gd, PASSAGE
const RAYON := 0.35                 # player.tscn
const LOINS := [0.02, 0.3, 0.6, 1.0, 1.8, 2.5]

var _echecs := 0
var _joueur: CharacterBody3D
var _camera: Camera3D


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _images(n: int) -> void:
	for i in n:
		await physics_frame
		await process_frame


func _ouvrir_la_carte(carte: String) -> void:
	print("\n-- Carte : %s --" % carte)
	var chemin: String = Cartes.CARTES[carte]["scene"]
	change_scene_to_file(chemin)
	for i in 900:
		await process_frame
		if i > 10 and current_scene != null and current_scene.scene_file_path == chemin and current_scene.is_node_ready():
			break
	await _images(5)
	_joueur = current_scene.get_node("Player")
	for groupe: String in ["ennemis", "pnj_amicaux"]:  # aucun ne vient se mettre dans une porte
		for quelqu_un: Node in get_nodes_in_group(groupe):
			quelqu_un.process_mode = Node.PROCESS_MODE_DISABLED
	_camera = Camera3D.new()
	current_scene.add_child(_camera)
	_camera.make_current()


func _portes() -> Array:
	return get_nodes_in_group(ToucheFouiller.GROUPE).filter(func(n: Node) -> bool: return n.has_method("basculer"))


func _nom(porte: Node3D) -> String:
	return "%s/%s" % [porte.get_parent().name, porte.name]


func _fin(porte: Node3D) -> void:
	for i in 200:
		await _images(1)
		if porte._mouvement == null or not porte._mouvement.is_running():
			break
	await _images(3)


func _poser(porte: Node3D, x: float, z: float) -> void:
	_joueur.global_position = porte.to_global(Vector3(x, 0.05, z + porte._forme.position.z))
	_joueur.velocity = Vector3.ZERO
	await _images(4)


func _ouverte(porte: Node3D) -> void:
	if not porte.ouverte:
		await _poser(porte, 0.0, 1.6)
		porte.basculer()
		await _fin(porte)


func _ici(porte: Node3D) -> Vector3:
	return porte.to_local(_joueur.global_position) - Vector3(0, 0, porte._forme.position.z)


# Son corps, un rien plus mince, ne touche aucun décor.
func _dans_un_mur() -> bool:
	var corps := CapsuleShape3D.new()
	corps.radius = RAYON - 0.05
	corps.height = 1.4
	var demande := PhysicsShapeQueryParameters3D.new()
	demande.shape = corps
	demande.transform = Transform3D(Basis(), _joueur.global_position + Vector3.UP * 1.0)
	demande.collision_mask = Calques.DECOR
	demande.exclude = [_joueur.get_rid()]
	return not current_scene.get_world_3d().direct_space_state.intersect_shape(demande, 1).is_empty()


# La caméra derrière le héros, face à la porte ; un appui bref là où [param vise] se voit.
func _clic_droit(porte: Node3D, vise: Vector3) -> void:
	var ici := _ici(porte)
	var recul := ici.z + 3.0 * signf(ici.z)
	_camera.global_position = porte.to_global(Vector3(0.4, 2.0, recul + porte._forme.position.z))
	_camera.look_at(porte.to_global(Vector3(0.0, 1.2, porte._forme.position.z)))
	await _images(1)
	var point := _camera.unproject_position(vise)
	for appuye: bool in [true, false]:
		var clic := InputEventMouseButton.new()
		clic.button_index = MOUSE_BUTTON_RIGHT
		clic.pressed = appuye
		clic.position = point
		clic.global_position = point
		root.push_input(clic, true)
	await _images(1)


func _touche_f() -> void:
	for appuye: bool in [true, false]:
		var touche := InputEventKey.new()
		touche.physical_keycode = KEY_F
		touche.keycode = KEY_F
		touche.pressed = appuye
		root.push_input(touche)
	await _images(1)


func _juger(porte: Node3D, x: float, z: float, comment: String) -> void:
	await _ouverte(porte)
	await _poser(porte, x, z)
	var avant := _ici(porte)
	var gene := _dans_un_mur()  # la place était déjà prise (un pied d'escalier) : on ne juge pas
	var propose: bool = porte._invite.visible and "fermer la porte" in porte._invite.text
	match comment:
		"clic sur le texte": await _clic_droit(porte, porte._invite.global_position)
		"clic dans le passage": await _clic_droit(porte, porte.to_global(Vector3(-porte.ouverture.x * 0.3, 0.7, porte._forme.position.z)))
		_: await _touche_f()
	await _fin(porte)
	var apres := _ici(porte)
	_verifier(propose and not porte.ouverte and porte._a_ecarter(_joueur) == 0.0 and signf(apres.z) == signf(avant.z)
		and (gene or not _dans_un_mur()) and absf(apres.z - avant.z) < 1.0,
		"%s, à %.0f cm%s, %s : fermée, il est à %.0f cm%s" % ["dehors" if z > 0.0 else "dedans", absf(avant.z) * 100.0,
		", contre le montant" if x != 0.0 else "", comment, absf(apres.z) * 100.0, "" if propose else " (rien n'était proposé)"])


func _tester(porte: Node3D) -> void:
	print("\n-- %s, large de %.1f m --" % [_nom(porte), porte.ouverture.x])
	var montant: float = porte.ouverture.x * 0.5 - RAYON - 0.06
	for cote: float in [1.0, -1.0]:
		for loin: float in LOINS:
			await _juger(porte, 0.0, loin * cote, "clic sur le texte")
			await _juger(porte, 0.0, loin * cote, "clic dans le passage")
			await _juger(porte, 0.0, loin * cote, "touche F")
			if loin < 1.5:
				for x: float in [montant, -montant]:
					await _juger(porte, x, loin * cote, "touche F")


# Une porte de maison, et un mur qui part du montant, dehors comme dedans.
func _porte_de_maison() -> Node3D:
	var maison := Node3D.new()
	maison.name = "Maison"
	current_scene.add_child(maison)
	maison.global_position = Vector3(0, 60, 0)
	for boite: Array in [[Vector3(20, 1, 20), Vector3(0, -0.5, 0)],
			[Vector3(3, 3, 0.3), Vector3(-1.5 - MAISON.x / 2.0, 1.5, 0)], [Vector3(3, 3, 0.3), Vector3(1.5 + MAISON.x / 2.0, 1.5, 0)],
			[Vector3(0.3, 3, 3), Vector3(MAISON.x / 2.0 + 0.15, 1.5, -1.6)], [Vector3(0.3, 3, 3), Vector3(MAISON.x / 2.0 + 0.15, 1.5, 1.6)]]:
		var mur := StaticBody3D.new()
		mur.collision_layer = Calques.DECOR
		var forme := CollisionShape3D.new()
		forme.shape = BoxShape3D.new()
		forme.shape.size = boite[0]
		mur.add_child(forme)
		mur.position = boite[1]
		maison.add_child(mur)
	var porte: Node3D = PORTE.instantiate()
	porte.ouverture = MAISON
	porte.ouverte = true
	maison.add_child(porte)
	return porte


func _tester_un_ennemi(porte: Node3D) -> void:
	print("\n-- Un ennemi : %s --" % _nom(porte))
	await _ouverte(porte)
	await _poser(porte, 0.0, 1.8)
	var squelette := Apparition.creer("squelette_guerrier")
	squelette.position = porte.to_global(Vector3(0.0, 0.1, porte._forme.position.z - 2.5))
	squelette.process_mode = Node.PROCESS_MODE_DISABLED
	squelette.disable_mode = CollisionObject3D.DISABLE_MODE_KEEP_ACTIVE
	current_scene.add_child(squelette)
	await _images(3)
	await _clic_droit(porte, squelette.global_position + Vector3.UP * 1.0)
	_verifier(porte.ouverte and not porte._mouvement.is_running(), "visé derrière la porte ouverte, le clic est pour lui")
	squelette.global_position = porte.to_global(Vector3(0.0, 0.6, porte._forme.position.z - 1.5))  # derrière le texte
	await _images(3)
	await _clic_droit(porte, porte._invite.global_position)
	await _fin(porte)
	_verifier(not porte.ouverte, "caché derrière le texte, le clic est pour la porte")
	porte.basculer()
	await _fin(porte)
	squelette.global_position = porte.to_global(Vector3(0.2, 0.1, porte._forme.position.z + 0.2))
	await _images(3)
	_verifier(porte._invite.text == "Un ennemi bloque la porte", "dans le passage, l'écran dit : « %s »" % porte._invite.text)
	var messages: Node = current_scene.get_node("ButinJoueur")._messages
	_verifier(not porte.clic_droit() and porte.ouverte
		and messages.get_children().any(func(l: Label) -> bool: return l.text.begins_with("Un ennemi bloque")), "elle reste ouverte, et le dit")
	squelette.free()
	await _images(2)
	_verifier(porte.clic_droit(), "lui parti, elle se ferme")
	await _images(3)
	_verifier(not porte._invite.visible, "pendant qu'elle bouge, rien n'est proposé")
	await _fin(porte)


func _lancer() -> void:
	root.get_node("Sauvegarde").actif = false
	await _ouvrir_la_carte("essai")
	root.get_node("Joueur").personnage.gagner_niveaux(20)
	var portes := _portes()
	_verifier(portes.size() >= 5, "%d portes sur la carte : %s" % [portes.size(), portes.map(_nom)])
	var maison := _porte_de_maison()
	await _images(3)
	await _tester(maison)
	await _tester_un_ennemi(maison)
	for porte: Node3D in portes:
		await _tester(porte)
	await _ouvrir_la_carte("jeanzantest")
	for porte: Node3D in _portes():
		await _ouverte(porte)
		await _poser(porte, 0.0, 0.5)
		_verifier(not porte.clic_droit() and porte.ouverte and porte.loin_du_passage(Vector3.ZERO, Vector3.FORWARD) == INF,
			"jeanzantest, %s : comme avant, elle attend que le seuil soit libre" % _nom(porte))
	print("\n=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)
