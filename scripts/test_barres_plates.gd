extends SceneTree
## =============================================================================
## test_barres_plates.gd — Les barres de vie à plat : empilées, cliquables, discrètes
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_barres_plates.gd
## Carte d'essai, /barres_essai : douze squelettes serrés devant le héros. Aucune paire de
## barres ne se chevauche, chacune bouge de peu de pixels d'une image à l'autre ; un clic
## gauche sur chaque barre prend le bon ennemi, sans attaque ni caméra qui tourne ; une
## fenêtre ouverte coupe le clic ; mort, mur, boss, trop loin : pas de barre ; le coup qui
## se prépare et la malédiction se lisent ; tout passe au journal. Sans fenêtre, rien n'est
## dessiné : on lit les places calculées.

const Cartes := preload("res://scripts/cartes.gd")
const Calques := preload("res://scripts/calques.gd")

var _nb := 0
var _echecs := 0
var _journal: Array[String] = []
var _attaques := 0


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
	print("=== Barres de vie à plat ===")
	root.size = Vector2i(1280, 720)
	root.get_node("Sauvegarde").actif = false
	root.get_node("Debug").ligne_notee.connect(func(ligne: String) -> void: _journal.append(ligne))
	Catalogue.choisir_reglages("essai")
	var scene: Node = load(Cartes.CARTES["essai"]["scene"]).instantiate()
	root.add_child(scene)
	current_scene = scene
	await _images(40)
	var barres: CanvasLayer = get_first_node_in_group("barres_plates")
	_verifier(barres != null, "carte d'essai : le nœud des barres à plat est là")
	if barres == null:
		quit(1)
		return
	var joueur := root.get_node("Joueur")
	joueur.personnage.invulnerable = true
	var heros := get_first_node_in_group("joueur") as Node3D
	var ciblage: Node = get_first_node_in_group("ciblage")
	ciblage.attaque_demandee.connect(func(_e: Node3D) -> void: _attaques += 1)
	var rig: Node3D = heros.get_node("CameraPivot")
	# Les autres ennemis de la carte ne comptent pas : seuls les douze sont jugés.
	var deja: Array = get_nodes_in_group("ennemis")
	var reponse = load("res://scripts/commandes_terminal.gd").executer("/barres_essai")
	print("/barres_essai → ", reponse)
	await _images(10)
	var douze: Array = get_nodes_in_group("ennemis").filter(func(e: Node) -> bool: return not e in deja)
	_verifier(douze.size() == 12, "/barres_essai pose douze squelettes (%d)" % douze.size())
	_verifier(_journal.any(func(l: String) -> bool: return l.begins_with("[barres] essai : 12 squelettes")), "l'essai s'écrit au journal")
	for ennemi: Node in douze:
		ennemi.process_mode = Node.PROCESS_MODE_DISABLED  # immobiles : seules les barres bougent
	ciblage.perdre()
	await _images(60)
	var vues: Array = _vues(barres, douze)
	var pleines := vues.filter(func(b) -> bool: return b.forme == barres.PLEINE).size()
	var pleines_max := int(barres.reglages["pleines_max"])
	_verifier(pleines <= pleines_max and pleines >= 4 and vues.size() >= 9,
		"trop nombreuses : les %d plus importantes sont pleines, %d minces (%d à l'écran)" % [pleines, vues.size() - pleines, vues.size()])
	_sans_recouvrement(barres, douze, "sans cible")
	_pres_des_tetes(barres, douze, "sans cible")
	var chiffres := root.find_child("ChiffresDegats", true, false) as CanvasLayer
	_verifier(chiffres == null or barres.layer < chiffres.layer, "les chiffres de dégâts passent devant les barres (calques %d et %s)"
		% [barres.layer, "?" if chiffres == null else str(chiffres.layer)])
	await _images(80)  # le nombre s'écrit au plus toutes les « journal_nombre_s »
	_verifier(_journal.any(func(l: String) -> bool: return l.begins_with("[barres] barres à l'écran : ")),
		"le nombre de barres s'écrit au journal")
	# Aucun saut, même quand la cible change et que tout se range de nouveau.
	var avant := _places(barres, douze)
	var pire := 0.0
	ciblage.choisir(douze[5])
	for i in 50:
		await process_frame
		var apres := _places(barres, douze)
		for e: Node in apres:
			if avant.has(e):
				pire = maxf(pire, (apres[e] as Vector2).distance_to(avant[e]))
		avant = apres
	_verifier(pire <= float(barres.reglages["pas_max_px"]) + 1.5, "aucune barre ne saute : %.1f px au plus par image" % pire)
	_sans_recouvrement(barres, douze, "une cible au milieu")
	_pres_des_tetes(barres, douze, "une cible au milieu")
	_verifier(barres.barre_de(douze[5]).forme == barres.PLEINE and barres.barre_de(douze[5]).poussee_visee < 1.0,
		"la cible est pleine, à sa tête")
	var cible_rect: Rect2 = barres.barre_de(douze[5]).vie
	var autre_rect: Rect2 = barres.barre_de(douze[0]).vie
	_verifier(cible_rect.size.x > autre_rect.size.x and cible_rect.size.y > autre_rect.size.y,
		"la cible a la plus grande barre (%s contre %s)" % [cible_rect.size, autre_rect.size])
	_verifier(barres.barre_de(douze[5]).opacite > barres.barre_de(douze[0]).opacite, "les autres sont plus discrètes")
	# Un clic sur chaque barre.
	var bons := 0
	var lacet := rig.rotation.y
	_attaques = 0
	var cliques := 0
	for ennemi: Node in douze:
		var barre = barres.barre_de(ennemi)
		if not (barre.montree and barre.opacite > 0.5):
			continue  # effacée parce qu'elles sont trop nombreuses
		cliques += 1
		var ou: Vector2 = barre.vie.get_center()
		await _cliquer(ou)
		if ciblage.cible_actuelle() == ennemi:
			bons += 1
		else:
			print("  clic en %s : %s au lieu de %s" % [ou, ciblage.cible_actuelle(), ennemi])
		await _images(30)  # la nouvelle cible grandit, les autres se rangent
	_verifier(bons == cliques and cliques >= 9,
		"un clic sur chaque barre, pleine ou mince, prend le bon ennemi (%d sur %d)" % [bons, cliques])
	_verifier(_attaques == 0, "aucune attaque demandée par ces clics (%d)" % _attaques)
	_verifier(is_equal_approx(rig.rotation.y, lacet) and not rig.clic_gauche, "la caméra n'a pas tourné")
	_verifier(_journal.filter(func(l: String) -> bool: return l.begins_with("[barres] cible prise par la barre")).size() >= cliques - 1,
		"chaque cible prise par une barre s'écrit au journal")
	# Juste à côté de la barre : la zone de clic est un peu plus grande.
	ciblage.perdre()
	await _images(30)
	var pleine: Node = _une_pleine(barres, douze)
	var bord: Rect2 = barres.barre_de(pleine).vie
	await _cliquer(Vector2(bord.get_center().x, bord.position.y - float(barres.reglages["marge_clic_px"]) + 2.0))
	_verifier(ciblage.cible_actuelle() == pleine, "un clic juste au-dessus de la barre la prend aussi")
	# Une fenêtre ouverte coupe le clic.
	ciblage.perdre()
	var hud: Node = scene.get_node("Hud")
	var panneau := Panel.new()
	hud.panneau_ouvert = panneau
	await _images(3)
	pleine = _une_pleine(barres, douze)
	await _cliquer(barres.barre_de(pleine).vie.get_center())
	_verifier(ciblage.cible_actuelle() != pleine, "une fenêtre ouverte : le clic sur la barre ne cible pas")
	_verifier(_journal.any(func(l: String) -> bool: return l.contains("refusé : une fenêtre est ouverte")), "et le refus s'écrit au journal")
	hud.panneau_ouvert = null
	panneau.free()
	ciblage.perdre()
	await _images(20)
	# Le gros coup qui se prépare : le squelette à la hache lève son arme.
	var hache: Node = douze.filter(func(e: Node) -> bool: return e.get_node_or_null("CoupAnnonce") != null).front() \
		if douze.any(func(e: Node) -> bool: return e.get_node_or_null("CoupAnnonce") != null) else null
	if hache != null:
		var coup: Node = hache.get_node("CoupAnnonce")
		coup.annonce = float(coup.fiche["annonce_s"]) * 0.5
		await _images(10)
		var lu: Dictionary = barres.barre_de(hache).coup
		_verifier(not lu.is_empty() and absf(lu["part"] - 0.5) < 0.05 and lu["parable"] == bool(coup.fiche["parable"]),
			"le gros coup qui se prépare se lit sous sa barre (%s)" % lu)
		await _images(20)  # sa barre a grandi, les voisines ont fini de glisser
		_sans_recouvrement(barres, douze, "pendant un gros coup")
		coup.annonce = 0.0
	else:
		_verifier(false, "un squelette à la hache, qui annonce son coup, parmi les douze")
	# Un effet posé par le héros, d'un fournisseur quelconque.
	var fournisseur := Node.new()
	fournisseur.set_script(_fournisseur())
	fournisseur.set("vise", douze[7])
	fournisseur.add_to_group(barres.GROUPE_EFFETS)
	root.add_child(fournisseur)
	await _images(40)  # sa barre grandit d'un coup, les voisines glissent
	_verifier(barres.barre_de(douze[7]).effets.size() == 1 and barres.barre_de(douze[0]).effets.is_empty(),
		"un effet du héros se lit sur la bonne barre, avec son temps")
	_sans_recouvrement(barres, douze, "avec un effet")
	fournisseur.free()
	# Mort : la barre part.
	var mort: Node = _une_pleine(barres, douze)
	mort.process_mode = Node.PROCESS_MODE_INHERIT
	mort.subir_degats(10000000)
	await _images(30)
	_verifier(not mort.est_vivant() and barres.barre_de(mort).opacite == 0.0, "ennemi mort : sa barre est partie")
	_verifier(_journal.any(func(l: String) -> bool: return l.begins_with("[barres] barre retirée") and l.contains("mort")), "et cela s'écrit au journal")
	# Boss : rien au-dessus de lui.
	var boss: Node = douze[1]
	boss.add_to_group("boss")
	await _images(20)
	_verifier(barres.barre_de(boss).opacite == 0.0, "un boss n'a rien au-dessus de lui")
	boss.remove_from_group("boss")
	# Loin : plus petite, puis rien.
	var loin: Node3D = douze[4]
	var place := loin.global_position
	var camera := root.get_camera_3d()
	var vers := (loin.global_position - camera.global_position) * Vector3(1, 0, 1)
	var petite: float = barres.barre_de(loin).echelle
	loin.global_position = camera.global_position + vers.normalized() * 30.0 + Vector3.DOWN * 2.0
	await _images(20)
	var a_trente: float = barres.barre_de(loin).echelle
	_verifier(a_trente < petite, "à 30 m, la barre rétrécit (échelle %.2f puis %.2f)" % [petite, a_trente])
	loin.global_position = camera.global_position + vers.normalized() * 80.0
	await _images(20)
	_verifier(barres.barre_de(loin).opacite == 0.0, "à 80 m, plus de barre")
	loin.global_position = place
	# Un mur entre la caméra et eux : plus aucune barre.
	var mur := StaticBody3D.new()
	mur.collision_layer = Calques.DECOR
	var forme := CollisionShape3D.new()
	var boite := BoxShape3D.new()
	boite.size = Vector3(60.0, 40.0, 0.5)
	forme.shape = boite
	mur.add_child(forme)
	scene.add_child(mur)
	# Entre le héros et eux : plus près, le bras de la caméra le prendrait et passerait devant.
	var devant := (-camera.global_basis.z * Vector3(1, 0, 1)).normalized()
	mur.global_position = heros.global_position + devant * 4.0 + Vector3.UP * 2.0
	mur.look_at(mur.global_position + devant)
	for i in 40:
		await physics_frame
	await _images(20)
	var a_travers := _vues(barres, douze).size()
	_verifier(a_travers == 0, "un mur devant : aucune barre à travers (%d)" % a_travers)
	mur.free()
	await _images(30)
	_verifier(_vues(barres, douze).size() >= 7, "le mur parti, elles reviennent (%d)" % _vues(barres, douze).size())
	print("=== %d vérifications, %d échec(s) ===" % [_nb, _echecs])
	scene.free()
	quit(1 if _echecs > 0 else 0)


