extends RefCounted
## =============================================================================
## decoupe_maillage.gd — Retire d'un modèle ce qui se trouve dans des volumes
## =============================================================================
## Pour ouvrir une porte ou une trappe dans un modèle fermé, sans toucher à son
## fichier. Le CSG de Godot ne convient pas : il demande un volume fermé, et les
## modèles KayKit sont faits de morceaux ouverts posés les uns contre les autres.
## La coupe elle-même est celle de Godot (Geometry3D.clip_polygon).


## Copie de [param maillage] sans ce qui est dans [param volumes] (repère du
## maillage). Un volume : les plans d'une forme convexe, tournés vers l'extérieur ;
## voir boite() et prisme(). Les matériaux restent ; l'original n'est pas modifié.
## Un triangle coupé garde la normale de son premier sommet : fait pour des faces
## planes. L'image et les couleurs par point se mélangent comme avant la coupe.
static func retirer(maillage: Mesh, volumes: Array[Array]) -> ArrayMesh:
	var resultat := ArrayMesh.new()
	for s in maillage.get_surface_count():
		var tableaux := maillage.surface_get_arrays(s)
		var sommets: PackedVector3Array = tableaux[Mesh.ARRAY_VERTEX]
		var normales: PackedVector3Array = tableaux[Mesh.ARRAY_NORMAL]
		var uv = tableaux[Mesh.ARRAY_TEX_UV]
		var couleurs = tableaux[Mesh.ARRAY_COLOR]
		var indices = tableaux[Mesh.ARRAY_INDEX]
		var ordre: PackedInt32Array = indices if indices != null else PackedInt32Array(range(sommets.size()))
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		st.set_material(maillage.surface_get_material(s))
		for t in range(0, ordre.size(), 3):
			var points := PackedVector3Array([sommets[ordre[t]], sommets[ordre[t + 1]], sommets[ordre[t + 2]]])
			var morceaux := _hors_des_volumes(points, volumes)
			var entier := morceaux.size() == 1 and morceaux[0] == points
			for morceau in morceaux:
				for k in range(1, morceau.size() - 1):
					for i: int in [0, k, k + 1]:
						st.set_normal(normales[ordre[t + i]] if entier else normales[ordre[t]])
						var parts := Geometry3D.get_triangle_barycentric_coords(morceau[i], points[0], points[1], points[2])
						if uv != null:
							st.set_uv(uv[ordre[t]] * parts.x + uv[ordre[t + 1]] * parts.y + uv[ordre[t + 2]] * parts.z)
						if couleurs != null:
							st.set_color(couleurs[ordre[t]] * parts.x + couleurs[ordre[t + 1]] * parts.y + couleurs[ordre[t + 2]] * parts.z)
						st.add_vertex(morceau[i])
		st.index()
		st.commit(resultat)
	return resultat


## Copie de [param maillage] avec seulement les triangles entièrement dans
## [param ici] (repère du maillage), ou seulement les autres : pour détacher un
## morceau posé sur le modèle, comme une porte, sans rien couper.
static func trier(maillage: Mesh, ici: AABB, dedans: bool) -> ArrayMesh:
	var resultat := ArrayMesh.new()
	var large := ici.grow(0.0001)
	for s in maillage.get_surface_count():
		var tableaux := maillage.surface_get_arrays(s)
		var sommets: PackedVector3Array = tableaux[Mesh.ARRAY_VERTEX]
		var ordre: PackedInt32Array = tableaux[Mesh.ARRAY_INDEX]
		var gardes := PackedInt32Array()
		for t in range(0, ordre.size(), 3):
			var a := ordre[t]
			var b := ordre[t + 1]
			var c := ordre[t + 2]
			if (large.has_point(sommets[a]) and large.has_point(sommets[b]) and large.has_point(sommets[c])) == dedans:
				gardes.append_array([a, b, c])
		if gardes.is_empty():
			continue
		tableaux[Mesh.ARRAY_INDEX] = gardes
		resultat.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, tableaux)
		resultat.surface_set_material(resultat.get_surface_count() - 1, maillage.surface_get_material(s))
	return resultat


