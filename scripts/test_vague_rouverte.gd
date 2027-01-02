extends SceneTree
## =============================================================================
## test_vague_rouverte.gd — La partie rouverte pendant les signes de la vague (quête 2)
## =============================================================================
##   godot --headless --path . -s res://scripts/test_vague_rouverte.gd
## La vague (vague_seule.gd) relit la partie deux images après l'ouverture, le temps que le
## sol ait sa collision ; la porte (histoire/acte1a/porte.gd) demande ce qu'elle vise dès la
## première. Trop tôt, elle ne vise rien ; ensuite, elle vise comme avant. Code 1 si échec.

const Horloge := preload("res://scripts/horloge_du_monde.gd")
const VagueSeule := preload("res://scripts/vague_seule.gd")
const Porte := preload("res://scripts/histoire/acte1a/porte.gd")

var _echecs := 0
var _oreille := Oreille.new()


class Oreille extends Logger:
	var erreurs: Array[String] = []

	func _log_error(_fonction: String, fichier: String, ligne: int, code: String, raison: String,
			_prevenir: bool, type: int, _piles: Array[ScriptBacktrace]) -> void:
		if type == ERROR_TYPE_SCRIPT:
			erreurs.append("%s:%d %s %s" % [fichier, ligne, code, raison])


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _lancer() -> void:
	OS.add_logger(_oreille)
	Catalogue.choisir_reglages("essai")
	root.get_node("Sauvegarde").actif = false
	var carte := Node3D.new()
	root.add_child(carte)
	var sol := StaticBody3D.new()
	var forme := CollisionShape3D.new()
	forme.shape = WorldBoundaryShape3D.new()
	sol.add_child(forme)
	carte.add_child(sol)
	var heros: Node3D = load("res://scenes/player.tscn").instantiate()
	heros.name = "Player"
	carte.add_child(heros)
	var horloge := Horloge.new()
	carte.add_child(horloge)
	var evenement: Dictionary = horloge.memoire["evenements"]["vagues"]
	evenement["etat"] = Horloge.SIGNES
	evenement["garde"].merge({"cote": 0, "coups": 0, "frappe_s": 0.0, "numero": 1, "intention": "porte",
		"commencee": false, "repart": false, "fiches": []}, true)
	var vagues: Node3D = load("res://scripts/vagues.gd").new()
	carte.add_child(vagues)
	var seule := VagueSeule.new(vagues)
	vagues.add_child(seule)
	var porte := Porte.new()
	carte.add_child(porte)
	porte.set_process(false)  # pas d'histoire ici : on ne lui demande que visee()

	_verifier(horloge.en_cours() == "vagues", "la partie est rouverte pendant les signes")
	var visee: Dictionary = porte.visee()
	_verifier(visee.is_empty() and _oreille.erreurs.is_empty(),
		"à la première image, la vague ne vise encore rien, sans erreur %s" % [_oreille.erreurs])
	for i in 5:
		await physics_frame
	_verifier(seule.intention() == "porte" and is_instance_valid(seule._signes), "deux images après, elle a relu la partie : ses signes sont là")
	OS.remove_logger(_oreille)
	print("TOUT EST OK" if _echecs == 0 else "%d ECHEC(S)" % _echecs)
	quit(1 if _echecs > 0 else 0)
