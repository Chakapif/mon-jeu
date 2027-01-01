extends SceneTree
## =============================================================================
## test_reglages_image.gd — Qualité et rythme de l'image : ceux du départ, puis au choix
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_reglages_image.gd

const Cartes := preload("res://scripts/cartes.gd")
const Reglages := preload("res://scripts/reglages_image.gd")
const FICHIER := "user://essai_reglages_image.cfg"
const GRANDE := Vector2i(1920, 1017)

var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	_echecs += int(not condition)


func _ouvrir(carte: String) -> Node:
	var avant := current_scene
	change_scene_to_file(Cartes.CARTES[carte]["scene"])
	for i in 900:
		await process_frame
		if current_scene != null and current_scene != avant and current_scene.is_node_ready():
			break
	root.size = GRANDE
	await process_frame
	await process_frame
	return get_first_node_in_group(Reglages.GROUPE)


func _largeur() -> int:
	return roundi(root.size.x * root.scaling_3d_scale)


func _lancer() -> void:
	DirAccess.remove_absolute(FICHIER)
	Reglages.chemin_reglages = FICHIER
	var images := Engine.max_fps
	var image := await _ouvrir("essai")
	_verifier(image != null and image.choisi("finesses") == "entiere" and _largeur() == GRANDE.x and Engine.max_fps == images,
		"au départ : qualité haute dès l'ouverture, %d de large, même rythme" % _largeur())
	_verifier(not FileAccess.file_exists(FICHIER), "le départ ne s'écrit pas comme un choix du joueur")
	if image != null:
		await _essayer(image, images)
	for carte: String in ["jeu", "jeanzantest"]:
		_verifier(await _ouvrir(carte) == null and root.scaling_3d_scale == 1.0 and Engine.max_fps == images,
			"%s : image entière, système absent" % Cartes.CARTES[carte]["nom"])
	image = await _ouvrir("essai")
	_verifier(image != null and image.choisi("finesses") == "moyenne" and _largeur() == 1480, "de retour, le choix est gardé (%d de large)" % _largeur())
	image.choisir("finesses", "legere")
	await _ouvrir("jeu")
	image = await _ouvrir("essai")
	_verifier(image.choisi("finesses") == "legere" and _largeur() == 1280, "le joueur a choisi « Basse » : elle passe avant le départ")
	await _essayer_un_niveau_retire()
	DirAccess.remove_absolute(FICHIER)
	print("\n%s" % ("TOUT EST OK" if _echecs == 0 else "%d ECHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _essayer(image: Node, images: int) -> void:
	var interface := root.get_final_transform()  # la 2D : seule la 3D change de finesse
	for entree: Dictionary in Reglages.listes["finesses"]:
		image.choisir("finesses", entree["id"])
		var voulue: int = entree["largeur"] if entree["largeur"] > 0 else GRANDE.x
		_verifier(absi(_largeur() - voulue) <= 1, "%s : %d de large pour une fenêtre de %d" % [entree["nom"], _largeur(), GRANDE.x])
		_verifier(root.size == GRANDE and root.get_final_transform() == interface, "  textes et barres : toujours à la taille de la fenêtre")
	root.size = Vector2i(1200, 700)
	await process_frame
	await process_frame
	_verifier(root.scaling_3d_scale == 1.0, "petite fenêtre : dessin entier (%.2f)" % root.scaling_3d_scale)
	root.size = GRANDE
	image.choisir("rythmes", "libre_60")
	_verifier(Engine.max_fps == 60, "sans attendre l'écran : 60 images au plus")
	image.choisir("rythmes", "ecran")
	_verifier(Engine.max_fps == images, "suivre l'écran : la limite d'avant")
	image.choisir("finesses", "inconnue")
	_verifier(image.choisi("finesses") == "entiere", "un choix inconnu : celui du départ")
	var bouton: Button = current_scene.get_node("Essais/PanneauF1").find_child("Image_moyenne", true, false)
	_verifier(bouton != null, "F1 a ses boutons")
	if bouton != null:
		bouton.pressed.emit()
		await process_frame
		_verifier(image.choisi("finesses") == "moyenne", "le bouton de F1 règle la qualité : « %s »" % bouton.text)
		_verifier(_enfonces() == ["Qualite_moyenne"], "et le menu le montre %s" % [_enfonces()])
	await _essayer_le_menu(image)


## Échap > Options : trois niveaux, chacun dit ce qu'il fait ; un clic suffit, jeu en pause.
func _essayer_le_menu(image: Node) -> void:
	var menu: Node = current_scene.get_node("MenuPause")
	menu.ouvrir()
	menu.montrer_les_options(true)
	await process_frame
	await process_frame
	var boutons: Array = menu._options.get_node("Qualite").get_children()
	_verifier(boutons.map(func(b: Button) -> String: return b.text) == ["Haute (high)\nla plus nette", "Moyenne (middle)\néquilibrée", "Basse (low)\nla plus fluide"],
		"trois niveaux, avec ce qu'ils font")
	var journal: Node = load("res://scripts/debug_log.gd").new()
	journal.nb_logs_a_conserver = 0  # n'efface aucun ancien fichier
	journal.verbosite = "minimal"
	root.add_child(journal)
	root.get_node("Debug")._modules["log"] = journal
	for i in 2:
		boutons[2].pressed.emit()
		await process_frame
	_verifier(paused and image.choisi("finesses") == "legere" and _largeur() == 1280 and _enfonces() == ["Qualite_legere"],
		"un clic sur Basse : tout de suite, jeu en pause (%d de large)" % _largeur())
	boutons[1].pressed.emit()
	await process_frame
	var lignes := Array(FileAccess.get_file_as_string(journal._chemin_fichier).split("\n", false)).filter(
		func(l: String) -> bool: return l.contains("[image] qualité : "))
	_verifier(lignes.size() == 2 and lignes[0].contains("Basse (low)") and lignes[1].contains("Moyenne (middle)"),
		"au journal, une ligne par changement %s" % [lignes])
	root.get_node("Debug")._modules.erase("log")
	journal.free()
	# Les ombres : un seul réglage, réduites d'office, celles d'avant à un clic.
	var Ambiance: GDScript = load("res://scripts/ambiance.gd")
	var Lampes: GDScript = load("res://scripts/lumieres_a_ombre.gd")
	var libre: Button = menu._options.get_node("Rythme/Rythme_libre_60")
	libre.pressed.emit()
	_verifier(image.choisi("rythmes") == "libre_60" and Engine.max_fps == 60, "le rythme se choisit aussi dans Échap > Options")
	image.choisir("rythmes", "ecran")
	_verifier((menu._options.get_node("Rythme/Rythme_ecran") as Button).button_pressed, "et le menu montre le rythme en place")
	var ombres: Array = menu._options.get_node("Ombres").get_children()
	_verifier(ombres.size() == Reglages.listes["ombres"].size() and image.choisi("ombres") == Reglages.listes["depart"]["ombres"]
		and Ambiance.ombres_choisies == image.choisi("ombres"), "Ombres : %d choix, « %s » d'office" % [ombres.size(), image.choisi("ombres")])
	var avant: Button = menu._options.get_node("Ombres/OmbresImage_avant")
	avant.pressed.emit()
	await process_frame
	_verifier(image.choisi("ombres") == "avant" and Ambiance.ombres_choisies == "avant" and Lampes.comme_avant and avant.button_pressed,
		"un clic sur « Ombres d'avant » : soleil et lampes comme avant")
	image.choisir("ombres", Reglages.listes["depart"]["ombres"])
	_verifier(not Lampes.comme_avant, "et retour aux ombres réduites")
	menu.fermer()


func _enfonces() -> Array:
	return current_scene.get_node("MenuPause")._options.get_node("Qualite").get_children().filter(
		func(b: Button) -> bool: return b.button_pressed).map(func(b: Button) -> String: return String(b.name))


## « Fine » n'est plus proposée : qui l'avait choisie a le niveau voisin, pas celui du départ.
func _essayer_un_niveau_retire() -> void:
	await _ouvrir("jeu")
	var fichier := ConfigFile.new()
	fichier.set_value(Reglages.SECTION, "finesses", "fine")
	fichier.save(FICHIER)
	var image := await _ouvrir("essai")
	_verifier(image.choisi("finesses") == "moyenne" and _largeur() == 1480, "l'ancienne « Fine » devient « Moyenne » (%d de large)" % _largeur())
