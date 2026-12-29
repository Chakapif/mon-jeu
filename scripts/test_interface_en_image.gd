extends SceneTree
## =============================================================================
## test_interface_en_image.gd — L'interface ne se redessine que quand elle change
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_interface_en_image.gd
## Les couleurs, point par point, se comparent avec un écran : films/interface-mesure-photos.gd,
## dans les outils de tournage.

const Cartes := preload("res://scripts/cartes.gd")
const TestThemes := preload("res://scripts/test_themes_interface.gd")

var _echecs := 0
var _hud: CanvasLayer
var _garde: CanvasLayer
var _dessins := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== L'interface gardée en image ===")
	root.size = Vector2i(1280, 720)
	root.get_node("Sauvegarde").actif = false
	for carte: String in TestThemes.sans_le_style():
		await _ouvrir(carte)
		_verifier(_garde == null, "%s : interface d'origine, dessinée en direct" % carte)
	await _ouvrir("essai")
	_verifier(_garde != null and _garde.en_image() and _hud.custom_viewport != root, "carte d'essai : l'interface est en image")
	if _garde != null:
		current_scene.get_node("Player/StatsVitales").invincible = true
		await _au_repos()
		await _un_changement()
		await _une_recharge()
		await _une_fenetre()
		await _la_taille()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _ouvrir(carte: String) -> void:
	Catalogue.choisir_reglages(Cartes.CARTES[carte]["reglages"])
	change_scene_to_file(Cartes.CARTES[carte]["scene"])
	await _images(90)
	_hud = current_scene.get_node("Hud")
	_garde = current_scene.get_node_or_null("InterfaceEnImage")


func _au_repos() -> void:
	for element: CanvasItem in _hud.find_children("*", "CanvasItem", true, false):
		element.draw.connect(func() -> void: _dessins += 1)
	await _images(60)
	_dessins = 0
	var avant: int = _garde.refaites
	await _images(120)
	_verifier(_garde.refaites - avant <= 24, "au repos : %d images refaites en 2 s, au plus 24" % (_garde.refaites - avant))
	_verifier(_dessins == 0, "au repos : aucun élément du HUD ne se redessine (%d)" % _dessins)
	var vue: Control = current_scene.get_node("Minimap/ZoneMinimap/Cadre/Bord/Vue")
	var minicarte := [0]
	vue.draw.connect(func() -> void: minicarte[0] += 1)
	await _images(120)
	_verifier(minicarte[0] in range(19, 22), "la minicarte se redessine 10 fois par seconde : %d en 2 s" % minicarte[0])


func _un_changement() -> void:
	await _images(3)
	var avant: int = _garde.refaites
	_hud.etiquette_pv.text = "1 / 100"
	await _images(3)
	_verifier(_garde.refaites > avant, "la vie change : l'image suit dans les trois images")
	var ajout := Label.new()
	ajout.text = "nouveau"
	_hud.get_node("Racine").add_child(ajout)
	await _images(8)
	avant = _garde.refaites
	ajout.text = "changé"
	await _images(3)
	_verifier(_garde.refaites > avant, "un élément ajouté en cours de partie est suivi aussi")
	ajout.free()


func _une_recharge() -> void:
	var case: Control = _hud.emplacements_sorts[0]
	_verifier(not case.sort_actuel.is_empty(), "la première case a un sort")
	var textes := [0]
	case.etiquette_info.draw.connect(func() -> void: textes[0] += 1)
	var voile: Range = case.voile
	var duree := 5.0
	var avant: int = _garde.refaites
	var valeurs := {}
	for i in 60:
		_hud.definir_recharge(0, duree - i / 60.0)
		await process_frame
		valeurs[voile.value] = true
	_verifier(valeurs.size() == 60, "recharge : le voile avance à chaque image (%d sur 60)" % valeurs.size())
	_verifier(_garde.refaites - avant in range(25, 36), "recharge : l'image suit 30 fois par seconde (%d)" % (_garde.refaites - avant))
	_verifier(textes[0] <= 1, "recharge : le coût du sort n'est pas réécrit (%d)" % textes[0])
	_hud.definir_recharge(0, 0.0)
	_verifier(not voile.visible, "recharge finie : plus de voile")


func _une_fenetre() -> void:
	var lignes: Array[String] = []
	var ecouter := func(ligne: String) -> void: lignes.append(ligne)
	root.get_node("Debug").ligne_notee.connect(ecouter)
	for bouton: Button in [_hud.bouton_sac, _hud.bouton_profil, _hud.bouton_journal]:
		await _cliquer(bouton)
		_verifier(_hud.panneau_ouvert != null and not _garde.en_image() and _hud.custom_viewport == root,
			"%s : ouverte d'un clic, elle se dessine en direct" % bouton.name)
		await _cliquer(bouton)
		_verifier(_hud.panneau_ouvert == null and _garde.en_image() and _hud.custom_viewport != root,
			"%s : refermée, retour en image" % bouton.name)
	root.get_node("Debug").ligne_notee.disconnect(ecouter)
	var directes := lignes.filter(func(l: String) -> bool: return "dessinée en direct" in l).size()
	var gardees := lignes.filter(func(l: String) -> bool: return "gardée en image" in l).size()
	_verifier(directes == 3 and gardees == 3, "journal de partie : une ligne à chaque passage (%d et %d, pour 3 fenêtres)" % [directes, gardees])


func _la_taille() -> void:
	for taille in [Vector2i(1920, 1080), Vector2i(960, 720), Vector2i(1280, 720)]:
		root.size = taille
		await _images(5)
		var atelier: SubViewport = _hud.custom_viewport
		_verifier(atelier.size == taille
			and atelier.global_canvas_transform.is_equal_approx(root.get_final_transform()),
			"fenêtre de %s : image de %s, à la même échelle" % [taille, atelier.size])


func _cliquer(bouton: Button) -> void:
	for enfonce in [true, false]:
		var clic := InputEventMouseButton.new()
		clic.button_index = MOUSE_BUTTON_LEFT
		clic.pressed = enfonce
		clic.position = bouton.get_global_rect().get_center()
		clic.global_position = clic.position
		root.push_input(clic, true)
		await _images(2)


func _images(nombre: int) -> void:
	for i in nombre:
		await process_frame


func _verifier(bien: bool, quoi: String) -> void:
	print("[%s] %s" % ["OK" if bien else "ECHEC", quoi])
	_echecs += 0 if bien else 1
