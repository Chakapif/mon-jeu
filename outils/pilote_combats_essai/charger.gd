extends SceneTree
## =============================================================================
## charger.gd — Les combats des quêtes se chargent-ils ? Dix secondes, sans jouer
## =============================================================================
##   godot --headless --path . -s res://outils/pilote_combats_essai/charger.gd
## Charge chaque outils/pilote_combats/*.gd, le crée, et regarde qu'il a debut(), image() et fin()
## (commun.gd : seulement chargé). « ÉCHEC » et sortie 1 au premier qui ne se charge pas.

const DOSSIER := "res://outils/pilote_combats"


func _initialize() -> void:
	var rates := 0
	var vus := 0
	for nom: String in DirAccess.get_files_at(DOSSIER):
		if not nom.ends_with(".gd"):
			continue
		vus += 1
		var script: Script = load(DOSSIER.path_join(nom))
		if script == null or not script.can_instantiate():
			print("ÉCHEC : %s ne se charge pas" % nom)
			rates += 1
			continue
		if nom == "commun.gd":
			print("chargé : %s" % nom)
			continue
		var module: Object = script.new()
		var manque: PackedStringArray = []
		for m in ["debut", "image", "fin"]:
			if not module.has_method(m):
				manque.append(m)
		if not manque.is_empty():
			print("ÉCHEC : %s n'a pas %s" % [nom, ", ".join(manque)])
			rates += 1
		else:
			print("chargé : %s (debut, image, fin)" % nom)
	if ResourceLoader.exists("res://outils/pilote_alpha.gd"):
		var pilote: Script = load("res://outils/pilote_alpha.gd")
		print("%s : outils/pilote_alpha.gd" % ("chargé" if pilote != null and pilote.can_instantiate() else "ÉCHEC"))
		rates += 0 if pilote != null and pilote.can_instantiate() else 1
	print("%s : %d fichiers, %d ratés" % ["VERT" if rates == 0 else "ÉCHEC", vus, rates])
	quit(1 if rates > 0 else 0)
