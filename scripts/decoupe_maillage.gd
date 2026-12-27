extends RefCounted
## =============================================================================
## decoupe_maillage.gd — Retire d'un modèle ce qui se trouve dans des boîtes
## =============================================================================
## Pour ouvrir une porte ou une trappe dans un modèle fermé, sans toucher à son
## fichier. Le CSG de Godot ne convient pas : il demande un volume fermé, et les
## modèles KayKit sont faits de morceaux ouverts posés les uns contre les autres.
## La coupe elle-même est celle de Godot (Geometry3D.clip_polygon).


## Copie de [param maillage] sans ce qui est dans [param boites] (repère du
## maillage). Les matériaux restent ; l'original n'est pas modifié. Un triangle
## coupé garde la normale de son premier sommet : fait pour des faces planes.
static func retirer(maillage: Mesh, boites: Array[AABB]) -> ArrayMesh:
	var resultat := ArrayMesh.new()
	for s in maillage.get_surface_count():
		var tableaux := maillage.surface_get_arrays(s)
		var sommets: PackedVector3Array = tableaux[Mesh.ARRAY_VERTEX]
		var normales: PackedVector3Array = tableaux[Mesh.ARRAY_NORMAL]
		var uv = tableaux[Mesh.ARRAY_TEX_UV]
		var indices = tableaux[Mesh.ARRAY_INDEX]
		var ordre: PackedInt32Array = indices if indices != null else PackedInt32Array(range(sommets.size()))
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		st.set_material(maillage.surface_get_material(s))
		for t in range(0, ordre.size(), 3):
			var points := PackedVector3Array([sommets[ordre[t]], sommets[ordre[t + 1]], sommets[ordre[t + 2]]])
			var morceaux := _hors_des_boites(points, boites)
			var entier := morceaux.size() == 1 and morceaux[0] == points
			for morceau in morceaux:
				for k in range(1, morceau.size() - 1):
					for i: int in [0, k, k + 1]:
						st.set_normal(normales[ordre[t + i]] if entier else normales[ordre[t]])
						if uv != null:
							st.set_uv(uv[ordre[t + i]] if entier else uv[ordre[t]])
						st.add_vertex(morceau[i])
		st.index()
		st.commit(resultat)
	return resultat


## Les morceaux (polygones convexes) d'un triangle qui dépassent des boîtes.
static func _hors_des_boites(triangle: PackedVector3Array, boites: Array[AABB]) -> Array[PackedVector3Array]:
	var morceaux: Array[PackedVector3Array] = [triangle]
	for boite in boites:
		var gardes: Array[PackedVector3Array] = []
		for morceau in morceaux:
			if not _se_touchent(morceau, boite):
				gardes.append(morceau)
				continue
			# Face après face : ce qui est dehors est gardé, le reste continue.
			var reste := morceau
			for axe in 3:
				for sens: float in [1.0, -1.0]:
					if reste.size() < 3:
						break
					var normale := Vector3.ZERO
					normale[axe] = sens
					var bord: float = boite.end[axe] if sens > 0.0 else -boite.position[axe]
					var dehors := Geometry3D.clip_polygon(reste, Plane(-normale, -bord))
					if dehors.size() >= 3:
						gardes.append(dehors)
					reste = Geometry3D.clip_polygon(reste, Plane(normale, bord))
		morceaux = gardes
	return morceaux


static func _se_touchent(points: PackedVector3Array, boite: AABB) -> bool:
	var englobante := AABB(points[0], Vector3.ZERO)
	for p in points:
		englobante = englobante.expand(p)
	# Une face plate n'a pas de volume : on l'épaissit un peu pour comparer.
	return englobante.grow(0.0001).intersects(boite)
