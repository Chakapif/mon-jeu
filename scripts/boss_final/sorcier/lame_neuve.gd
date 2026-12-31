extends RefCounted
## =============================================================================
## lame_neuve.gd — Une vraie lame pour l'épée du Sorcier, à la place de celle du modèle
## =============================================================================
##     LameNeuve.forger(maille, fiche["lame_neuve"])
## Le modèle n'a qu'une plaque plate. Sa garde et sa poignée restent ; au-dessus de la garde,
## une lame longue et étroite : deux fils, une arête de chaque côté, une gouttière au milieu,
## une pointe. Elle tient à la même main, avec le même poids : les gestes ne changent pas, et
## l'armure brisée la casse comme avant (armure_brisee.gd). Ses couleurs : « matieres / lame »
## de corps_sorcier.json. Forme provisoire, faite ici, en attendant un vrai modèle.

const AU_DESSUS := 0.002  # mètres : rien de l'ancienne lame ne dépasse de la garde


## Remplace la lame de [param maille] (la pièce « lame » du modèle, au repos : elle pointe vers +Z).
static func forger(maille: MeshInstance3D, reglages: Dictionary) -> void:
	var vieille := maille.mesh.surface_get_arrays(0)
	var points: PackedVector3Array = vieille[Mesh.ARRAY_VERTEX]
	var garde := float(reglages["garde_z"])
	# L'axe de l'ancienne lame, sa pointe, et la main qui la tient.
	var bas := Vector2(INF, INF)
	var haut := Vector2(-INF, -INF)
	var pointe := garde
	for p in points:
		if p.z > garde:
			bas = Vector2(minf(bas.x, p.x), minf(bas.y, p.y))
			haut = Vector2(maxf(haut.x, p.x), maxf(haut.y, p.y))
			pointe = maxf(pointe, p.z)
	var axe := (bas + haut) / 2.0
	var os: PackedInt32Array = vieille[Mesh.ARRAY_BONES]
	var poids: PackedFloat32Array = vieille[Mesh.ARRAY_WEIGHTS]
	var par_point := os.size() / points.size()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_skin_weight_count(SurfaceTool.SKIN_8_WEIGHTS if par_point == 8 else SurfaceTool.SKIN_4_WEIGHTS)
	var la_main := os.slice(0, par_point)
	var tout_le_poids := poids.slice(0, par_point)
	# La garde et la poignée : les triangles de l'ancienne pièce tout entiers sous la garde.
	_garder_la_garde(st, vieille, garde + AU_DESSUS)
	# La nouvelle lame.
	var uv_lame := _uv_moyen(vieille, garde)
	var demi := float(reglages["largeur_m"]) / 2.0
	var epais := float(reglages["epaisseur_m"]) / 2.0
	var depart := garde - float(reglages["dans_la_garde_m"])
	var bout := pointe + float(reglages["plus_long_m"])
	var pas := int(reglages["sections"])
	var gouttiere := float(reglages["gouttiere"])
	var effilee := float(reglages["pointe"])
	var sections: Array[PackedVector3Array] = []
	for i in pas + 1:
		var t := float(i) / pas
		var z := lerpf(depart, bout, t)
		var large := demi * (1.0 - 0.25 * t)  # elle s'affine vers la pointe
		if t > 1.0 - effilee:
			large *= (1.0 - t) / effilee
		var creux := gouttiere if t < 0.72 else gouttiere * maxf(0.0, (0.82 - t) / 0.1)
		sections.append(_coupe(axe, z, maxf(large, 0.0005), epais * (1.0 - 0.5 * t), creux))
	for i in pas:
		var a := sections[i]
		var b := sections[i + 1]
		for k in a.size():
			var k2 := (k + 1) % a.size()
			# Dans le sens des aiguilles d'une montre vu du dehors : la face que Godot dessine.
			_face(st, [a[k], b[k2], a[k2]], uv_lame, la_main, tout_le_poids)
			_face(st, [a[k], b[k], b[k2]], uv_lame, la_main, tout_le_poids)
	st.generate_tangents()
	var neuve := st.commit()
	neuve.surface_set_material(0, maille.mesh.surface_get_material(0))
	maille.mesh = neuve
	Punitions.noter("l'épée du Sorcier : lame neuve de %.2f m sur %.3f m (modèle de 2 m)" % [bout - garde, demi * 2.0])


