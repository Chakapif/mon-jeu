extends SceneTree
## =============================================================================
## test_reparation_du_chateau.gd — Payer Gaspard pour réparer le château
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_reparation_du_chateau.gd
## Après « -- --images=DOSSIER », avec un vrai rendu : la fenêtre de Gaspard.

const Assaut := preload("res://scripts/assaut.gd")
const Butin := preload("res://scripts/butin.gd")
const Cartes := preload("res://scripts/cartes.gd")
const Reparation := preload("res://scripts/reparation_du_chateau.gd")
const UN_OR := 10000

var _echecs := 0
var _joueur: Node
var _boutique: CanvasLayer
var _images_dans := ""


func _initialize() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--images="):
			_images_dans = argument.trim_prefix("--images=")
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _lancer() -> void:
	_joueur = root.get_node("Joueur")
	root.size = Vector2i(1280, 720)
	_le_prix()
	_ce_qui_est_garde()
	await _sur_les_autres_cartes()
	await _chez_gaspard()
	await _la_souris()
	print("\n%s" % ("TOUT EST BON" if _echecs == 0 else "%d ÉCHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _images(nombre: int) -> void:
	for i in nombre:
		await physics_frame
		await process_frame


# --- Les règles, sans carte ----------------------------------------------------------

func _un_chateau(vie: float) -> Assaut:
	var assaut := Assaut.new()
	assaut.vie = vie
	return assaut


func _le_prix() -> void:
	print("\n-- Le prix --")
	var bourse := Inventaire.new()
	var assaut := _un_chateau(0.2)
	bourse.pieces = UN_OR - 1
	_verifier(Reparation.payer(assaut, bourse, false) != "" and bourse.pieces == UN_OR - 1 and assaut.vie == 0.2, "un cuivre de moins que le prix : refusé, rien n'est pris")
	bourse.pieces = 10 * UN_OR
	_verifier(Reparation.payer(assaut, bourse, true) != "" and bourse.pieces == 10 * UN_OR and assaut.vie == 0.2, "pendant une vague : refusé, rien n'est pris")
	var suite := []
	while Reparation.payer(assaut, bourse, false) == "":
		suite.append([roundi(assaut.vie * 100.0), bourse.pieces / UN_OR])
	_verifier(suite == [[45, 9], [70, 7], [95, 3]], "25 %% de sa vie pour 1 or, puis 2, puis 4 : %s" % [suite])
	_verifier(Reparation.prix(assaut) == 8 * UN_OR and assaut.vie < 1.0, "le quatrième en vaudrait 8 : il en reste 3")
	var prix := []
	for vague in 4:
		assaut.reussir()
		prix.append(Reparation.prix(assaut) / UN_OR)
	_verifier(prix == [4, 2, 1, 1], "chaque vague repoussée : un cran de moins, jamais sous 1 or %s" % [prix])
	_verifier(assaut.vie == 1.0 and Reparation.payer(assaut, bourse, false) != "" and bourse.pieces == 3 * UN_OR, "château entier : refusé, rien n'est pris")
	assaut = _un_chateau(0.5)
	assaut.reussir()
	_verifier(is_equal_approx(assaut.vie, 0.65), "sans payer, il regagne toujours 15 % après une vague")


func _ce_qui_est_garde() -> void:
	print("\n-- Gardé avec la partie --")
	var bourse := Inventaire.new()
	bourse.pieces = 3 * UN_OR
	var assaut := _un_chateau(0.1)
	Reparation.payer(assaut, bourse, false)
	Reparation.payer(assaut, bourse, false)
	var relu := Assaut.new()
	relu.charger_dictionnaire(JSON.parse_string(JSON.stringify(assaut.vers_dictionnaire())))
	_verifier(Reparation.prix(relu) == 4 * UN_OR and is_equal_approx(relu.vie, 0.6), "partie rouverte : même prix, même château")
	relu.nouvelle_partie()
	relu.vie = 0.5
	_verifier(Reparation.prix(relu) == UN_OR, "partie neuve : 1 or de nouveau")
	var lus := []
	for abime in [{}, {"reparations": -3}, {"reparations": "deux"}, {"reparations": 1e300}]:
		relu.charger_dictionnaire(abime)
		lus.append(Reparation.prix(relu) >= UN_OR)
	_verifier(lus == [true, true, true, true], "une partie d'avant ou abîmée : un prix qui se lit")


# --- Dans le jeu ---------------------------------------------------------------------

func _aller(carte: String) -> void:
	change_scene_to_file(Cartes.ACCUEIL)
	await _images(10)
	var scene: String = Cartes.CARTES[carte]["scene"]
	change_scene_to_file(scene)
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == scene:
			break
	await _images(20)
	for ennemi in get_nodes_in_group("ennemis"):
		ennemi.process_mode = Node.PROCESS_MODE_DISABLED
	get_first_node_in_group("vagues").set_physics_process(false)
	_boutique = current_scene.get_node("Boutique")


# Le château à [param vie], [param pieces] dans la bourse, et Gaspard ouvre.
func _ouvrir(vie: float, pieces: int, reparations := 0) -> void:
	_boutique.fermer()
	_joueur.assaut.vie = vie
	_joueur.assaut.reparations = reparations
	_joueur.inventaire.pieces = pieces
	var gaspard: Node3D = current_scene.get_node("Pnjs/Gaspard")
	var corps: CharacterBody3D = current_scene.get_node("Player")
	corps.global_position = gaspard.global_position + Vector3(1.5, 0.2, 0.0)
	corps.velocity = Vector3.ZERO
	_boutique.ouvrir(gaspard)
	await _images(3)


# Celui qui se voit : null s'il n'y en a pas.
func _bouton() -> Button:
	for bouton: Button in _boutique.panneau.find_children("*", "Button", true, false):
		if bouton.is_visible_in_tree() and bouton.text.contains("château"):
			return bouton
	return null


func _dit() -> String:
	return "aucun bouton" if _bouton() == null else _bouton().text


func _sur_les_autres_cartes() -> void:
	print("\n-- Ailleurs --")
	await _aller("essai")
	await _ouvrir(0.5, 5 * UN_OR)
	_verifier(_boutique.est_ouvert() and _bouton() == null, "carte d'essai : Gaspard ne répare rien")


func _chez_gaspard() -> void:
	print("\n-- Le bouton --")
	await _aller("jeanzantest")
	for cas in [
		[0.6, 2 * UN_OR, 0, "Réparer le château : 60 % à 85 %, 1 or", false],
		[0.9, 2 * UN_OR, 1, "Réparer le château : 90 % à 100 %, 2 or", false],
		[0.998, UN_OR, 0, "Réparer le château : 99 % à 100 %, 1 or", false],
		[0.6, UN_OR + 6000, 1, "Réparer le château : 60 % à 85 %, 2 or. Il te manque 40 argent", true],
		[1.0, 5 * UN_OR, 0, "Réparer le château : il est entier", true],
	]:
		await _ouvrir(cas[0], cas[1], cas[2])
		_verifier(_dit() == cas[3] and _bouton().disabled == cas[4], "« %s »%s" % [_dit(), ", éteint" if cas[4] else ""])
	var panneau: Rect2 = _boutique.panneau.get_global_rect()
	await _ouvrir(0.6, UN_OR + 6000, 3)
	_verifier(_boutique.panneau.get_global_rect() == panneau and panneau.encloses(_bouton().get_global_rect()), "le texte le plus long tient dans la fenêtre, qui ne bouge pas")
	await _photo("reparer_le_chateau_trop_cher")

	await _ouvrir(0.6, 5 * UN_OR)
	await _photo("reparer_le_chateau")
	var vagues := get_first_node_in_group("vagues")
	vagues.numero = 3
	await _images(2)
	_verifier(_dit() == "Réparer le château : 60 % à 85 %, 1 or. Pas pendant une vague" and _bouton().disabled, "une vague part, boutique ouverte : « %s »" % _dit())
	vagues.numero = 0
	await _images(2)
	_verifier(not _bouton().disabled, "elle est repoussée : il se rallume")


func _la_souris() -> void:
	print("\n-- La souris --")
	await _ouvrir(0.5, 5 * UN_OR)
	var ou := _bouton().get_global_rect().get_center()
	await _cliquer(ou)
	await _cliquer(ou, true)
	_verifier(_joueur.inventaire.pieces == 4 * UN_OR and is_equal_approx(_joueur.assaut.vie, 0.75), "un double clic ne paie qu'une fois : %s, château à %d %%" % [
		Butin.texte_monnaie(_joueur.inventaire.pieces), roundi(_joueur.assaut.vie * 100.0)])
	_verifier(_boutique.message.text == "Château réparé : 75 %" and _dit() == "Réparer le château : 75 % à 100 %, 2 or", "« %s », puis « %s »" % [_boutique.message.text, _dit()])
	await _cliquer(ou)
	_verifier(_joueur.inventaire.pieces == 2 * UN_OR and _joueur.assaut.vie == 1.0 and _bouton().disabled, "un second clic : %s, « %s »" % [Butin.texte_monnaie(_joueur.inventaire.pieces), _dit()])
	await _cliquer(ou)
	_verifier(_joueur.inventaire.pieces == 2 * UN_OR, "château entier : un clic ne prend rien")


func _cliquer(ou: Vector2, double := false) -> void:
	var mouvement := InputEventMouseMotion.new()
	mouvement.position = ou
	root.push_input(mouvement, true)
	await _images(1)
	for enfonce in [true, false]:
		var clic := InputEventMouseButton.new()
		clic.button_index = MOUSE_BUTTON_LEFT
		clic.position = ou
		clic.pressed = enfonce
		clic.double_click = double and enfonce
		root.push_input(clic, true)
		await process_frame
	await _images(2)


func _photo(nom: String) -> void:
	if _images_dans == "":
		return
	while get_first_node_in_group("prechauffage") != null:  # l'écran « Chargement… »
		await process_frame
	await _images(5)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [_images_dans, nom])
