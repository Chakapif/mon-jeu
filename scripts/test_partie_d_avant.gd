extends SceneTree
## =============================================================================
## test_partie_d_avant.gd — Une partie écrite par un jeu plus ancien ne perd rien
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_partie_d_avant.gd
## La partie de scripts/parties_d_essai/ a été écrite par le jeu d'avant les métiers et
## les classes au choix (outils/ecrire_partie_d_avant.gd). Ici, la carte d'essai s'ouvre
## avec elle, on n'y fait rien, on la quitte, deux fois de suite : tout ce que l'ancien
## jeu avait écrit doit y être encore, à la même valeur. Même héros, même barre, même
## mana, même coffre, même maison. Le jeu ne touche qu'une copie.

const PARTIE := "res://scripts/parties_d_essai/avant_metiers_et_classes.json"
const COPIE := "user://test_partie_d_avant.json"
const MARGE := 0.05  # m : le héros se pose au sol

var _nb := 0
var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, intitule: String) -> void:
	_nb += 1
	if not condition:
		_echecs += 1
	print(("[OK]    " if condition else "[ECHEC] ") + intitule)


func _images(n: int) -> void:
	for i in n:
		await physics_frame
	await process_frame


func _lancer() -> void:
	_effacer_la_copie()
	DirAccess.copy_absolute(PARTIE, COPIE)
	var avant: Dictionary = _lire(PARTIE)
	var auto: Node = root.get_node("Sauvegarde")
	auto.chemin = COPIE
	for fois in 2:
		print("\n-- Ouverte puis quittée, passage %d --" % (fois + 1))
		auto.demarrer()
		var scene: Node = load("res://scenes/essai.tscn").instantiate()
		root.add_child(scene)
		current_scene = scene
		for ennemi in get_nodes_in_group("ennemis"):
			ennemi.process_mode = Node.PROCESS_MODE_DISABLED
		await _images(60)
		_verifier(auto.actif, "la partie est relue, et s'écrira")
		var joueur: Node = root.get_node("Joueur")
		var perso: Dictionary = avant["partie"]["joueur"]["personnage"]
		_verifier(joueur.personnage.sorts.obtenir_barre() == perso["sorts"]["barre"], "même barre : %s" % [joueur.personnage.sorts.obtenir_barre()])
		_verifier(joueur.personnage.obtenir_mana_max() == int(perso["mana_max"]), "même mana : %d" % joueur.personnage.obtenir_mana_max())
		scene.free()  # quitter la carte écrit la partie
		await process_frame
		var apres: Dictionary = _lire(COPIE)
		var fautes: Array[String] = []
		_comparer(avant, apres, "", fautes)
		_verifier(fautes.is_empty(), "rien de perdu ni de changé %s" % [fautes])
		var neuves: Array[String] = []
		_chercher_les_neuves(avant, apres, "", neuves)
		print("     clés en plus : %s" % [neuves])
	auto.actif = false
	auto._automatique = false
	_effacer_la_copie()
	print("\nBilan : %d / %d tests réussis" % [_nb - _echecs, _nb])
	quit(1 if _echecs > 0 else 0)


func _lire(chemin: String) -> Dictionary:
	var lu = JSON.parse_string(FileAccess.get_file_as_string(chemin))
	return lu if lu is Dictionary else {}


func _effacer_la_copie() -> void:
	for fichier in DirAccess.get_files_at("user://"):
		if fichier.begins_with(COPIE.get_file().get_basename()):
			DirAccess.remove_absolute("user://" + fichier)


# Chaque valeur de [param avant] doit être dans [param apres], à la même place.
func _comparer(avant, apres, ou: String, fautes: Array[String]) -> void:
	if avant is Dictionary and apres is Dictionary:
		for cle in avant:
			if apres.has(cle):
				_comparer(avant[cle], apres[cle], "%s/%s" % [ou, cle], fautes)
			else:
				fautes.append("%s/%s a disparu" % [ou, cle])
	elif avant is Array and apres is Array and avant.size() == apres.size():
		for i in avant.size():
			_comparer(avant[i], apres[i], "%s/%d" % [ou, i], fautes)
	elif not (avant is float and apres is float and absf(avant - apres) <= (MARGE if "position" in ou else 0.0)) \
			and avant != apres:
		fautes.append("%s : %s devient %s" % [ou, avant, apres])


func _chercher_les_neuves(avant: Dictionary, apres: Dictionary, ou: String, neuves: Array[String]) -> void:
	for cle in apres:
		if not avant.has(cle):
			neuves.append("%s/%s" % [ou, cle])
		elif avant[cle] is Dictionary and apres[cle] is Dictionary:
			_chercher_les_neuves(avant[cle], apres[cle], "%s/%s" % [ou, cle], neuves)
