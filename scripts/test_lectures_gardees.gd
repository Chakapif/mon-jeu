extends SceneTree
## =============================================================================
## test_lectures_gardees.gd — Une carte rouverte ne relit pas ses scènes ni ses formes
## =============================================================================
##   godot --headless --path . -s res://scripts/test_lectures_gardees.gd

const Gardees := preload("res://scripts/lectures_gardees.gd")
const SCENE := "res://scenes/essais/gestes/regard.tscn"
const IMAGE := "res://assets/matieres/mur.webp"

var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print(("[OK]    " if ok else "[ECHEC] ") + texte)
	_echecs += int(not ok)


func _lancer() -> void:
	print("=== Les lectures gardées ===")
	_verifier(not ResourceLoader.has_cached(SCENE), "témoin : la scène n'est pas en mémoire")
	Gardees.ecouter("res://scenes/essai.tscn")
	_verifier(Gardees._ecoute == null, "sans écran, rien n'écoute")
	Gardees.meme_sans_ecran = true
	Gardees.ecouter("res://scenes/main.tscn")
	_verifier(Gardees._ecoute == null, "ni pour la carte de jeu")
	Gardees.ecouter("res://scenes/essai.tscn")
	var scene := load(SCENE)
	var image := load(IMAGE)
	Gardees.garder(root.get_node("Debug"))
	_verifier(Gardees._ecoute == null, "la carte ouverte, plus rien n'écoute")
	scene = null
	image = null
	await process_frame
	_verifier(scene == null and ResourceLoader.has_cached(SCENE), "la carte partie, la scène reste")
	_verifier(image == null and not ResourceLoader.has_cached(IMAGE), "l'image, non : elle pèse sur la carte graphique")
	Gardees.ecouter("res://scenes/essai.tscn")
	_verifier(Gardees._ecoute == null, "rouverte, elle n'écoute pas une deuxième fois")
	print("\n=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)
