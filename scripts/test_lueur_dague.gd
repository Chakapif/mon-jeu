extends "res://scripts/test_pouvoirs.gd"
## =============================================================================
## test_lueur_dague.gd — Une belle dague sent venir les squelettes
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_lueur_dague.gd
## Dans la vraie carte Jeanzantest (test_pouvoirs.gd l'ouvre), avec de vrais squelettes.

var _lueur: Node


func _lancer() -> void:
	await _ouvrir()
	_lueur = _joueur.get_node_or_null("LueurDague")
	_verifier(_lueur != null, "elle est sous le héros")
	if _lueur != null:
		await _quand_elle_luit()
		await _l_arme_change()
		await _les_autres_eclats()
	_verifier(_oreille.erreurs == 0, "aucune erreur de script (%d)" % _oreille.erreurs)
	_conclure()


func _mailles() -> Array:
	var tenu := _joueur.find_children("Equipement_arme", "BoneAttachment3D", true, false)
	return [] if tenu.is_empty() else tenu[0].find_children("*", "MeshInstance3D", true, false)


func _luit() -> bool:
	return not _mailles().is_empty() and _mailles().all(
		func(m: MeshInstance3D) -> bool: return m.material_overlay == _lueur._matiere and m.material_overlay.albedo_color.a > 0.5)


func _eteinte() -> bool:
	return not _mailles().is_empty() and _mailles().all(func(m: MeshInstance3D) -> bool: return m.material_overlay == null)


func _quand_elle_luit() -> void:
	print("\n-- Belle, et un squelette tout près --")
	for cas in [["dague:epique", 14.0, true], ["dague:legendaire", 14.0, true], ["dague:epique", 16.0, false],
			["dague:rare", 5.0, false], ["dague_rouillee", 5.0, false], ["epee:legendaire", 5.0, false]]:
		await _style("cuirasse", cas[0])
		await _preparer()
		await _temps(1.0)
		var avant := _eteinte()
		var squelette := await _poser(Vector3(0.0, 0.0, cas[1]))
		await _temps(1.0)
		_verifier(avant and (_luit() if cas[2] else _eteinte()), "%s, à %d m : %s" % [cas[0], cas[1], "elle luit" if cas[2] else "rien"])
		if cas[2]:
			squelette.subir_degats(99999)
			await _temps(1.2)
			_verifier(_eteinte(), "il tombe, elle s'éteint")


func _l_arme_change() -> void:
	print("\n-- L'arme change près de lui --")
	await _style("cuirasse", "dague:epique")
	await _preparer()
	await _poser(Vector3(0.0, 0.0, 5.0))
	await _temps(1.0)
	var avant := _luit()
	await _porter("arme", "hache")
	await _temps(0.4)
	_verifier(avant and _eteinte(), "la hache n'hérite de rien")
	await _porter("arme", "dague:epique")
	await _temps(1.0)
	_verifier(_luit(), "la dague reprise luit de nouveau")


func _les_autres_eclats() -> void:
	print("\n-- Elle ne touche pas aux autres éclats --")
	var dorure := StandardMaterial3D.new()
	for arme in ["epee", "dague:epique"]:
		await _style("cuirasse", arme)
		await _preparer()
		for maille: MeshInstance3D in _mailles():
			maille.material_overlay = dorure
		await _poser(Vector3(0.0, 0.0, 5.0))
		await _temps(1.0)
		_verifier(_mailles().all(func(m: MeshInstance3D) -> bool: return m.material_overlay == dorure), "%s : l'éclat du coup encaissé reste" % arme)
	for maille: MeshInstance3D in _mailles():
		maille.material_overlay = null
	await _temps(0.4)
	_verifier(_luit(), "puis la dague luit")
