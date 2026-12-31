extends SceneTree
## =============================================================================
## test_petites_barres.gd — La vie des deux dragons, en petit, hors du combat
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_petites_barres.gd
## Carte d'essai : deux petites barres à droite du cadre de la cible, jamais plus bas que
## lui, sans rien recouvrir, à plusieurs tailles de fenêtre. Un clic change de cible.
## Jeanzantest et la carte de jeu gardent les grandes barres.

const Cartes := preload("res://scripts/cartes.gd")

var _nb := 0
var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	_nb += 1
	print("[OK] " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _images(nombre: int) -> void:
	for i in nombre:
		await process_frame


func _ouvrir(carte: String) -> Node:
	var scene: Node = load(Cartes.CARTES[carte]["scene"]).instantiate()
	root.add_child(scene)
	current_scene = scene
	await _images(30)
	return scene


func _lancer() -> void:
	print("=== Petites barres des dragons ===")
	# Les petites barres, sans la ligne du haut (test_barres_en_haut) : forcé avant la carte, ses
	# dragons naissent avec.
	Catalogue.choisir_reglages("essai")
	Catalogue.forcer_systeme("barres_en_haut", false)
	var scene := await _ouvrir("essai")
	var evenement := get_first_node_in_group("evenement_manche")
	evenement.reprise_imposee = true
	evenement._rendre("boss")
	evenement._rendre("dragon_volant")
	await _images(20)
	var boss: Node3D = get_first_node_in_group("boss")
	var volant: Node = get_first_node_in_group("dragon_combat")
	var ciblage: Node = get_first_node_in_group("ciblage")
	var barres: Array = [boss._barre, volant._barre]
	_verifier(barres.all(func(b: CanvasLayer) -> bool: return b.petite and b.is_in_group("barres_boss")),
		"carte d'essai : les deux dragons ont une petite barre, et c'est toujours un combat de boss")
	for noeud: Node in [boss, volant, volant.get_parent().get_node("Attaques")]:
		noeud.process_mode = Node.PROCESS_MODE_DISABLED  # seules les barres sont jugées
	barres[0].process_mode = Node.PROCESS_MODE_ALWAYS
	barres[1].process_mode = Node.PROCESS_MODE_ALWAYS
	barres[0].visible = true
	barres[1].visible = true
	var butin: Node = root.find_child("ButinJoueur", true, false)
	butin.message("Potion")
	await _images(3)
	_verifier(butin._messages.get_global_rect().position.y < 190.0 and load("res://scripts/combats_dynamiques.gd").combat_de_boss(self),
		"plus de place perdue dessous : les messages remontent (%d)" % butin._messages.get_global_rect().position.y)
	for taille: Vector2i in [Vector2i(1280, 720), Vector2i(1920, 1017), Vector2i(1920, 1080), Vector2i(1280, 960)]:
		root.size = taille
		for vise: bool in [false, true]:
			if vise:
				ciblage.choisir(boss)
			else:
				ciblage.perdre()
			await _images(4)
			_places("%s, %s" % [taille, "Cethiel visée" if vise else "sans cible"], barres, ciblage)
	# Ce qu'on y lit.
	barres[0].definir("Cethiel", 1000)
	barres[0].actualiser(775)
	barres[0].enerver()
	await _images(2)
	_verifier(barres[0]._nom.text == "Cethiel" and barres[0]._part.text == "78 %" and barres[0]._nom.modulate != Color.WHITE,
		"son nom, « %s », et la couleur de la fureur" % barres[0]._part.text)
	# Le bord dit qui est la cible, un clic en change.
	ciblage.choisir(boss)
	await _images(3)
	_verifier(barres[0]._fond.border_color != barres[1]._fond.border_color, "le bord de la cible s'éclaire")
	var place: float = barres[1].cadre.get_global_rect().position.y
	var clic := InputEventMouseButton.new()
	clic.button_index = MOUSE_BUTTON_LEFT
	clic.pressed = true
	volant.cible.touchable = true
	barres[1].cadre.gui_input.emit(clic)
	await _images(3)
	_verifier(ciblage.cible_actuelle() == volant.cible, "un clic sur la seconde barre vise l'autre dragon")
	_verifier(barres[1].cadre.get_global_rect().position.y == place, "rien ne saute quand la cible change")
	scene.free()
	await _images(2)
	for carte: String in ["jeanzantest", "jeu"]:
		if not Cartes.CARTES.has(carte):
			continue
		scene = await _ouvrir(carte)
		var grandes := get_nodes_in_group("boss").filter(func(b: Node) -> bool: return b.get("_barre") != null)
		_verifier(get_nodes_in_group("petites_barres_boss").is_empty()
			and grandes.all(func(b: Node) -> bool: return not b._barre.petite), "%s : les grandes barres d'avant (%d)" % [carte, grandes.size()])
		scene.free()
		await _images(2)
	print("=== %d vérifications, %d échec(s) ===" % [_nb, _echecs])
	quit(1 if _echecs > 0 else 0)


func _places(quoi: String, barres: Array, ciblage: Node) -> void:
	var ecran := root.get_visible_rect()
	var zones := {}
	for nom: String in ["Minimap", "ListeATester", "SuiviQuetes", "ButinJoueur"]:
		var noeud := root.find_child(nom, true, false)
		if noeud == null:
			continue
		for controle: Node in [noeud] + noeud.find_children("*", "Control", true, false):
			if controle is Control and controle.is_visible_in_tree() and controle.get_global_rect().size.y > 0.0 \
					and controle.get_global_rect().size.x < ecran.size.x * 0.6:
				zones[nom + "/" + controle.name] = controle.get_global_rect()
	if ciblage._cadre.cadre.visible:
		zones["cible"] = ciblage._cadre.cadre.get_global_rect()
	var couverts := []
	var rects := barres.map(func(b: CanvasLayer) -> Rect2: return b.cadre.get_global_rect())
	for rect: Rect2 in rects:
		for nom: String in zones:
			if rect.intersects(zones[nom]):
				couverts.append(nom)
	_verifier(couverts.is_empty() and not rects[0].intersects(rects[1]), "%s : rien ne se recouvre, %d zones regardées %s" % [quoi, zones.size(), couverts])
	_verifier(rects.all(func(r: Rect2) -> bool: return r.end.y <= 90.0 and r.position.x > ecran.size.x / 2.0 and r.end.x < ecran.size.x and r.size.x <= 200.0),
		"%s : en haut, à droite de la cible (%s et %s)" % [quoi, rects[0], rects[1]])
