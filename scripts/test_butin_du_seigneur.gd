extends SceneTree
## =============================================================================
## test_butin_du_seigneur.gd — Le seigneur draugr tombe au siège : un joueur prend son butin
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_butin_du_seigneur.gd
## La vraie carte du grand siège, au moment où il entre (« porte », nuit.json) : tué d'un coup
## énorme dans la cour, son corps porte ce que dit butin.json, l'invite se lit, et la vraie touche
## F met l'objet dans le sac. Fabriqué : la nuit est avancée, et le héros est posé près de lui.
## Les autres boss : test_butin_des_boss.gd. Code 1 si échec.

const Cartes := preload("res://scripts/cartes.gd")
const Navigation := preload("res://scripts/navigation_ennemis.gd")
const GainsFixes := preload("res://scripts/gains_fixes.gd")
const SOURCE := "ennemi:seigneur_draugr"
const COUR := Vector3(0.0, 7.1, 55.0)  # devant la grande salle

var _echecs := 0
var _nuit: Node3D
var _heros: CharacterBody3D


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print(("[OK]    " if ok else "[ECHEC] ") + texte)
	_echecs += int(not ok)


func _images(nombre: int) -> void:
	for i in nombre:
		await physics_frame
		root.get_node("Joueur").personnage.restaurer_tout()


func _lancer() -> void:
	print("=== Le butin du seigneur draugr ===")
	root.get_node("Sauvegarde").actif = false
	Catalogue.choisir_reglages("essai+mondes/grand_siege")
	var scene: String = Cartes.CARTES["grand_siege"]["scene"]
	change_scene_to_file(scene)
	for i in 60 * 90:
		await physics_frame
		if current_scene != null and current_scene.scene_file_path == scene and current_scene.is_node_ready():
			break
	await _images(60)
	_heros = current_scene.get_node("Player")
	_nuit = current_scene.nuit
	for i in 60 * 120:
		await _images(1)
		if Navigation.pour(_nuit).est_prete():
			break
	_nuit.aller_au_moment(PackedStringArray(["porte"]))
	var seigneur: CharacterBody3D = null
	for i in 60 * 60:
		await _images(1)
		seigneur = _nuit.suite.seigneur
		if is_instance_valid(seigneur) and seigneur.is_inside_tree():
			break
	_verifier(is_instance_valid(seigneur), "le seigneur des morts entre")
	if is_instance_valid(seigneur):
		await _le_prendre(seigneur)
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _le_prendre(seigneur: CharacterBody3D) -> void:
	var joueur := root.get_node("Joueur")
	_heros.get_node("CombatJoueur").intouchable = true
	seigneur.global_position = COUR
	seigneur.reset_physics_interpolation()
	await _images(30)
	seigneur.subir_degats(100000000)
	await _images(60)
	_verifier(not seigneur.est_vivant(), "il est mort")
	_verifier(seigneur.butin.get("gain", "") == SOURCE + "#0", "son corps porte son butin (%s)" % [seigneur.butin])
	if seigneur.butin.is_empty():
		return
	_heros.global_position = seigneur.global_position + Vector3(0.0, 0.3, 2.5)
	_heros.velocity = Vector3.ZERO
	await _images(45)
	var invite := seigneur.get_node_or_null("SigneButin/Invite") as Label3D
	_verifier(invite != null and invite.is_visible_in_tree() and "ouiller" in invite.text, "l'invite se lit")
	var objet: String = seigneur.butin["cle"]
	var avant: int = joueur.inventaire.compter(objet)
	for appuyee: bool in [true, false]:
		var touche := InputEventKey.new()
		touche.physical_keycode = KEY_F
		touche.pressed = appuyee
		Input.parse_input_event(touche)
		await process_frame
		await process_frame
	await _images(20)
	_verifier(joueur.inventaire.compter(objet) == avant + 1, "%s est dans le sac" % objet)
	_verifier(GainsFixes.deja(joueur, SOURCE), "tout est ramassé, une fois pour toutes")
