extends SceneTree
## =============================================================================
## test_noms_au_dessus.gd — Le nom des gens au-dessus d'eux, avec les barres à plat
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_noms_au_dessus.gd
## Carte d'essai : deux habitants au milieu de douze squelettes (/barres_essai). Leur nom se
## lit, sans recouvrir aucune barre ; cliquer le nom revient à cliquer l’habitant ; rien quand on
## lui parle, trop loin, derrière un mur, ni quand Options les cache ; tout au journal.
## Sans fenêtre, rien n'est dessiné : on lit les places calculées.

const Cartes := preload("res://scripts/cartes.gd")
const Calques := preload("res://scripts/calques.gd")

var _nb := 0
var _echecs := 0
var _journal: Array[String] = []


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


func _lancer() -> void:
	print("=== Noms au-dessus des gens ===")
	root.size = Vector2i(1280, 720)
	root.get_node("Sauvegarde").actif = false
	root.get_node("Debug").ligne_notee.connect(func(ligne: String) -> void: _journal.append(ligne))
	Catalogue.choisir_reglages("essai")
	var scene: Node = load(Cartes.CARTES["essai"]["scene"]).instantiate()
	root.add_child(scene)
	current_scene = scene
	await _images(40)
	var barres: CanvasLayer = get_first_node_in_group("barres_plates")
	_verifier(barres != null and barres._noms_allumes, "carte d'essai : les noms sont allumés")
	if barres == null:
		quit(1)
		return
	barres.montrer_les_noms(true)
	# Partie neuve : l'histoire dit « une femme », pas son nom ; il s'écrit une fois l'étape passée.
	var femme: Array = get_nodes_in_group("pnj_amicaux").filter(func(p: Node) -> bool: return str(p.get("id_pnj")) == "pnj_villageoise")
	_verifier(femme.size() == 1 and barres._etiquette(femme[0]) == "", "au réveil, le nom de la femme du chemin ne s'écrit pas (%d)" % femme.size())
	if not femme.is_empty():
		var tus: Dictionary = barres.reglages["noms"]["tus"]
		barres.reglages["noms"]["tus"] = {"pnj_villageoise": ["une autre étape"]}
		_verifier(barres._etiquette(femme[0]) == "Maëlle", "hors de cette étape, il s'écrit : « %s »" % barres._etiquette(femme[0]))
		barres.reglages["noms"]["tus"] = tus
	root.get_node("Joueur").personnage.invulnerable = true
	var heros := get_first_node_in_group("joueur") as Node3D
	var camera := root.get_camera_3d()
	var deja: Array = get_nodes_in_group("ennemis") + get_nodes_in_group("pnj_amicaux")
	load("res://scripts/commandes_terminal.gd").executer("/barres_essai")
	var devant := (-camera.global_basis.z * Vector3(1, 0, 1)).normalized()
	var cote := devant.cross(Vector3.UP).normalized()
	var gens: Array = []
	for i in 2:
		var pnj: Node3D = load("res://scenes/pnj_amical.tscn").instantiate()
		pnj.id_pnj = "captif_du_nord"
		scene.add_child(pnj)
		pnj.global_position = barres._au_sol(heros, heros.global_position + devant * (7.5 + i * 1.1) + cote * (i - 0.5) * 1.1)
		gens.append(pnj)
	await _images(10)
	var tous: Array = (get_nodes_in_group("ennemis") + get_nodes_in_group("pnj_amicaux")).filter(func(e: Node) -> bool: return not e in deja)
	for e: Node in tous:
		e.process_mode = Node.PROCESS_MODE_DISABLED
	await _images(120)
	var noms: Array = gens.map(func(p: Node) -> Variant: return barres.barre_de(p))
	_verifier(noms.all(func(b) -> bool: return b != null and b.nom and b.montree and b.opacite > 0.5 and b.etiquette == "Habitant du Nord"),
		"les deux habitants ont leur nom à l'écran (%s)" % [noms.map(func(b) -> String: return "?" if b == null else "%s %.1f" % [b.etiquette, b.opacite])])
	_sans_recouvrement(barres, tous, "noms et barres mêlés")
	_verifier(_journal.any(func(l: String) -> bool: return l.begins_with("[barres] noms à l'écran : ")), "le nombre de noms s'écrit au journal")
	# Cliquer le nom revient à cliquer l'habitant.
	var dialogue: Node = scene.get_node("Dialogue")
	var ou: Vector2 = noms[0].rect.get_center()
	_verifier(dialogue.personnage_sous(ou) == gens[0], "le dialogue voit l'habitant sous son nom")
	_verifier(barres.barre_sous(ou) == null, "le nom n'est pas une barre : le clic gauche ne cible pas")
	await _cliquer(MOUSE_BUTTON_RIGHT, ou)
	_verifier(_journal.any(func(l: String) -> bool: return l.begins_with("[barres] clic droit sur le nom de")),
		"le clic sur le nom s'écrit au journal")
	_verifier(_journal.any(func(l: String) -> bool: return l.begins_with("[clic_droit] ") and l.contains(str(gens[0].id_pnj))),
		"et le dialogue l'a reçu comme un clic droit sur lui")
	if dialogue.est_ouvert():
		dialogue.fermer()
	await _images(10)
	# Quand on lui parle : rien.
	gens[1].en_dialogue = true
	await _images(30)
	_verifier(barres.barre_de(gens[1]).opacite == 0.0 and barres.barre_de(gens[0]).opacite > 0.5, "quand on lui parle : son nom part, pas celui de l'autre")
	gens[1].en_dialogue = false
	# Options les cache.
	barres.montrer_les_noms(false)
	await _images(30)
	_verifier(gens.all(func(p: Node) -> bool: return barres.barre_de(p).opacite == 0.0) and barres.nom_sous(ou) == null,
		"cachés dans Options : plus aucun nom, ni de clic dessus")
	_verifier(_journal.any(func(l: String) -> bool: return l.contains("noms des gens : cachés (Options)")), "le choix d'Options s'écrit au journal")
	barres.montrer_les_noms(true)
	await _images(30)
	# Trop loin.
	var place: Vector3 = gens[0].global_position
	gens[0].global_position = camera.global_position + devant * 32.0
	await _images(30)
	_verifier(barres.barre_de(gens[0]).opacite == 0.0, "à 32 m, plus de nom")
	gens[0].global_position = place
	# Un mur entre eux et la caméra.
	var mur := StaticBody3D.new()
	mur.collision_layer = Calques.DECOR
	var forme := CollisionShape3D.new()
	var boite := BoxShape3D.new()
	boite.size = Vector3(60.0, 40.0, 0.5)
	forme.shape = boite
	mur.add_child(forme)
	scene.add_child(mur)
	mur.global_position = heros.global_position + devant * 4.0 + Vector3.UP * 2.0
	mur.look_at(mur.global_position + devant)
	for i in 40:
		await physics_frame
	await _images(20)
	_verifier(gens.all(func(p: Node) -> bool: return barres.barre_de(p).opacite == 0.0), "un mur devant : aucun nom à travers")
	mur.free()
	print("=== %d vérifications, %d échec(s) ===" % [_nb, _echecs])
	scene.free()
	quit(1 if _echecs > 0 else 0)


