extends SceneTree
## =============================================================================
## test_cape_sans_erreur.gd — Changer de carte ne fait plus crier la cape du héros
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_cape_sans_erreur.gd
## À chaque carte quittée, le moteur écrivait « !is_inside_tree() » trois fois depuis
## cape_heros.gd : le bouclier dans le dos (arc en main), ses capsules étaient refaites sur
## des os déjà sortis de l'arbre. Elles se
## placent maintenant en y entrant. Trois cartes ouvertes : aucune de ces erreurs, et les
## capsules sont bien à leur place.

const Cartes := preload("res://scripts/cartes.gd")


class Oreille extends Logger:
	var hors_de_l_arbre: Array[String] = []

	func _log_error(fonction: String, fichier: String, ligne: int, code: String, raison: String,
			_notifier: bool, _sorte: int, piles: Array[ScriptBacktrace]) -> void:
		var de_la_cape := piles.any(func(pile: ScriptBacktrace) -> bool:
			for i in pile.get_frame_count():
				if pile.get_frame_file(i).contains("cape_heros"):
					return true
			return false)
		if code.contains("is_inside_tree") and (de_la_cape or fichier.contains("spring_bone")):
			hors_de_l_arbre.append("%s %s:%d %s" % [fonction, fichier.get_file(), ligne, raison])


var _echecs := 0
var _oreille := Oreille.new()


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	root.get_node("Sauvegarde").actif = false
	OS.add_logger(_oreille)
	for carte: String in ["essai", "jeanzantest", "essai"]:
		var chemin: String = Cartes.CARTES[carte]["scene"]
		change_scene_to_file(chemin)
		for i in 900:
			await process_frame
			if current_scene != null and current_scene.scene_file_path == chemin and current_scene.is_node_ready():
				break
		for i in 30:
			await physics_frame
		# L'arc en main, le bouclier passe dans le dos : la cape s'y retient par trois rouleaux.
		# C'est eux qui criaient en quittant la carte.
		var donnees := root.get_node("Joueur")
		for objet: String in ["bouclier_rond", "arc"]:
			if not donnees.inventaire.possede(objet):
				donnees.inventaire.ajouter(objet)
		donnees.equiper("bouclier", "bouclier_rond")
		donnees.equiper("arme", "arc")
		for i in 10:
			await physics_frame
		var capes := current_scene.find_children("Cape", "SpringBoneSimulator3D", true, false)
		print("-- %s : %d cape(s) --" % [carte, capes.size()])
		if carte == "essai":
			_verifier(not capes.is_empty(), "le héros de la carte d'essai a sa cape")
		for cape: Node in capes:
			var capsules := cape.find_children("*", "SpringBoneCollisionCapsule3D", false, false)
			var posees := capsules.filter(func(c: SpringBoneCollisionCapsule3D) -> bool: return c.position_offset != Vector3.ZERO)
			_verifier(not capsules.is_empty() and posees.size() == capsules.size(),
				"%s : %d capsules sur la cape, toutes à leur place (%d)" % [carte, capsules.size(), posees.size()])
	_verifier(_oreille.hors_de_l_arbre.is_empty(), "aucune erreur « !is_inside_tree() » de la cape %s" % [_oreille.hors_de_l_arbre])
	print("\n=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1
