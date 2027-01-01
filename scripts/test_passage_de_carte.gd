extends SceneTree
## =============================================================================
## test_passage_de_carte.gd — Changer de carte : un écran avant l'image figée, et la partie qui reprend seule
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_passage_de_carte.gd
## Vu dans une vraie partie, en entrant au grand siège : quatorze secondes d'image figée sans rien pour le dire, puis
## vingt secondes de pause. Une touche Entrée tapée pendant l'attente avait ouvert le chat de la nouvelle carte. Ici, on
## tape Entrée au même moment. Code 1 si échec. Sur la version d'avant (sans passage_de_carte.gd), il rougit.

const PASSAGE := "res://scripts/passage_de_carte.gd"
const Cartes := preload("res://scripts/cartes.gd")
const LONGTEMPS := 3600

var _echecs := 0
var _Passage: GDScript
var _vu_avant := false  # un écran était posé quand l'ancienne carte a quitté l'arbre
var _taper := false


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print("[OK]    " if ok else "[ECHEC] ", texte)
	_echecs += int(not ok)


func _lancer() -> void:
	root.get_node("Sauvegarde").actif = false
	if ResourceLoader.exists(PASSAGE):
		_Passage = load(PASSAGE)
		_Passage.meme_sans_ecran = true
	node_removed.connect(func(n: Node) -> void:
		if n.scene_file_path in [Cartes.CARTES["essai"]["scene"], Cartes.CARTES["grand_siege"]["scene"]]:
			_vu_avant = root.has_node("PassageDeCarte"))
	# La touche arrive pendant l'image où la nouvelle carte se pose, comme chez le joueur.
	node_added.connect(func(n: Node) -> void:
		if _taper and n.get_parent() == root and n.has_node("Player"):
			_taper = false
			_entree())
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	await _carte_prete("essai")
	for vers: String in ["grand_siege", "essai"]:
		await _changer(vers)
	await _changer_longtemps()
	await _changer_sans_le_joueur()
	_verifier(_reste_propre(), "aucun écran ne reste")
	print("=== PASSAGE DE CARTE : %s ===" % ("OK" if _echecs == 0 else "%d ÉCHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _entree() -> void:
	for enfoncee: bool in [true, false]:
		var touche := InputEventKey.new()
		touche.keycode = KEY_ENTER
		touche.physical_keycode = KEY_ENTER
		touche.pressed = enfoncee
		Input.parse_input_event(touche)


func _carte_prete(nom: String) -> bool:
	for i in LONGTEMPS:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == Cartes.CARTES[nom]["scene"] and current_scene.is_node_ready() \
				and not root.has_node("PassageDeCarte"):
			return true
	return false


func _chat() -> Node:
	for n in root.get_children():
		if n.get_script() != null and (n.get_script() as Script).resource_path == "res://scripts/terminal_test.gd":
			return n
	return null


func _changer(vers: String) -> void:
	_vu_avant = false
	_taper = true
	Cartes.aller(self, Cartes.CARTES[vers]["scene"])
	var prete := await _carte_prete(vers)
	for i in 30:
		await process_frame
	_verifier(prete, "%s : la carte s'ouvre" % vers)
	_verifier(_vu_avant, "%s : un écran couvre le jeu avant que l'image se fige" % vers)
	_verifier(_chat() != null, "%s : le chat existe, l'essai veut dire quelque chose" % vers)
	_verifier(_chat() == null or not _chat().est_ouvert(), "%s : Entrée tapée pendant le chargement n'ouvre pas le chat" % vers)
	_verifier(not paused, "%s : la partie reprend toute seule" % vers)
	if _chat() != null and not _chat().est_ouvert():
		_entree()
		await process_frame
		await process_frame
		_verifier(_chat().est_ouvert() and paused, "%s : après le chargement, Entrée ouvre le chat comme avant" % vers)
		_chat().fermer()
	elif _chat() != null:
		_chat().fermer()
	paused = false


# Un premier lancement : l'écran de chargement de la carte dure bien plus d'images que la patience du passage.
func _changer_longtemps() -> void:
	if _Passage == null:
		_verifier(false, "long chargement : rien ne retient les touches")
		return
	var faux := CanvasLayer.new()
	faux.add_to_group("prechauffage")
	Cartes.aller(self, Cartes.CARTES["grand_siege"]["scene"])
	while current_scene == null or current_scene.scene_file_path != Cartes.CARTES["grand_siege"]["scene"]:
		await process_frame
	current_scene.add_child(faux)
	for i in _Passage.SANS_CARTE + 100:
		await process_frame
	_entree()
	await process_frame
	await process_frame
	_verifier(root.has_node("PassageDeCarte"), "long chargement : l'écran tient plus de %d images" % _Passage.SANS_CARTE)
	_verifier(not _chat().est_ouvert() and not paused, "long chargement : Entrée n'ouvre toujours pas le chat")
	faux.queue_free()
	_verifier(await _carte_prete("grand_siege"), "long chargement : puis le jeu est rendu")


# Parti dans une autre fenêtre : la partie attend en pause, l'écran le dit, et reprend à son retour.
func _changer_sans_le_joueur() -> void:
	if _Passage == null:
		_verifier(false, "joueur parti : rien ne l'attend")
		return
	var la := [false]
	var avant: Callable = _Passage.joueur_la
	_Passage.joueur_la = func(_fenetre: Window) -> bool: return la[0]
	Cartes.aller(self, Cartes.CARTES["essai"]["scene"])
	var dit := ""
	for i in LONGTEMPS:
		await process_frame
		var ecran := root.get_node_or_null("PassageDeCarte")
		if paused and ecran != null and ecran._texte.text == ecran.Mots.dire("attend"):
			dit = ecran._texte.text
			break
	var lignes := []
	var ecouter := func(a: Variant, b: Variant = "", c: Variant = "") -> void: lignes.append("%s %s %s" % [a, b, c])
	root.get_node("Debug").ligne_notee.connect(ecouter)
	Cartes.aller(self, Cartes.CARTES["grand_siege"]["scene"])
	for i in 5:
		await process_frame
	root.get_node("Debug").ligne_notee.disconnect(ecouter)
	_verifier(lignes.any(func(l: String) -> bool: return "grand_siege demandée, ignorée" in l), "un deuxième changement demandé pendant l'écran est ignoré, et le journal le dit")
	_verifier(dit != "", "joueur parti : le jeu attend en pause et le dit (« %s »)" % dit.get_slice("\n", 0))
	for i in 120:
		await process_frame
	_verifier(paused, "joueur parti : il attend tant qu'il n'est pas revenu")
	la[0] = true
	var prete := await _carte_prete("essai")
	_verifier(prete and not paused, "joueur revenu : la partie reprend tout de suite")
	_Passage.joueur_la = avant


func _reste_propre() -> bool:
	return not root.has_node("PassageDeCarte")