func _sans_recouvrement(barres: CanvasLayer, liste: Array, quand: String) -> void:
	var vues: Array = barres.montrees().filter(func(b) -> bool: return b.ennemi in liste and b.opacite > 0.2)
	var paires := 0
	for i in vues.size():
		for j in range(i + 1, vues.size()):
			if (vues[i].rect as Rect2).intersects(vues[j].rect):
				paires += 1
				print("  %s : %s et %s" % [quand, vues[i].rect, vues[j].rect])
	# Les barres en trop deviennent minces ou s'effacent (barres_plates.json, « pleines_max ») :
	# les deux noms passent avant des squelettes qui n'attaquent pas, quelques barres restent.
	var noms := vues.filter(func(b) -> bool: return b.nom).size()
	var assez := noms >= 2 and vues.size() - noms >= (4 if barres._barres_allumees else 0)
	if paires > 0 or not assez:
		for e: Node in liste:
			var b = barres.barre_de(e)
			print("  %s : %s" % [e.name, "sans barre" if b == null else "forme %d, montrée %s, opacité %.2f, mur %s, rayon %d, rect %s, poussée %.1f" % [
				b.forme, b.montree, b.opacite, b.mur, b.rayon_passe, b.rect, b.poussee_visee]])
	_verifier(paires == 0 and assez, "%s : rien ne se recouvre (%d noms, %d barres)" % [quand, noms, vues.size() - noms])


func _cliquer(bouton: MouseButton, ou: Vector2) -> void:
	for appuye in [true, false]:
		var clic := InputEventMouseButton.new()
		clic.button_index = bouton
		clic.pressed = appuye
		clic.position = ou
		clic.global_position = ou
		root.push_input(clic, true)
		await process_frame
	await process_frame
