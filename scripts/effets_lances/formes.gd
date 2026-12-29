extends RefCounted
## =============================================================================
## formes.gd — Les formes communes des objets lancés : caillou, brin, bouffées
## =============================================================================
## MultiMesh de Godot : cinquante cailloux en un seul dessin. Le mouvement est dans
## les shaders, pas dans des CPUParticles3D : elles ne savent ni se poser au sol, ni
## faire un front qui s'arrête partout au bord exact de la zone.


## Une pierre ou une motte irrégulière, d'un mètre environ : 80 faces.
static func caillou() -> ArrayMesh:
	var hasard := RandomNumberGenerator.new()
	hasard.seed = 5
	# Un icosaèdre dont chaque face est coupée en quatre, puis bosselé.
	var or_ := (1.0 + sqrt(5.0)) / 2.0
	var coins: Array[Vector3] = []
	for c: Vector3 in [Vector3(-1, or_, 0), Vector3(1, or_, 0), Vector3(-1, -or_, 0), Vector3(1, -or_, 0),
			Vector3(0, -1, or_), Vector3(0, 1, or_), Vector3(0, -1, -or_), Vector3(0, 1, -or_),
			Vector3(or_, 0, -1), Vector3(or_, 0, 1), Vector3(-or_, 0, -1), Vector3(-or_, 0, 1)]:
		coins.append(c.normalized())
	var faces := [0, 11, 5, 0, 5, 1, 0, 1, 7, 0, 7, 10, 0, 10, 11, 1, 5, 9, 5, 11, 4, 11, 10, 2, 10, 7, 6,
		7, 1, 8, 3, 9, 4, 3, 4, 2, 3, 2, 6, 3, 6, 8, 3, 8, 9, 4, 9, 5, 2, 4, 11, 6, 2, 10, 8, 6, 7, 9, 8, 1]
	var fines := []
	for i in range(0, faces.size(), 3):
		var a := coins[faces[i]]
		var b := coins[faces[i + 1]]
		var c := coins[faces[i + 2]]
		var ab := (a + b).normalized()
		var bc := (b + c).normalized()
		var ca := (c + a).normalized()
		fines += [a, ab, ca, ab, b, bc, ca, bc, c, ab, bc, ca]
	var bosses := {}
	return _facettes(fines.map(func(p: Vector3) -> Vector3:
		var cle := p.snapped(Vector3.ONE * 0.01)
		if not bosses.has(cle):
			bosses[cle] = hasard.randf_range(0.36, 0.58)
		return p * bosses[cle]), 0.45)


## Un brin d'herbe d'un mètre, plié en son milieu.
static func brin() -> ArrayMesh:
	var bas := [Vector3(-0.055, 0, -0.5), Vector3(0.055, 0, -0.5)]
	var milieu := [Vector3(-0.045, 0.10, 0.0), Vector3(0.045, 0.10, 0.0)]
	var bout := Vector3(0.0, 0.02, 0.5)
	return _facettes([bas[0], milieu[0], bas[1], bas[1], milieu[0], milieu[1], milieu[0], bout, milieu[1]])


## Une esquille de verre ou de glace.
static func eclat() -> ArrayMesh:
	var a := Vector3(-0.32, 0.0, -0.4)
	var b := Vector3(0.28, 0.03, -0.25)
	var c := Vector3(0.05, 0.0, 0.55)
	var haut := Vector3(0.02, 0.13, -0.05)
	return _facettes([a, haut, b, b, haut, c, c, haut, a, a, b, c])


# Des triangles tournés vers le dehors, à faces nettes ; [param doux] (0 à 1) arrondit
# leur lumière. L'image s'y pose à plat.
static func _facettes(points: Array, doux := 0.0) -> ArrayMesh:
	var centre := Vector3.ZERO
	for p: Vector3 in points:
		centre += p / points.size()
	var outil := SurfaceTool.new()
	outil.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(0, points.size(), 3):
		var face: Array = points.slice(i, i + 3)
		var normale := ((face[2] - face[0]) as Vector3).cross(face[1] - face[0]).normalized()
		if normale.dot(face[0] - centre) < 0.0:
			face = [face[0], face[2], face[1]]  # Godot : l'endroit tourne comme une montre
			normale = -normale
		for p: Vector3 in face:
			outil.set_normal(normale.lerp((p - centre).normalized(), doux).normalized())
			outil.set_uv(Vector2(p.x + p.y * 0.5, p.z + p.y * 0.5) * 2.0)
			outil.add_vertex(p)
	return outil.commit()


## [param quoi] : une ligne par exemplaire, {place, base, vers (Vector3), retard, teinte}.
static func nuee(maille: Mesh, matiere: Material, quoi: Array[Dictionary], portee: float) -> MultiMeshInstance3D:
	var groupe := MultiMesh.new()
	groupe.transform_format = MultiMesh.TRANSFORM_3D
	groupe.use_custom_data = true
	groupe.use_colors = true
	groupe.mesh = maille
	groupe.instance_count = quoi.size()
	for i in quoi.size():
		var un := quoi[i]
		var vers: Vector3 = un["vers"]
		groupe.set_instance_transform(i, Transform3D(Basis.from_scale(un["base"]), un["place"]))
		groupe.set_instance_custom_data(i, Color(vers.x, vers.y, vers.z, un["retard"]))
		groupe.set_instance_color(i, un["teinte"])
	# Le shader déplace tout : sans cette boîte, Godot croirait l'effet hors champ.
	groupe.custom_aabb = AABB(Vector3(-portee, -portee, -portee), Vector3.ONE * portee * 2.0)
	var forme := MultiMeshInstance3D.new()
	forme.multimesh = groupe
	forme.material_override = matiere
	forme.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return forme


## La place n° [param i] de [param combien], semées également dans un rond (0 à 1) :
## le tournesol, sans trou ni paquet.
static func semis(i: int, combien: int) -> Vector2:
	return Vector2.from_angle(i * 2.39996) * sqrt((i + 0.5) / combien)