# Le tour de la lame à cette hauteur, dans l'ordre : fil droit, arête du dessus, gouttière,
# arête du dessus, fil gauche, et de même dessous. Vue de bout, un losange creusé au milieu.
static func _coupe(axe: Vector2, z: float, demi: float, epais: float, creux: float) -> PackedVector3Array:
	var profil := [
		Vector2(demi, 0.0), Vector2(demi * 0.42, epais), Vector2(demi * 0.18, epais * 0.92),
		Vector2(0.0, epais * (1.0 - creux)), Vector2(-demi * 0.18, epais * 0.92), Vector2(-demi * 0.42, epais),
		Vector2(-demi, 0.0), Vector2(-demi * 0.42, -epais), Vector2(-demi * 0.18, -epais * 0.92),
		Vector2(0.0, -epais * (1.0 - creux)), Vector2(demi * 0.18, -epais * 0.92), Vector2(demi * 0.42, -epais)]
	var tour := PackedVector3Array()
	for p: Vector2 in profil:
		tour.append(Vector3(axe.x + p.x, axe.y + p.y, z))
	return tour


# Une face plate : les arêtes se voient, c'est ce qui lui donne son volume.
static func _face(st: SurfaceTool, coins: Array, uv: Vector2, os: PackedInt32Array, poids: PackedFloat32Array) -> void:
	var normale: Vector3 = (coins[2] - coins[0]).cross(coins[1] - coins[0])
	if normale.length_squared() < 1e-14:
		return
	normale = normale.normalized()
	for coin: Vector3 in coins:
		st.set_normal(normale)
		st.set_uv(uv + Vector2(coin.x, coin.z) * 0.05)  # un peu de la texture de l'ancienne lame : ses rayures
		st.set_bones(os)
		st.set_weights(poids)
		st.add_vertex(coin)


static func _garder_la_garde(st: SurfaceTool, vieille: Array, sous: float) -> void:
	var points: PackedVector3Array = vieille[Mesh.ARRAY_VERTEX]
	var normales: PackedVector3Array = vieille[Mesh.ARRAY_NORMAL]
	var uvs: PackedVector2Array = vieille[Mesh.ARRAY_TEX_UV]
	var os: PackedInt32Array = vieille[Mesh.ARRAY_BONES]
	var poids: PackedFloat32Array = vieille[Mesh.ARRAY_WEIGHTS]
	var par_point := os.size() / points.size()
	var indices: PackedInt32Array = vieille[Mesh.ARRAY_INDEX]
	if indices.is_empty():
		indices = PackedInt32Array(range(points.size()))
	for i in range(0, indices.size(), 3):
		var trois := [indices[i], indices[i + 1], indices[i + 2]]
		if trois.any(func(n: int) -> bool: return points[n].z > sous):
			continue
		for n: int in trois:
			st.set_normal(normales[n])
			st.set_uv(uvs[n])
			st.set_bones(os.slice(n * par_point, (n + 1) * par_point))
			st.set_weights(poids.slice(n * par_point, (n + 1) * par_point))
			st.add_vertex(points[n])


static func _uv_moyen(vieille: Array, garde: float) -> Vector2:
	var points: PackedVector3Array = vieille[Mesh.ARRAY_VERTEX]
	var uvs: PackedVector2Array = vieille[Mesh.ARRAY_TEX_UV]
	var somme := Vector2.ZERO
	var combien := 0
	for i in points.size():
		if points[i].z > garde:
			somme += uvs[i]
			combien += 1
	return somme / maxi(combien, 1)
