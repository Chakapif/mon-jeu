extends SceneTree
## =============================================================================
## test_pierre_des_iles.gd — Les îles refaites par un nouveau combat ont leur pierre
## =============================================================================
##   godot --headless --path . -s res://scripts/test_pierre_des_iles.gd
## Un nouveau combat remplace les îles volantes par des neuves (evenement_manche.gd,
## _remettre_a_neuf). Elles doivent avoir la même matière que les premières, sur la carte
## d'essai et sur Jeanzantest (#520).

const Cartes := preload("res://scripts/cartes.gd")

var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _ouvrir(carte: String) -> Node:
	var avant := current_scene
	Catalogue.choisir_reglages(Cartes.CARTES[carte]["reglages"])
	change_scene_to_file(Cartes.CARTES[carte]["scene"])
	for i in 600:
		await process_frame
		if current_scene != null and current_scene != avant \
				and current_scene.scene_file_path == Cartes.CARTES[carte]["scene"]:
			break
	for i in 10:
		await physics_frame
	return current_scene


# Ce que l'on voit de la matière des îles.
func _matiere(iles: Node) -> Array:
	var m: StandardMaterial3D = iles._matiere
	return [m.albedo_texture, m.albedo_color, m.normal_enabled, m.normal_texture, m.normal_scale,
		m.uv1_triplanar, m.uv1_world_triplanar, m.uv1_scale]


# Les îles ont servi, puis un nouveau combat commence.
func _refaire_les_iles(carte: Node) -> Node:
	var evenement := carte.get_node("Essais/EvenementManche")
	evenement._servis["iles"] = true
	evenement._remettre_a_neuf("iles")
	return carte.get_node("Essais/IlesVolantes")


func _lancer() -> void:
	for nom: String in ["essai", "jeanzantest"]:
		print("\n-- %s --" % nom)
		var carte := await _ouvrir(nom)
		var iles := carte.get_node("Essais/IlesVolantes")
		var avant := _matiere(iles)
		_verifier(avant[0] != null and avant[5], "au chargement, les îles ont leur pierre")
		for tour in 2:
			var neuves := _refaire_les_iles(carte)
			_verifier(neuves != iles, "combat %d : les îles sont neuves" % (tour + 2))
			await process_frame
			_verifier(_matiere(neuves) == avant, "combat %d : elles ont la même pierre qu'avant" % (tour + 2))
			iles = neuves

	print("\n-- Sans l'ambiance --")
	Catalogue.choisir_reglages("essai")
	Catalogue.forcer_systeme("matieres_sobres", false)
	var carte := await _ouvrir("essai")
	_verifier(_matiere(carte.get_node("Essais/IlesVolantes"))[0] == null, "système éteint : pas de pierre au chargement")
	_verifier(_matiere(_refaire_les_iles(carte))[0] == null, "système éteint : pas de pierre ensuite non plus")
	Catalogue.revenir_aux_differences()

	print("\n%s" % ("TOUT EST OK" if _echecs == 0 else "%d ECHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)
