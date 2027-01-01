extends SceneTree
## =============================================================================
## test_mesure_fluidite.gd — La mesure à bouton : ce qu'elle dit, et ce qu'elle refuse de dire
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_mesure_fluidite.gd
## La promenade entière se joue avec un écran, hors des tests (outils/fluidite).

const Mesure := preload("res://scripts/mesure/mesure_fluidite.gd")
const Commandes := preload("res://scripts/commandes_terminal.gd")
const CARTE := "res://scenes/essai.tscn"

var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print(("[OK]    " if ok else "[ECHEC] ") + texte)
	_echecs += int(not ok)


func _lancer() -> void:
	print("=== Mesurer la fluidité ===")
	var r := {"duree_s": 60, "arrets": 2, "fige_ms": 1500, "ips": 31.0, "neuves": 1, "neuves_ms": 900, "pleines": 0,
		"avant_ms": [1000, 1100, 5000, 900], "apres_ms": [300, 350, 320, 310], "temoin": 0.07, "temoin_pire": 0.08}
	var dit := " ".join(Mesure.phrases(r))
	_verifier("1.10 s comme avant, 0.32 s avec" in dit and "4 essais" in dit, "l'épreuve compare, par la valeur du milieu")
	_verifier(not "ralenti" in dit and not "ne se compare" in dit, "réserve vide et PC régulier : aucune réserve à faire")
	r["pleines"] = 548
	_verifier("ne se compare donc pas" in " ".join(Mesure.phrases(r)), "des matières déjà prêtes : elle dit que la promenade ne se compare pas")
	r["temoin_pire"] = 0.3
	_verifier("pas sûrs" in " ".join(Mesure.phrases(r)), "PC ralenti : elle le dit")
	r["apres_ms"] = []
	dit = " ".join(Mesure.phrases(r))
	_verifier("Pas de comparaison" in dit and not "avec la réparation" in dit, "sans épreuve, aucun gain n'est annoncé")
	var duree: float = Mesure.LIEUX.size() * Mesure.REGARDS * Mesure.REGARD_S
	_verifier(duree < Mesure.PROMENADE_S and Mesure.PROMENADE_S <= 105.0, "deux minutes au plus (%d s sans arrêt, %d s au pire avant l'épreuve)" % [roundi(duree), roundi(Mesure.PROMENADE_S)])
	root.get_node("Sauvegarde").actif = false
	Catalogue.choisir_reglages("essai")
	change_scene_to_file(CARTE)
	while current_scene == null or current_scene.scene_file_path != CARTE or not current_scene.is_node_ready():
		await process_frame
	for i in 30:
		await process_frame
	_verifier(Commandes.existe("mesure") and "fenêtre" in Commandes.executer("/mesure") and not root.has_node("QuestionMesure"), "sans fenêtre, le bouton répond pourquoi il refuse")
	var heros := get_first_node_in_group("joueur") as Node3D
	var ou := heros.global_position
	var du_jeu := root.get_camera_3d()
	var mesure: Node = Mesure.new()
	root.add_child(mesure)
	for i in 40:
		await process_frame
	_verifier(paused and root.get_camera_3d() == mesure._camera, "pendant la promenade, le jeu est en pause et la caméra à part")
	var echap := InputEventKey.new()
	echap.keycode = KEY_ESCAPE
	echap.pressed = true
	Input.parse_input_event(echap)
	for i in 5:
		await process_frame
	_verifier(not paused and root.get_camera_3d() == du_jeu and not root.has_node(Mesure.NOM), "Échap : la vue et le jeu reviennent")
	_verifier(heros.global_position.distance_to(ou) < 0.5 and not current_scene.get_node("MenuPause").est_ouvert(), "le héros n'a pas bougé, et le menu ne s'est pas ouvert")
	print("\n=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)
