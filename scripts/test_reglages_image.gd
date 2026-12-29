extends SceneTree
## =============================================================================
## test_reglages_image.gd — Finesse et rythme de l'image : ceux du départ, puis au choix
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
	_verifier(image != null and image.choisi("finesses") == "legere" and _largeur() == 1280 and Engine.max_fps == images,
		"au départ : finesse légère dès l'ouverture, %d de large, même rythme" % _largeur())
	_verifier(not FileAccess.file_exists(FICHIER), "le départ ne s'écrit pas comme un choix du joueur")
	if image != null:
		await _essayer(image, images)
	for carte: String in ["jeu", "jeanzantest"]:
		_verifier(await _ouvrir(carte) == null and root.scaling_3d_scale == 1.0 and Engine.max_fps == images,
			"%s : image entière, système absent" % Cartes.CARTES[carte]["nom"])
	image = await _ouvrir("essai")
	_verifier(image != null and image.choisi("finesses") == "moyenne" and _largeur() == 1480, "de retour, le choix est gardé (%d de large)" % _largeur())
	image.choisir("finesses", "entiere")
	await _ouvrir("jeu")
	image = await _ouvrir("essai")
	_verifier(image.choisi("finesses") == "entiere" and root.scaling_3d_scale == 1.0, "le joueur a choisi « Entière » : elle passe avant le départ")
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
	_verifier(image.choisi("finesses") == "legere", "un choix inconnu : celui du départ")
	var bouton: Button = current_scene.get_node("Essais/PanneauF1").find_child("Image_moyenne", true, false)
	_verifier(bouton != null, "F1 a ses boutons")
	if bouton != null:
		bouton.pressed.emit()
		await process_frame
		_verifier(image.choisi("finesses") == "moyenne", "le bouton de F1 règle la finesse")
