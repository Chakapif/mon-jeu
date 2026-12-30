extends RefCounted
## terrain.gd — Le vrai sol sous une zone, quand ce n'est pas une dalle plate. Mesuré une
## fois, à l'annonce, puis lu par les shaders (annonces/relief.gdshaderinc).

const POINTS_MAX := 48  # par côté ; un tous les mètres environ


## De quoi le mesurer par des rayons vers le bas, à donner à « relief » (effet_zone.gd).
static func du_monde(quelqu_un: Node3D, masque := 1, portee_m := 8.0) -> Callable:
	var espace := quelqu_un.get_world_3d().direct_space_state
	return func(ou: Vector3) -> float:
		var rayon := PhysicsRayQueryParameters3D.create(ou + Vector3.UP * portee_m, ou + Vector3.DOWN * portee_m, masque)
		var touche := espace.intersect_ray(rayon)
		return ou.y if touche.is_empty() else float(touche["position"].y)


## Une petite image des hauteurs et son cadre, sous les noms que lisent les shaders.
## [param hauteur] : Callable(point du repère de la zone) -> hauteur dans ce repère.
static func lever(morceaux: Array, hauteur: Callable) -> Dictionary:
	var cadre := AABB(morceaux[0][0], Vector3.ZERO)
	for morceau: PackedVector3Array in morceaux:
		for point in morceau:
			cadre = cadre.expand(point)
	cadre = cadre.grow(1.0)
	var large := clampi(ceili(cadre.size.x), 2, POINTS_MAX)
	var long := clampi(ceili(cadre.size.z), 2, POINTS_MAX)
	var carte := Image.create_empty(large, long, false, Image.FORMAT_RH)
	for x in large:
		for z in long:
			var ici := cadre.position + Vector3((x + 0.5) / large * cadre.size.x, 0.0, (z + 0.5) / long * cadre.size.z)
			carte.set_pixel(x, z, Color(hauteur.call(ici), 0.0, 0.0))
	return {"relief": ImageTexture.create_from_image(carte),
		"relief_cadre": Vector4(cadre.position.x, cadre.position.z, cadre.size.x, cadre.size.z)}
