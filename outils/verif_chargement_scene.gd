extends SceneTree
## Verifie que la scene principale se charge et s'instancie sans erreur.
## Ne lance aucune image : c'est le role du demarrage (verifier.sh).
## Le chemin de la scene est passe par verifier.sh via la variable
## d'environnement SCENE_PRINCIPALE (lue dans project.godot) ; a defaut,
## on se rabat sur scenes/main.tscn.
func _initialize() -> void:
	var chemin := OS.get_environment("SCENE_PRINCIPALE")
	if chemin.is_empty():
		chemin = "res://scenes/main.tscn"
	var ressource = load(chemin)
	if ressource == null:
		printerr("ECHEC : impossible de charger " + chemin)
		quit(1)
		return
	var instance = ressource.instantiate()
	if instance == null:
		printerr("ECHEC : impossible d'instancier " + chemin)
		quit(1)
		return
	instance.free()
	print("OK : " + chemin + " se charge et s'instancie")
	quit(0)
