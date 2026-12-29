extends SceneTree
## =============================================================================
## test_vie_de_cethiel.gd — Cethiel a sa vraie vie dès que son portail s'annonce
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_vie_de_cethiel.gd
## On peut la frapper à sa sortie du portail et pendant son rugissement. Sa vie n'était
## réglée qu'après : un seul coup la tuait. Vérifié sur la carte d'essai et Jeanzantest.

const Cartes := preload("res://scripts/cartes.gd")

var _nb := 0
var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	_nb += 1
	print("[OK] " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _lancer() -> void:
	print("=== La vie de Cethiel à son arrivée ===")
	for carte: String in ["essai", "jeanzantest"]:
		await _arriver(carte)
	print("=== %d vérifications, %d échec(s) ===" % [_nb, _echecs])
	quit(1 if _echecs > 0 else 0)


func _arriver(carte: String) -> void:
	change_scene_to_file(Cartes.ACCUEIL)
	for i in 10:
		await physics_frame
	var chemin: String = Cartes.CARTES[carte]["scene"]
	change_scene_to_file(chemin)
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == chemin:
			break
	for i in 30:
		await physics_frame
	var ev := get_first_node_in_group("evenement_manche")
	var noeud: Node3D = ev._acteur("boss")
	var boss: Node3D = ev._corps(noeud)
	var brute: int = boss.pv_max
	# Son entrée, comme dans l'évènement : la scène du portail, sans l'attendre.
	var lieu := boss.global_position
	ev._scene = {"boss": lieu, "normale": Vector3.BACK, "portail": lieu + Vector3.FORWARD * 8.0}
	ev._sortir_du_portail(noeud, false)
	_verifier(boss.has_meta("vie_reglee") and boss.pv_max > brute * 3,
		"%s : %d points de vie dès l'annonce du portail (%d dans sa fiche)" % [carte, boss.pv_max, brute])
	boss.subir_degats(brute * 2)
	_verifier(boss.est_vivant(), "%s : un coup de %d ne la tue pas, il lui en reste %d" % [carte, brute * 2, boss.personnage.obtenir_pv()])
