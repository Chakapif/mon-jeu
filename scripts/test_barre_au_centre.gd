extends SceneTree
## =============================================================================
## test_barre_au_centre.gd — Les sorts au centre exact, les boutons des deux côtés
## =============================================================================
##   godot --headless --path . -s res://scripts/test_barre_au_centre.gd
## Carte d'essai, dans trois fenêtres, avec chaque style d'interface, chat ouvert et fermé.
## Les deux autres cartes gardent leurs quatre boutons à droite.

const Cartes := preload("res://scripts/cartes.gd")
const FENETRES := [Vector2i(1280, 720), Vector2i(1920, 1017), Vector2i(2560, 1440)]
const CASES_MAX := 8  # ce qui tient entre les boutons dans la plus petite fenêtre

var _echecs := 0
var _hud: CanvasLayer


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	_echecs += int(not condition)


func _images(n := 4) -> void:
	for i in n:
		await process_frame


func _ouvrir(carte: String) -> void:
	var avant := current_scene
	change_scene_to_file(Cartes.CARTES[carte]["scene"])
	for i in 900:
		await process_frame
		if current_scene != null and current_scene != avant and current_scene.is_node_ready():
			break
	_hud = current_scene.get_node("Hud")
	await _images(10)


func _lancer() -> void:
	for carte: String in ["jeu", "jeanzantest"]:
		print("\n-- %s : comme avant --" % Cartes.CARTES[carte]["nom"])
		await _ouvrir(carte)
		_verifier(_hud.barre_actions_gauche == null and _hud.barre_actions.get_child_count() == 4
			and _hud.bouton_journal.get_parent() == _hud.barre_actions, "quatre boutons en bas à droite")
		for taille: Vector2i in FENETRES:
			root.size = taille
			await _images()
			print("MESURE %s, %s : sorts à %.1f px du centre, %d cases" % [Cartes.CARTES[carte]["nom"], taille, _ecart(_hud.barre_sorts), _hud.emplacements_sorts.size()])
	print("\n-- Carte d'essai --")
	await _ouvrir("essai")
	_verifier(_noms(_hud.barre_actions_gauche) == ["BoutonJournal", "BoutonSac", "BoutonProfil"]
		and _noms(_hud.barre_actions) == ["BoutonCarte", "BoutonTalents"], "à gauche %s, à droite %s" % [_noms(_hud.barre_actions_gauche), _noms(_hud.barre_actions)])
	var habillage: Node = current_scene.get_node("ThemeInterface")
	for style: Dictionary in habillage.themes:
		habillage.choisir(style["id"])
		for taille: Vector2i in FENETRES:
			root.size = taille
			await _images()
			for ouvert: bool in [false, true]:
				await _controler("%s, %s, chat %s" % [style["nom"], taille, "ouvert" if ouvert else "fermé"], ouvert)
	root.size = FENETRES[0]
	_hud._ajuster_nombre_cases(CASES_MAX)
	await _images()
	await _controler("%d sorts dans la plus petite fenêtre" % CASES_MAX, true)
	_hud.bouton_sac.pressed.emit()
	await _images()
	_verifier(_hud.panneau_ouvert == _hud.panneau_sac, "le bouton Sac ouvre toujours le sac")
	print("\n%s" % ("TOUT EST OK" if _echecs == 0 else "%d ECHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _noms(rangee: Control) -> Array:
	return [] if rangee == null else rangee.get_children().map(func(n: Node) -> String: return String(n.name))


func _ecart(barre: Control) -> float:
	return barre.get_global_rect().get_center().x - _hud.get_node("Racine").size.x / 2.0


func _controler(cas: String, chat_ouvert: bool) -> void:
	var chat := get_first_node_in_group("terminal")
	if chat_ouvert:
		chat.ouvrir()
	await _images()
	var ecarts: Array = [_hud.barre_sorts, _hud._barre_objets, _hud.barre_experience].map(_ecart)
	var bas := {"sorts": _hud.barre_sorts, "objets": _hud._barre_objets, "expérience": _hud.barre_experience,
		"gauche": _hud.barre_actions_gauche, "droite": _hud.barre_actions}
	var ecran := Rect2(Vector2.ZERO, _hud.get_node("Racine").size)
	var genes: Array = []
	for nom: String in bas:
		var place: Rect2 = bas[nom].get_global_rect()
		if not ecran.encloses(place):
			genes.append(nom + " sort de l'écran")
		for autre: String in bas:
			if autre > nom and place.intersects(bas[autre].get_global_rect()):
				genes.append("%s sur %s" % [nom, autre])
	# Tout le reste de l'écran : chat, onglets, messages, quêtes, minimap.
	for c: Control in current_scene.find_children("*", "Control", true, false) + chat.find_children("*", "Control", true, false):
		if not c.is_visible_in_tree() or _hud.barre_actions_gauche.is_ancestor_of(c) or c == _hud.barre_actions_gauche \
				or not (c is Panel or c is PanelContainer or c is BaseButton or c is ProgressBar or c is TabBar or c is LineEdit
					or c is RichTextLabel or c is Label and c.text != ""):
			continue
		if c.get_global_rect().intersects(_hud.barre_actions_gauche.get_global_rect()):
			genes.append("les boutons de gauche couvrent %s" % c.get_path())
	_verifier(ecarts.all(func(e: float) -> bool: return absf(e) < 0.01) and genes.is_empty() and chat.est_ouvert() == chat_ouvert,
		"%s : au centre exact %s, rien ne se couvre %s" % [cas, ecarts, genes.slice(0, 4)])
	if chat_ouvert:
		chat.fermer()
		await _images()
