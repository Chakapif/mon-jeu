extends SceneTree
## =============================================================================
## test_barre_du_tireur.gd — La barre de vie d'un tireur de vague qui vise, puis celle de la Brute
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_barre_du_tireur.gd
## Les deux portent un « coup_leve » (vagues_chateau.gd), mais seule la hache de la Brute se montre
## dans la barre. Le tireur passe d'abord, sans qu'aucune Brute ait levé sa hache. Les vrais
## tir_de_vague.gd et coup_de_brute.gd, sur deux squelettes de /barres_essai ; le moment où ils se
## préparent est posé par l'essai. Code 1 si échec, ou à la moindre erreur de script.

const Cartes := preload("res://scripts/cartes.gd")
const TirDeVague := preload("res://scripts/tir_de_vague.gd")
const CoupDeBrute := preload("res://scripts/coup_de_brute.gd")


class Oreille extends Logger:
	var erreurs: Array[String] = []

	func _log_error(_fonction: String, fichier: String, ligne: int, code: String, raison: String,
			_prevenir: bool, type: int, _piles: Array[ScriptBacktrace]) -> void:
		if type == ERROR_TYPE_SCRIPT:
			erreurs.append("%s:%d %s %s" % [fichier, ligne, code, raison])


var _echecs := 0
var _oreille := Oreille.new()


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print("[OK]    " if ok else "[ECHEC] ", texte)
	_echecs += int(not ok)


func _images(nombre: int) -> void:
	for i in nombre:
		await process_frame


func _lancer() -> void:
	OS.add_logger(_oreille)
	root.size = Vector2i(1280, 720)
	root.get_node("Sauvegarde").actif = false
	Catalogue.choisir_reglages("essai")
	var scene: Node = load(Cartes.CARTES["essai"]["scene"]).instantiate()
	root.add_child(scene)
	current_scene = scene
	await _images(40)
	root.get_node("Joueur").personnage.invulnerable = true
	var barres: CanvasLayer = get_first_node_in_group("barres_plates")
	var deja: Array = get_nodes_in_group("ennemis")
	load("res://scripts/commandes_terminal.gd").executer("/barres_essai")
	await _images(10)
	var poses: Array = get_nodes_in_group("ennemis").filter(func(e: Node) -> bool: return not e in deja)
	_verifier(barres != null and poses.size() == 12, "les barres à plat, et douze squelettes devant le héros")
	if barres == null or poses.size() < 2:
		quit(1)
		return
	for ennemi: Node in poses:
		ennemi.process_mode = Node.PROCESS_MODE_DISABLED  # immobiles : rien ne change que le coup
	var tireur: CharacterBody3D = poses[0]
	var brute: CharacterBody3D = poses[1]
	var ciblage: Node = get_first_node_in_group("ciblage")

	print("\n-- Un tireur vise, aucune Brute --")
	tireur.coup_leve = TirDeVague.new(tireur, {"vise_s": 1.0})
	tireur.add_child(tireur.coup_leve)
	ciblage.choisir(tireur)  # la cible a toujours sa barre
	await _images(10)
	_oreille.erreurs.clear()
	tireur.coup_leve._reste = 0.6
	await _images(20)
	_verifier(tireur.coup_leve.leve() and barres.barre_de(tireur).montree, "il vise, et sa barre est à l'écran")
	_sans_erreur()
	_verifier(barres.barre_de(tireur).coup.is_empty(), "aucun coup préparé dans sa barre")

	print("\n-- Une Brute lève sa hache --")
	brute.coup_leve = CoupDeBrute.new(brute, {"leve_s": 1.5})
	brute.add_child(brute.coup_leve)
	ciblage.choisir(brute)
	await _images(10)
	_verifier(barres.barre_de(brute).coup.is_empty(), "hache baissée : rien")
	brute.coup_leve._reste = 1.2
	await _images(20)
	var coup: Dictionary = barres.barre_de(brute).coup
	_verifier(coup.get("nom") == "Hache levée" and coup.get("parable") == false and is_equal_approx(float(coup.get("part", -1.0)), 0.2), "la hache se voit, au cinquième : %s" % coup)
	brute.coup_leve._reste = 0.3
	await _images(5)
	_verifier(is_equal_approx(float(barres.barre_de(brute).coup.get("part", -1.0)), 0.8), "elle avance")
	_verifier(barres.barre_de(tireur).coup.is_empty(), "le tireur, qui vise toujours, n'en a pas")
	_sans_erreur()
	OS.remove_logger(_oreille)
	print("\n=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _sans_erreur() -> void:
	_verifier(_oreille.erreurs.is_empty(), "aucune erreur de script%s" % ("" if _oreille.erreurs.is_empty() else " (%d) : %s" % [_oreille.erreurs.size(), _oreille.erreurs[0]]))
	_oreille.erreurs.clear()
