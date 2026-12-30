extends RefCounted
## =============================================================================
## eau_des_chemins.gd — L'eau profonde, à part dans la carte des chemins
## =============================================================================
## Un ennemi à pied nage moins vite qu'il ne court (nage.gd). Godot sait rendre une région
## plus chère à traverser (« travel_cost »), mais il calcule la terre et le fond du lac
## d'un seul tenant : on coupe ici la carte à la profondeur où il commence à nager. Les
## deux morceaux gardent les mêmes sommets sur la rive, et Godot les raccorde seul.
## Employé par navigation_ennemis.gd.

const Nage := preload("res://scripts/nage.gd")
## Un sommet à moins de ça de la limite est dessus (m) : pas de triangle minuscule.
const SUR_LA_LIMITE := 0.05


## L'eau profonde de [param carte] : {niveau, cout, mouille}. « niveau » : la hauteur du fond
## où l'on commence à nager ; « mouille » : (point) -> vrai s'il a de l'eau au-dessus de lui,
## car une cave plus basse que le lac est au sec. {} : pas d'eau, ou elle ne ralentit pas.
static func de_la_carte(carte: Node) -> Dictionary:
	var cout := Nage.cout_pour_un_ennemi()
	var eau := carte.get_node_or_null("Terrain/Eau") as MeshInstance3D
	if cout <= 1.0 or eau == null or eau.mesh == null:
		return {}
	var surface := eau.mesh.generate_triangle_mesh()  # Godot le garde : le même que nage.gd
	if surface == null:
		return {}
	var haut := eau.to_global(eau.mesh.get_aabb().end).y
	return {
		"niveau": haut - Catalogue.reglage("nage_profondeur_m"),
		"cout": cout,
		"mouille": func(point: Vector3) -> bool: return not surface.intersect_ray(eau.to_local(point), Vector3.UP).is_empty(),
	}


## Coupe [param carte] à la hauteur [param niveau] : {terre, eau, rive}. « rive » : les
## numéros des sommets sur la limite. Les sommets sont les mêmes dans les deux morceaux.
static func separer(carte: NavigationMesh, niveau: float, mouille: Callable) -> Dictionary:
	var sommets := carte.get_vertices()
	var cotes := PackedInt32Array()  # -1 : plus bas que la limite, 1 : plus haut, 0 : dessus
	for sommet in sommets:
		var ecart := sommet.y - niveau
		cotes.append(0 if absf(ecart) < SUR_LA_LIMITE else int(signf(ecart)))
	var terre: Array[PackedInt32Array] = []
	var eau: Array[PackedInt32Array] = []
	var coupures := {}  # [petit, grand] -> le sommet ajouté sur cette arête
	for i in carte.get_polygon_count():
		var polygone := carte.get_polygon(i)
		var plus_bas := false
		var plus_haut := false
		for sommet in polygone:
			plus_bas = plus_bas or cotes[sommet] < 0
			plus_haut = plus_haut or cotes[sommet] > 0
		if not plus_bas:
			terre.append(polygone)
		elif not plus_haut:
			(eau if mouille.call(_milieu(sommets, polygone)) else terre).append(polygone)
		else:
			for k in range(1, polygone.size() - 1):
				_couper(PackedInt32Array([polygone[0], polygone[k], polygone[k + 1]]),
					sommets, cotes, niveau, coupures, mouille, terre, eau)
	var rive := {}
	for i in cotes.size():
		if cotes[i] == 0:
			rive[i] = true
	return {"terre": _morceau(carte, sommets, terre), "eau": _morceau(carte, sommets, eau), "rive": rive}


# Un triangle, en deux s'il traverse la limite. Son voisin coupe la même arête au même point.
static func _couper(triangle: PackedInt32Array, sommets: PackedVector3Array, cotes: PackedInt32Array,
		niveau: float, coupures: Dictionary, mouille: Callable,
		terre: Array[PackedInt32Array], eau: Array[PackedInt32Array]) -> void:
	if cotes[triangle[0]] >= 0 and cotes[triangle[1]] >= 0 and cotes[triangle[2]] >= 0:
		terre.append(triangle)
		return
	var haut := PackedInt32Array()
	var bas := PackedInt32Array()
	for k in 3:
		var a := triangle[k]
		var b := triangle[(k + 1) % 3]
		if cotes[a] >= 0:
			haut.append(a)
		if cotes[a] <= 0:
			bas.append(a)
		if cotes[a] * cotes[b] < 0:
			var arete := Vector2i(mini(a, b), maxi(a, b))
			if not coupures.has(arete):
				var de := sommets[arete.x]
				var vers := sommets[arete.y]
				coupures[arete] = sommets.size()
				sommets.append(de.lerp(vers, (niveau - de.y) / (vers.y - de.y)))
				cotes.append(0)
			haut.append(coupures[arete])
			bas.append(coupures[arete])
	if haut.size() >= 3:
		terre.append(haut)
	if bas.size() >= 3:
		(eau if mouille.call(_milieu(sommets, bas)) else terre).append(bas)


static func _milieu(sommets: PackedVector3Array, polygone: PackedInt32Array) -> Vector3:
	var somme := Vector3.ZERO
	for sommet in polygone:
		somme += sommets[sommet]
	return somme / polygone.size()


static func _morceau(carte: NavigationMesh, sommets: PackedVector3Array, polygones: Array[PackedInt32Array]) -> NavigationMesh:
	var morceau := carte.duplicate() as NavigationMesh
	morceau.clear()
	morceau.set_vertices(sommets)
	for polygone in polygones:
		morceau.add_polygon(polygone)
	return morceau