func _vues(barres: CanvasLayer, liste: Array) -> Array:
	return barres.montrees().filter(func(b) -> bool: return b.ennemi in liste and b.opacite > 0.2)


# Le bas et le milieu de chaque barre : ce qui doit glisser, pas sauter.
func _places(barres: CanvasLayer, liste: Array) -> Dictionary:
	var places := {}
	for b in _vues(barres, liste):
		places[b.ennemi] = Vector2(b.rect.get_center().x, b.rect.end.y)
	return places


func _sans_recouvrement(barres: CanvasLayer, liste: Array, quand: String) -> void:
	var vues := _vues(barres, liste)
	var paires := 0
	for i in vues.size():
		for j in range(i + 1, vues.size()):
			if (vues[i].rect as Rect2).intersects(vues[j].rect):
				paires += 1
				print("  %s : %s et %s" % [quand, vues[i].rect, vues[j].rect])
	_verifier(paires == 0, "%s : aucune paire de barres ne se recouvre (%d barres)" % [quand, vues.size()])


# Chacune reste près de sa tête : poussée au plus de « poussee_max_hauteurs » hauteurs de barre.
func _pres_des_tetes(barres: CanvasLayer, liste: Array, quand: String) -> void:
	var limite := float(barres.reglages["poussee_max_hauteurs"]) * (float(barres.reglages["hauteur_px"]) + float(barres.reglages["ecart_px"]))
	var pire := 0.0
	for b in _vues(barres, liste):
		pire = maxf(pire, absf(b.poussee_visee))
	_verifier(pire <= limite + 0.5, "%s : chaque barre reste près de sa tête (%.0f px au plus, %.0f permis)" % [quand, pire, limite])


func _une_pleine(barres: CanvasLayer, liste: Array) -> Node:
	for e: Node in liste:
		var b = barres.barre_de(e)
		if b != null and b.montree and b.forme == barres.PLEINE and b.opacite > 0.5 and e.est_vivant():
			return e
	return liste[0]


func _cliquer(ou: Vector2) -> void:
	for appuye in [true, false]:
		var clic := InputEventMouseButton.new()
		clic.button_index = MOUSE_BUTTON_LEFT
		clic.pressed = appuye
		clic.position = ou
		clic.global_position = ou
		root.push_input(clic, true)
		await process_frame
	await process_frame


func _fournisseur() -> GDScript:
	var script := GDScript.new()
	script.source_code = "extends Node\nvar vise: Node\nfunc effets_sur(e: Node) -> Array:\n\treturn [{\"icone\": null, \"reste\": 4.0, \"duree\": 8.0}] if e == vise else []\n"
	script.reload()
	return script
