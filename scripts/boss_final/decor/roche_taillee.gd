extends RefCounted
## =============================================================================
## roche_taillee.gd — Un éclat de roche : des cassures planes, jamais deux pareilles
## =============================================================================
## On coupe un bloc par des plans tirés au hasard, comme une pierre se fend. La graine donne
## toujours le même éclat. Sert aux éclats d'une chute et à la barrière du néant.

const COUPES := 15
const SOMBRE := 6.5    # la photo de la roche est presque noire : ce facteur la ramène à la couleur demandée
const ROCHE := preload("res://assets/boss_final/neant/roche.webp")
const RELIEF := preload("res://assets/boss_final/neant/roche_relief.webp")


## Un éclat d'environ [param taille] m, allongé vers le haut.
static func maille(graine: int, taille: float, allonge := 1.7) -> ArrayMesh:
	var hasard := RandomNumberGenerator.new()
	hasard.seed = graine
	var plans: Array[Plane] = []
	for i in COUPES:
		# Répartis tout autour, puis bousculés : l'éclat est fermé, mais jamais régulier.
		var haut := 1.0 - 2.0 * (i + 0.5) / COUPES
		var tour := i * 2.39996 + hasard.randf_range(-0.5, 0.5)
		var sens := Vector3(sqrt(1.0 - haut * haut) * cos(tour), haut + hasard.randf_range(-0.25, 0.25), sqrt(1.0 - haut * haut) * sin(tour))
		plans.append(Plane(sens.normalized(), hasard.randf_range(0.26, 0.5)))
	var etire := Vector3(1.0, allonge, hasard.randf_range(0.55, 0.85)) * taille
	var coins := Geometry3D.compute_convex_mesh_points(plans)
	var points := PackedVector3Array()
	var normales := PackedVector3Array()
	for plan: Plane in plans:
		var face := _face(coins, plan)
		if face.size() < 3:
			continue
		var normale := (plan.normal / etire).normalized()
		for i in range(1, face.size() - 1):
			for coin: Vector3 in [face[0], face[i], face[i + 1]]:
				points.append(coin * etire)
				normales.append(normale)
	var tableaux := []
	tableaux.resize(Mesh.ARRAY_MAX)
	tableaux[Mesh.ARRAY_VERTEX] = points
	tableaux[Mesh.ARRAY_NORMAL] = normales
	var maillage := ArrayMesh.new()
	maillage.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, tableaux)
	return maillage


# Les coins de cette cassure, dans le sens des aiguilles d'une montre vus de dehors.
static func _face(coins: PackedVector3Array, plan: Plane) -> Array:
	var face: Array = []
	for coin: Vector3 in coins:
		if absf(plan.distance_to(coin)) < 0.0005 and not face.any(func(autre: Vector3) -> bool: return autre.distance_to(coin) < 0.0005):
			face.append(coin)
	if face.size() < 3:
		return face
	var milieu: Vector3 = face.reduce(func(somme: Vector3, coin: Vector3) -> Vector3: return somme + coin, Vector3.ZERO) / face.size()
	var x: Vector3 = (face[0] - milieu).normalized()
	var y := plan.normal.cross(x)
	face.sort_custom(func(a: Vector3, b: Vector3) -> bool:
		return atan2((a - milieu).dot(y), (a - milieu).dot(x)) > atan2((b - milieu).dot(y), (b - milieu).dot(x)))
	return face


## La roche noire du dessous de la dalle, pour de petits éclats.
static func matiere(couleur: Color) -> StandardMaterial3D:
	var pierre := StandardMaterial3D.new()
	pierre.albedo_color = Color(couleur.r * SOMBRE, couleur.g * SOMBRE, couleur.b * SOMBRE)
	pierre.albedo_texture = ROCHE
	pierre.normal_enabled = true
	pierre.normal_texture = RELIEF
	pierre.uv1_triplanar = true
	pierre.uv1_scale = Vector3.ONE * 1.6
	pierre.roughness = 0.95
	pierre.metallic_specular = 0.2
	return pierre
