extends SceneTree
## Le sol de la carte d'essai avec la muraille : celui de la carte de jeu, montagne
## rabotée au bord et chemins aplanis vers le lac (bdd/data/muraille.json, « relief »).
## Ne touche ni à la source du terrain ni à scenes/terrain_*.res.
##   godot --headless --path . -s res://outils/generer_terrain_lande.gd

const TerrainLib := preload("res://outils/terrain_lib.gd")
const Muraille := preload("res://scripts/muraille.gd")


func _initialize() -> void:
	var reglages: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Muraille.CHEMIN_REGLAGES))
	var r: Dictionary = reglages["relief"]
	var tableaux: Array = (load("res://scenes/terrain_mesh.res") as ArrayMesh).surface_get_arrays(0)
	var points: PackedVector3Array = tableaux[Mesh.ARRAY_VERTEX]
	var couleurs: PackedColorArray = tableaux[Mesh.ARRAY_COLOR]
	var hauteurs := PackedFloat32Array()
	hauteurs.resize(points.size())
	var changes := 0
	for i in points.size():
		var p := points[i]
		var h := p.y
		var bord := maxf(absf(p.x), absf(p.z))
		var riviere: bool = h < float(r["eau"])
		if not riviere:
			h *= 1.0 - smoothstep(r["bord"][0], r["bord"][1], bord)
			if bord > float(r["bord"][1]):
				h = minf(h, r["dehors"])
			if bord > float(r["bord"][0]) - 1.0 and h > -0.3:
				var c: Array = r["couleur_terre"] if bord > float(r["bord"][1]) - 3.0 else r["couleur_herbe"]
				couleurs[i] = Color8(c[0], c[1], c[2])
			for chemin: Dictionary in r["chemins"]:
				var loin := _distance(Vector2(p.x, p.z), chemin["points"])
				var plat := 1.0 - smoothstep(chemin["large"], float(chemin["large"]) + float(r["fondu"]), loin)
				if h > float(r["plat"]):
					h = lerpf(h, r["plat"], plat)
		hauteurs[i] = h
		changes += int(absf(h - p.y) > 0.01)
	var normales := PackedVector3Array()
	normales.resize(points.size())
	var cote := roundi(sqrt(points.size()))
	for j in cote:
		for i in cote:
			var est := hauteurs[j * cote + mini(i + 1, cote - 1)] - hauteurs[j * cote + maxi(i - 1, 0)]
			var sud := hauteurs[mini(j + 1, cote - 1) * cote + i] - hauteurs[maxi(j - 1, 0) * cote + i]
			normales[j * cote + i] = Vector3(-est / 5.0, 1.0, -sud / 5.0).normalized()
	var sol := TerrainLib.make_terrain_mesh(hauteurs, couleurs, normales)
	var collision := TerrainLib.make_collision(hauteurs)
	var ecart := TerrainLib.ecart_collision_maillage(collision, sol)
	collision.set_faces(_dans_la_muraille(collision.get_faces(), reglages["ligne"]))
	print("%d points changés sur %d, collision à %.4f m du sol" % [changes, points.size(), ecart])
	var erreurs := ResourceSaver.save(sol, Muraille.SOL, ResourceSaver.FLAG_COMPRESS) \
		+ ResourceSaver.save(collision, Muraille.COLLISION, ResourceSaver.FLAG_COMPRESS)
	quit(1 if erreurs != OK or ecart > 0.01 else 0)


# Rien de solide derrière le mur : qui y passerait doit tomber, pas y rester debout.
# Le sol s'arrête sous le mur lui-même, sans trou à son pied.
func _dans_la_muraille(faces: PackedVector3Array, ligne: float) -> PackedVector3Array:
	var gardees := PackedVector3Array()
	for i in range(0, faces.size(), 3):
		var pres := INF
		for k in 3:
			pres = minf(pres, maxf(absf(faces[i + k].x), absf(faces[i + k].z)))
		if pres < ligne - 1.0:
			gardees.append_array(faces.slice(i, i + 3))
	return gardees


func _distance(p: Vector2, ligne: Array) -> float:
	var mieux := INF
	for i in ligne.size() - 1:
		mieux = minf(mieux, p.distance_to(Geometry2D.get_closest_point_to_segment(p,
			Vector2(ligne[i][0], ligne[i][1]), Vector2(ligne[i + 1][0], ligne[i + 1][1]))))
	return mieux
