extends "res://scripts/test_horloge_du_monde.gd"
## =============================================================================
## test_places_des_morts.gd — Un étal sans marchand, un lutrin sans Mélusine : ce qu'on y lit
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_places_des_morts.gd
## Thibault, Gaspard morts et Mélusine partie : un clic droit sur leur place, par le vrai chemin
## du clic, dit où est passé leur métier ; au lutrin, on enchante encore. Un étal brûlé ne demande
## plus de bois. La partie rouverte, tout y est. Vivants, rien n'est posé. Code 1 si échec.

const ToucheFouiller := preload("res://scripts/touche_fouiller.gd")
const PlaceDUnMort := preload("res://scripts/histoire/place_d_un_mort.gd")
const PARTIS := {"thibault": "Essais/Marche/EtalArmures", "gaspard": "Essais/Marche/EtalPotions",
	"melusine": "Essais/Enchanteresse/Pupitre"}


func _lancer() -> void:
	root.size = Vector2i(1280, 720)
	DirAccess.remove_absolute(CHEMIN)
	await _rouvrir()
	print("\n-- Vivants --")
	_verifier(_places().is_empty(), "rien à leur place")
	var histoire: Node = root.get_node("Histoire")
	var etal: Node = get_first_node_in_group("etals_pilles").etals["EtalArmures"]
	etal.piller()
	for qui: String in PARTIS:
		_joueur.histoire.noter("mort:" + qui)
	histoire._cacher_les_morts()
	await _secondes(0.5)
	await _tester("partis à l'instant")
	print("\n-- L'étal brûlé d'un mort --")
	_verifier(etal.est_pille() and etal.brule(), "il brûle encore")
	_horloge.avancer(float(etal.reglages["brule_s"]) + 1.0)
	await _secondes(1.0)
	_verifier(not etal.est_pille(), "le feu éteint, il est rebâti, sans bois ni clic")
	await _quitter()
	await _rouvrir()
	await _secondes(1.0)
	await _tester("la partie rouverte")
	print("\n-- Un autre héros --")
	_joueur.histoire.charger_dictionnaire({})
	root.get_node("Histoire")._cacher_les_morts()
	await _secondes(0.2)
	_verifier(_places().is_empty(), "ils sont là, leurs places ne disent plus rien")
	_verifier(_nb >= 25, "tout a été vérifié : %d" % _nb)
	print("\n%s" % ("TOUT EST BON" if _echecs == 0 else "%d ÉCHEC(S)" % _echecs))
	DirAccess.remove_absolute(CHEMIN)
	quit(1 if _echecs > 0 else 0)


func _places() -> Array:
	return current_scene.get_children().filter(func(n: Node) -> bool: return n is PlaceDUnMort)


func _tester(quand: String) -> void:
	print("\n-- %s --" % quand)
	_verifier(_places().size() == PARTIS.size(), "%d places pour %d" % [_places().size(), PARTIS.size()])
	var dialogue: Node = current_scene.get_node("Dialogue")
	for qui: String in PARTIS:
		var noeud: Node3D = current_scene.get_node(PARTIS[qui])
		var place: Area3D = null
		for p: Area3D in _places():
			if p.global_position.distance_to(noeud.global_position) < 2.5:
				place = p
		_verifier(place != null, "%s : sa place répond" % qui)
		if place == null:
			continue
		# Devant la place, côté client ; la caméra la regarde.
		var devant := place.global_position + (place.global_basis.z if qui != "melusine" else Vector3(0.0, 0.0, 1.0)) * 2.4
		_placer(Vector3(devant.x, 0.2, devant.z))
		await _secondes(0.3)
		var camera := Camera3D.new()
		current_scene.add_child(camera)
		camera.global_position = Vector3(devant.x, 2.2, devant.z)
		camera.look_at(place.global_position)
		camera.make_current()
		await _secondes(0.1)
		var sous := ToucheFouiller.sous(dialogue, camera.unproject_position(place.global_position))
		_verifier(sous == place, "%s : le clic droit la trouve (%s)" % [qui, sous])
		_verifier(place.clic_droit() and dialogue.est_ouvert(), "%s : la fenêtre s'ouvre, « %s »" % [qui, dialogue.texte.text])
		_verifier(dialogue.texte.text == place.fiche["texte"] and dialogue.nom.text.to_lower() == str(place.fiche["nom"]).to_lower(),
			"%s : elle dit qui il était et où est passé son métier" % qui)
		_verifier(dialogue.bouton_accepter.visible == (qui == "melusine") and not dialogue.bouton_refuser.visible and dialogue.bouton_fermer.visible,
			"%s : %s" % [qui, "un bouton pour enchanter" if qui == "melusine" else "rien à acheter là, on ferme"])
		if qui == "melusine":
			dialogue.bouton_accepter.pressed.emit()
			await _secondes(0.5)
			var fenetre: Node = current_scene.get_node("Essais/Enchanteresse/Fenetre")
			_verifier(fenetre.est_ouverte() and not dialogue.est_ouvert(), "on enchante, et la fenêtre reste ouverte")
			fenetre.fermer()
		else:
			dialogue.fermer()
			# Au bout de l'étal et à son coin : si la fenêtre s'ouvre, elle reste ouverte.
			for cote: Vector3 in [Vector3(1.0, 0.0, 0.0), Vector3(0.8, 0.0, 0.6)]:
				var tenues := 0
				for loin in range(20, 46):
					_corps.global_position = Vector3(place.global_position.x, 0.2, place.global_position.z) + place.global_basis * cote * (loin / 10.0)
					if not place.clic_droit():
						continue
					await process_frame
					await process_frame
					tenues += 1 if dialogue.est_ouvert() else -100
					dialogue.fermer()
				_verifier(tenues > 0, "%s, de %s : ouverte, elle ne se referme pas seule (%d)" % [qui, cote, tenues])
		camera.queue_free()