## [param maillage] en deux : les triangles qui touchent [param ici] (repère du maillage),
## puis les autres. Rien n'est coupé : retirer() ne parcourt ensuite que les premiers.
static func separer(maillage: Mesh, ici: AABB) -> Array[ArrayMesh]:
	var deux: Array[ArrayMesh] = [ArrayMesh.new(), ArrayMesh.new()]
	for s in maillage.get_surface_count():
		var tableaux := maillage.surface_get_arrays(s)
		var sommets: PackedVector3Array = tableaux[Mesh.ARRAY_VERTEX]
		var indices = tableaux[Mesh.ARRAY_INDEX]
		var ordre: PackedInt32Array = indices if indices != null else PackedInt32Array(range(sommets.size()))
		var parts: Array[PackedInt32Array] = [PackedInt32Array(), PackedInt32Array()]
		for t in range(0, ordre.size(), 3):
			var a := sommets[ordre[t]]
			var etendue := AABB(a, Vector3.ZERO).expand(sommets[ordre[t + 1]]).expand(sommets[ordre[t + 2]])
			parts[0 if etendue.grow(0.001).intersects(ici) else 1].append_array([ordre[t], ordre[t + 1], ordre[t + 2]])
		for i in 2:
			if not parts[i].is_empty():
				tableaux[Mesh.ARRAY_INDEX] = parts[i]
				deux[i].add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, tableaux)
				deux[i].surface_set_material(deux[i].get_surface_count() - 1, maillage.surface_get_material(s))
	return deux


## Une boîte, vue par [param vers] (du repère de la boîte à celui du maillage).
static func boite(ici: AABB, vers := Transform3D.IDENTITY) -> Array:
	var plans := []
	for axe in 3:
		var normale := Vector3.ZERO
		normale[axe] = 1.0
		plans.append(vers * Plane(normale, ici.end[axe]))
		plans.append(vers * Plane(-normale, -ici.position[axe]))
	return plans


## Un contour convexe (dans le sens des aiguilles ou non), tiré de [param debut] à
## [param fin] le long de [param axe]. Ses points sont dans le plan perpendiculaire.
static func prisme(contour: PackedVector3Array, axe: Vector3, debut: float, fin: float,
		vers := Transform3D.IDENTITY) -> Array:
	var centre := Vector3.ZERO
	for point in contour:
		centre += point / contour.size()
	var plans := [vers * Plane(axe, fin), vers * Plane(-axe, -debut)]
	for i in contour.size():
		var a := contour[i]
		var normale := (contour[(i + 1) % contour.size()] - a).cross(axe).normalized()
		if normale.dot(a - centre) < 0.0:
			normale = -normale
		plans.append(vers * Plane(normale, a))
	return plans


# Les morceaux (polygones convexes) d'un triangle qui dépassent des volumes.
static func _hors_des_volumes(triangle: PackedVector3Array, volumes: Array[Array]) -> Array[PackedVector3Array]:
	var morceaux: Array[PackedVector3Array] = [triangle]
	for plans in volumes:
		var gardes: Array[PackedVector3Array] = []
		for morceau in morceaux:
			if not _se_touchent(morceau, plans):
				gardes.append(morceau)
				continue
			# Face après face : ce qui est dehors est gardé, le reste continue.
			var reste := morceau
			for plan: Plane in plans:
				if reste.size() < 3:
					break
				var dehors := Geometry3D.clip_polygon(reste, -plan)
				if dehors.size() >= 3:
					gardes.append(dehors)
				reste = Geometry3D.clip_polygon(reste, plan)
		morceaux = gardes
	return morceaux


# Faux si une face du volume a tout le morceau de l'autre côté. Une face posée
# juste dessus compte comme touchée.
static func _se_touchent(points: PackedVector3Array, plans: Array) -> bool:
	for plan: Plane in plans:
		var devant := true
		for p in points:
			devant = devant and plan.distance_to(p) > 0.0001
		if devant:
			return false
	return true
