extends SceneTree
## L'orage au-dessus des îles fermées : sur la carte d'essai seulement.
##   godot --headless --path . -s res://scripts/test_orage_des_iles.gd
## Code de sortie 1 si un test échoue. L'avertissement en vol et la foudre qui tue sont
## dans test_tremplin_donjon.gd.

const Cartes := preload("res://scripts/cartes.gd")
const SYSTEME := "orage_des_iles"
var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print("[%s] %s" % ["OK" if ok else "ECHEC", texte])
	_echecs += int(not ok)


func _ouvrir(carte: String) -> Node3D:
	var avant := current_scene
	Catalogue.choisir_reglages(Cartes.CARTES[carte]["reglages"])
	change_scene_to_file(Cartes.CARTES[carte]["scene"])
	for i in 900:
		await process_frame
		if current_scene != null and current_scene != avant and current_scene.scene_file_path == Cartes.CARTES[carte]["scene"]:
			break
	for i in 10:
		await physics_frame
	return current_scene.get_node_or_null("Essais/IlesVolantes")


func _sortir(iles: Node3D) -> void:
	iles.faire_surgir()
	while not iles.presentes:
		await physics_frame
	await process_frame


func _lancer() -> void:
	print("=== L'orage des îles ===")
	for carte: String in ["jeu", "jeanzantest"]:
		var iles := await _ouvrir(carte)
		_verifier(not Catalogue.systeme_actif(SYSTEME), "%s : système éteint" % carte)
		if iles != null:
			await _sortir(iles)
			_verifier(iles.get_node_or_null("Orage") == null, "%s : les îles n'ont pas d'orage" % carte)

	var iles := await _ouvrir("essai")
	_verifier(Catalogue.systeme_actif(SYSTEME), "carte d'essai : système allumé")
	await _sortir(iles)
	var orage: Node3D = iles.get_node_or_null("Orage")
	_verifier(orage != null, "carte d'essai : l'orage attend au-dessus des îles")
	if orage != null:
		_verifier(not orage.visible, "aucune barrière fermée : pas un nuage")
		var foule: MultiMesh = orage.get_node("Nuages").multimesh
		var seules := []
		for i: int in iles.positions.size():
			var dessus := 0
			for k in foule.instance_count:
				var ecart: Vector3 = foule.get_instance_transform(k).origin - iles.centre(i)
				dessus += int(Vector2(ecart.x, ecart.z).length() < iles.positions[i].w * 1.5 and ecart.y > 10.0 and ecart.y < 30.0)
			if dessus < 8:
				seules.append(i + 1)
		_verifier(seules.is_empty(), "des nuages au-dessus de chaque île %s" % [seules])
		_verifier(orage.find_children("*", "CollisionObject3D", true, false).is_empty(), "l'orage n'arrête personne")
	print("\n%s" % ("TOUT EST OK" if _echecs == 0 else "%d ECHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)
