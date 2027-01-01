extends SceneTree
## Ce que rapportent un arbre et un rocher selon leur taille, sur la carte d'essai :
##   godot --headless --fixed-fps 60 --path . --script res://scripts/test_recolte_taille.gd
## Écrit aussi le recensement : combien d'arbres et de rochers de chaque hauteur.

const Arbres := preload("res://scripts/arbres.gd")

var _nb := 0
var _echecs := 0
var _scene: Node


func _initialize() -> void:
	_lancer()


func _lancer() -> void:
	await process_frame
	var auto: Node = root.get_node("Sauvegarde")
	var chemin := "user://test_recolte_taille.json"
	for fichier in [chemin, chemin + ".precedent"]:
		if FileAccess.file_exists(fichier):
			DirAccess.remove_absolute(fichier)
	auto.chemin = chemin
	auto.demarrer()
	_scene = load("res://scenes/essai.tscn").instantiate()
	root.add_child(_scene)
	current_scene = _scene
	for i in 10:
		await physics_frame
	await process_frame
	for ennemi in get_nodes_in_group("ennemis"):
		ennemi.process_mode = Node.PROCESS_MODE_DISABLED
	_recenser("arbres", Arbres.ARBRE)
	_recenser("rochers", Arbres.ROCHER)
	auto.actif = false
	print("\nBilan : %d / %d tests réussis" % [_nb - _echecs, _nb])
	quit(1 if _echecs > 0 else 0)


func _verifier(condition: bool, intitule: String) -> void:
	_nb += 1
	if not condition:
		_echecs += 1
	print(("[OK]    " if condition else "[ECHEC] ") + intitule)


func _corps(debut_du_nom: String) -> Array:
	return _scene.find_children(debut_du_nom + "*", "StaticBody3D", true, false).filter(
		func(corps: StaticBody3D) -> bool: return corps.has_node("Collision"))


# Les hauteurs, mètre par mètre, et celles des plus proches du départ.
func _recenser(quoi: String, debut_du_nom: String) -> void:
	print("\n-- Recensement des %s --" % quoi)
	var corps := _corps(debut_du_nom)
	var hauteurs: Array = corps.map(func(c: StaticBody3D) -> float: return Arbres.hauteur(c))
	hauteurs.sort()
	_verifier(not hauteurs.is_empty() and hauteurs[0] > 0.0, "%d %s, tous mesurés" % [hauteurs.size(), quoi])
	if hauteurs.is_empty():
		return
	var par_metre := {}
	for hauteur: float in hauteurs:
		par_metre[int(hauteur)] = int(par_metre.get(int(hauteur), 0)) + 1
	for metre: int in par_metre:
		print("RECENSEMENT %s de %d à %d m : %d" % [quoi, metre, metre + 1, par_metre[metre]])
	var parts := [0.0, 0.1, 0.25, 0.33, 0.5, 0.67, 0.75, 0.9, 1.0].map(func(part: float) -> String:
		return "%d %% : %.2f m" % [roundi(part * 100.0), hauteurs[mini(int(part * hauteurs.size()), hauteurs.size() - 1)]])
	print("RECENSEMENT %s, hauteur sous laquelle on en trouve : %s" % [quoi, ", ".join(parts)])
	if hauteurs.size() <= 40:
		for c: StaticBody3D in corps:
			print("RECENSEMENT %s : %s, %.2f m de haut, %.2f m de rayon, en (%.0f, %.0f)" % [quoi, c.name,
				Arbres.hauteur(c), Arbres.rayon_tronc(c), c.global_position.x, c.global_position.z])
