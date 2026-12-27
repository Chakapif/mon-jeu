extends SceneTree
## =============================================================================
## test_qualite_objets.gd — La rareté se voit dans le profil et dans le sac
## =============================================================================
##   godot --headless --path . -s res://scripts/test_qualite_objets.gd
## Avec une fenêtre et `-- --image=/chemin.png`, enregistre aussi le profil.

const Butin := preload("res://scripts/butin.gd")

var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== La qualité des objets ===")
	var joueur: Node = root.get_node("Joueur")
	var scene: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(scene)
	await _images()
	var hud: CanvasLayer = scene.get_node("Hud")

	# Une pièce de chaque qualité, une par emplacement.
	var bases := {}
	for objet in Catalogue.lister_objets():
		if not bases.has(objet["emplacement"]):
			bases[objet["emplacement"]] = objet["id"]
	var raretes := Catalogue.lister_raretes()
	var emplacements := ["arme", "bouclier", "casque", "torse"]
	var portes := {}
	for i in raretes.size():
		var emplacement: String = emplacements[i % emplacements.size()]
		portes[emplacement] = [Butin.cle(bases[emplacement], raretes[i]["id"]), raretes[i]]
	for emplacement in portes:
		joueur.personnage.equipement.equiper_objet(emplacement, portes[emplacement][0])

	hud.bouton_profil.pressed.emit()
	await _images()
	for i in emplacements.size():
		if not portes.has(emplacements[i]):
			continue
		var rarete: Dictionary = portes[emplacements[i]][1]
		var ligne: Node = hud.liste_equipement_profil.get_child(i)
		var icone: Control = ligne.get_child(0)
		var texte: Label = ligne.get_child(1)
		var couleur := Color(rarete["couleur"])
		_verifier(texte.text.ends_with("\n" + rarete["nom"])
			and texte.get_theme_color("font_color").is_equal_approx(couleur)
			and icone.self_modulate.is_equal_approx(couleur) and icone.texture != null
			and icone.tooltip_text.contains(rarete["nom"]),
			"profil, %s : « %s » à sa couleur" % [emplacements[i], texte.text.replace("\n", " / ")])
	var cadre: Rect2 = hud.panneau_profil.get_global_rect()
	_verifier(cadre.encloses(hud.liste_equipement_profil.get_global_rect()),
		"profil : l'équipement tient dans le cadre")
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--image="):
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(argument.trim_prefix("--image="))

	# Les mêmes pièces dans le sac.
	for emplacement in portes:
		joueur.inventaire.ajouter(portes[emplacement][0])
	hud.bouton_sac.pressed.emit()
	await _images()
	for emplacement in portes:
		var cle: String = portes[emplacement][0]
		var rarete: Dictionary = portes[emplacement][1]
		var cases: Array = hud.grille_objets.get_children().filter(
			func(c): return c.get("cle") == cle)
		_verifier(not cases.is_empty()
			and cases[0].self_modulate.is_equal_approx(Color(rarete["couleur"]))
			and cases[0].tooltip_text.contains("\n" + rarete["nom"]),
			"sac, %s %s : couleur et qualité" % [emplacement, rarete["nom"]])

	scene.free()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _images() -> void:
	for i in 3:
		await process_frame


func _verifier(ok: bool, texte: String) -> void:
	print("[OK] " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1
