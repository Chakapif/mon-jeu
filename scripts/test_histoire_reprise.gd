extends SceneTree
## =============================================================================
## test_histoire_reprise.gd — Un mort, un autre fait son métier (« reprend »)
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_histoire_reprise.gd
## Sur la carte d'essai : Gaspard mort, Isaure vend ses potions ; Roland mort, Thibault
## entraîne. Le clic passe par dialogue.gd, comme en jeu.

const Cartes := preload("res://scripts/cartes.gd")

var _nb := 0
var _echecs := 0
var _scene: Node
var _notes: Array[String] = []


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, intitule: String) -> void:
	_nb += 1
	if not condition:
		_echecs += 1
	print(("[OK]    " if condition else "[ECHEC] ") + intitule)


func _lancer() -> void:
	print("=== Reprendre le métier d'un mort ===")
	root.size = Vector2i(1280, 720)
	Catalogue.choisir_reglages("essai")
	root.get_node("Debug").ligne_notee.connect(func(t: String) -> void: _notes.append(t))
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.is_node_ready() and i > 10:
			break
	_scene = current_scene
	_scene.get_node("BulleEnnemis").process_mode = Node.PROCESS_MODE_DISABLED
	var memoire = root.get_node("Joueur").histoire
	await _tester_vivant()
	memoire.noter("mort:gaspard", true)
	memoire.noter("mort:roland", true)
	await _images(5)
	await _tester_isaure()
	await _tester_thibault()
	memoire.ressusciter("gaspard")
	memoire.ressusciter("roland")
	print("\nBilan : %d / %d tests réussis" % [_nb - _echecs, _nb])
	quit(1 if _echecs > 0 else 0)


func _images(n: int) -> void:
	for i in n:
		await physics_frame
	await process_frame


func _pnj(id_pnj: String) -> Node3D:
	for noeud: Node in _scene.find_children("*", "", true, false):
		if noeud is Node3D and "id_pnj" in noeud and noeud.id_pnj == id_pnj:
			return noeud
	return null


## Le héros à côté de [param pnj], puis le clic droit qui lui parle (dialogue.gd).
func _parler(pnj: Node3D) -> void:
	var corps: CharacterBody3D = _scene.get_node("Player")
	corps.global_position = pnj.global_position + Vector3(1.5, 0.0, 0.0)
	corps.velocity = Vector3.ZERO
	await _images(3)
	_scene.get_node("Dialogue")._ouvrir(pnj)
	await _images(2)


func _boutique() -> Node:
	return _scene.get_node("Boutique")


func _tester_vivant() -> void:
	print("\n-- Gaspard vivant --")
	var isaure := _pnj("pnj_marchande_armes")
	_verifier(isaure != null and _pnj("pnj_marchand") != null, "Isaure et Gaspard sont sur la carte")
	if isaure == null:
		return
	await _parler(isaure)
	_verifier(_boutique().est_ouvert() and _boutique()._pnj == isaure and not _scene.get_node("Dialogue").panneau.visible,
		"Isaure ouvre son étal, sans rien dire")
	_boutique().fermer()


func _tester_isaure() -> void:
	print("\n-- Gaspard mort : Isaure vend ses potions --")
	var isaure := _pnj("pnj_marchande_armes")
	var gaspard := _pnj("pnj_marchand")
	_verifier(gaspard != null and not gaspard.visible, "Gaspard a disparu de sa place")
	if isaure == null or gaspard == null:
		return
	var dialogue: Node = _scene.get_node("Dialogue")
	_notes.clear()
	await _parler(isaure)
	_verifier(dialogue.panneau.visible and dialogue.texte.text == "Gaspard n'est plus là. Ses potions sont chez moi.",
		"Isaure le dit : « %s »" % dialogue.texte.text)
	_verifier(dialogue.bouton_accepter.visible and dialogue.bouton_refuser.visible
		and "Gaspard" in dialogue.bouton_refuser.text, "deux étals : %s, %s" % [dialogue.bouton_accepter.text, dialogue.bouton_refuser.text])
	_verifier(_notes.any(func(t: String) -> bool: return t.begins_with("[fenetre] ouverte : conversation") and "reprend" in t),
		"au journal, avec ce qu'elle reprend")
	dialogue._sur_refuser()
	await _images(10)
	_verifier(_boutique().est_ouvert() and _boutique()._pnj == gaspard, "le second ouvre l'étal de Gaspard, et il reste ouvert")
	_verifier("Gaspard" in _boutique().titre.text, "son étal à lui : %s" % _boutique().titre.text)
	_verifier(_notes.any(func(t: String) -> bool: return t.begins_with("[histoire] métier repris")), "au journal")
	_boutique().fermer()
	await _parler(isaure)
	dialogue._sur_accepter()
	await _images(5)
	_verifier(_boutique().est_ouvert() and _boutique()._pnj == isaure, "le premier ouvre l'étal d'Isaure")
	_boutique().fermer()


func _tester_thibault() -> void:
	print("\n-- Roland mort : Thibault entraîne --")
	var thibault := _pnj("pnj_marchand_armures")
	var roland := _pnj("pnj_maitre_d_armes")
	if thibault == null or roland == null:
		_verifier(false, "Thibault et Roland sont sur la carte")
		return
	var dialogue: Node = _scene.get_node("Dialogue")
	await _parler(thibault)
	_verifier(dialogue.panneau.visible and "Roland" in dialogue.texte.text and "Roland" in dialogue.bouton_refuser.text,
		"Thibault le dit, et propose l'entraînement de Roland")
	dialogue._sur_refuser()
	await _images(10)
	var hud: Node = _scene.get_node("Hud")
	_verifier(hud.panneau_ouvert != null and hud.panneau_ouvert == hud.panneau_talents
		and hud.panneau_talents._maitre == roland, "les talents s'ouvrent, chez Roland, et restent ouverts")
	hud._fermer_tous_les_panneaux()
