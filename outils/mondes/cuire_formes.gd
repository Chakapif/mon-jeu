extends SceneTree
## =============================================================================
## cuire_formes.gd — Ce qui bloque de chaque sorte de rocher, calculé d'avance
## =============================================================================
##   godot --headless --path . -s res://outils/mondes/cuire_formes.gd -- nord
## Lit decor.json des mondes nommés. À relancer si une nouvelle sorte de rocher y entre ; sans sa
## forme ici, decor_monde.gd la calcule en jouant, et l'image s'arrête. Écrit DecorMonde.FORMES.

const Monde := preload("res://scripts/monde/monde.gd")
const DecorMonde := preload("res://scripts/monde/decor_monde.gd")
const Arbres := preload("res://scripts/arbres.gd")


func _initialize() -> void:
	var decor := DecorMonde.neuf()
	var formes := {}
	for nom in OS.get_cmdline_user_args():
		for chose: Array in JSON.parse_string(FileAccess.get_file_as_string(Monde.DONNEES + nom + "/decor.json")):
			var modele: String = chose[0]
			if not modele.begins_with(Arbres.ARBRE) and not formes.has(modele) and float(chose[4]) >= DecorMonde.PIERRE_BASSE:
				formes[modele] = decor.calculer_la_forme(modele)
	decor.free()
	var fichier := Resource.new()
	fichier.set_meta("formes", formes)
	var erreur := ResourceSaver.save(fichier, DecorMonde.FORMES, ResourceSaver.FLAG_COMPRESS)
	print("%s : %d formes, %d Ko, erreur %d" % [DecorMonde.FORMES, formes.size(), FileAccess.get_file_as_bytes(DecorMonde.FORMES).size() / 1024.0, erreur])
	quit()
