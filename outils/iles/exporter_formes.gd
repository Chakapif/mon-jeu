extends SceneTree
## Écrit formes.json : ce que l'on touche sur les îles (collisions), pour y coller le nouveau dessin.
func _initialize() -> void:
	_go.call_deferred()
func _v(p: Vector3) -> Array:
	return [snappedf(p.x, 0.0001), snappedf(p.y, 0.0001), snappedf(p.z, 0.0001)]
func _go() -> void:
	Catalogue.choisir_reglages("essai")
	var iles: Node3D = load("res://scenes/essais/iles_volantes.tscn").instantiate()
	root.add_child(iles)
	while not iles.presentes:
		await process_frame
	var sortie := {"iles": [], "trajets": [], "cascades": [], "plantations": {}, "tremplin": _v(iles._point_tremplin()), "vue": _v(iles.vue)}
	for i in iles.positions.size():
		var faces := []
		for p in (iles.get_node("Ile%d" % (i + 1)).mesh as Mesh).get_faces():
			faces.append(_v(p - iles.centre(i)))
		sortie["iles"].append({"centre": _v(iles.centre(i)), "rayon": iles.positions[i].w, "faces": faces})
	for t in iles.trajets:
		sortie["trajets"].append(t.map(_v))
	for c: Vector4 in iles.cascades:
		sortie["cascades"].append({"ile": int(c.x), "largeur": c.z, "eau": iles.Cascades.ruisseau(iles, c).map(_v)})
	for nom in iles.plantations:
		sortie["plantations"][nom] = iles.plantations[nom].map(func(t: Transform3D): return [_v(t.origin), t.basis.x.length(), t.basis.get_euler().y])
	var f := FileAccess.open("res://formes.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(sortie))
	f.close()
	print("ECRIT ", sortie["iles"].size(), " îles, ", sortie["trajets"].size(), " trajets")
	quit()
