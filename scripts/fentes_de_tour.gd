extends RefCounted
## =============================================================================
## fentes_de_tour.gd — Des fentes qui montent sur les quatre faces d'une tour
## =============================================================================
## Pour la tour d'un mur cassable (mur_cassable.gd) : à chaque coup, elles partent du pied et
## montent plus haut. Elles se posent sur le vrai modèle, quelle que soit sa forme, par un
## rayon tiré vers sa pierre : une tour ronde, élargie au pied ou carrée convient.

const PAR_FACE := 3
const DEBUT := 0.35     # part de la hauteur atteinte par les fentes les plus basses
const AU_RAS := 0.025   # m devant la pierre
const CREUX := Color(0.13, 0.115, 0.1)  # le fond d'une fente, jamais noir
const ARETE := Color(0.78, 0.74, 0.68)   # son bord éclaté, plus clair que le mur


## Dans le repère de [param pan]. [param modeles] : modèle -> son maillage entier ;
## [param tour] : "pied" et "zone" (mur_cassable.gd) ; [param courtine] : la hauteur du mur,
## qui cache le bas de deux faces ; [param part] : les coups déjà pris, de 0 à 1.
static func tracer(pan: Node3D, modeles: Dictionary, tour: Dictionary, courtine: float, part: float,
		graine: int) -> MeshInstance3D:
	var cibles := []
	for modele: MeshInstance3D in modeles:
		var maille := (modeles[modele] as Mesh).generate_triangle_mesh()
		if maille != null:
			cibles.append([maille, pan.global_transform.affine_inverse() * modele.global_transform])
	var pied: Vector2 = tour["pied"]
	var haut: float = (tour["zone"] as AABB).end.y * lerpf(DEBUT, 0.92, part)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for face in 4:
		var devant := Vector3.BACK.rotated(Vector3.UP, face * PI / 2.0)
		var travers := Vector3.UP.cross(devant)
		var de_cote := face % 2 == 1
		var demi := pied.y if de_cote else pied.x
		var bas := courtine + 0.2 if de_cote else 0.1
		if bas > haut - 0.5:
			continue
		for i in PAR_FACE:
			# La même graine à chaque coup : les fentes d'avant restent, et s'allongent.
			var hasard := RandomNumberGenerator.new()
			hasard.seed = hash([graine, face, i])
			var x := (float(i) + hasard.randf_range(0.2, 0.8)) / PAR_FACE * 2.0 - 1.0
			var jusque := lerpf(bas, haut, hasard.randf_range(0.6, 1.0))
			_monter(st, hasard, cibles, devant, travers, Vector2(x * demi * 0.85, bas), PI / 2.0, jusque, demi * 0.92,
				hasard.randf_range(0.05, 0.085) * (0.6 + 0.9 * part), 2)
	var piece := MeshInstance3D.new()
	piece.name = "FentesDeLaTour"
	piece.mesh = st.commit()
	var matiere := StandardMaterial3D.new()
	matiere.vertex_color_use_as_albedo = true
	matiere.vertex_color_is_srgb = true
	matiere.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	matiere.roughness = 1.0
	matiere.metallic_specular = 0.0
	matiere.cull_mode = BaseMaterial3D.CULL_DISABLED
	piece.material_override = matiere
	piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return piece


# Une fente et ses branches, à plat sur sa face, puis posée sur la pierre.
static func _monter(st: SurfaceTool, hasard: RandomNumberGenerator, cibles: Array, devant: Vector3, travers: Vector3,
		depart: Vector2, cap_voulu: float, jusque: float, bord: float, large: float, branches: int) -> void:
	var points := PackedVector2Array([depart])
	var cap := cap_voulu
	while points[-1].y < jusque and points.size() < 60:
		cap = lerpf(cap, cap_voulu, 0.45) + hasard.randf_range(-0.8, 0.8)
		var suite := points[-1] + Vector2(cos(cap), sin(cap)) * hasard.randf_range(0.14, 0.4)
		if absf(suite.x) > bord or suite.y < depart.y - 0.3:
			break
		points.append(suite)
		if branches > 0 and hasard.randf() < 0.17:
			var de_cote := 1.0 if hasard.randf() < 0.5 else -1.0
			_monter(st, hasard, cibles, devant, travers, suite, cap + de_cote * hasard.randf_range(0.5, 1.0),
				suite.y + (jusque - suite.y) * 0.5, bord, large * 0.6, branches - 1)
	var poses: Array[Array] = []  # [place, face de la pierre], ou [] là où il n'y en a pas
	for point in points:
		poses.append(_sur_la_pierre(cibles, devant, travers * point.x + Vector3.UP * point.y))
	var efface := Color(CREUX, 0.0)
	# De travers, en largeurs de fente : la pierre abîmée autour, l'arête éclatée, le creux.
	var bandes := [[-1.8, 0.0, efface, Color(CREUX, 0.45)], [0.0, 1.8, Color(CREUX, 0.45), efface],
		[0.4, 1.0, Color(ARETE, 0.6), Color(ARETE, 0.2)], [-0.5, 0.5, Color(CREUX, 0.95), Color(CREUX, 0.95)]]
	for k in points.size() - 1:
		if poses[k].is_empty() or poses[k + 1].is_empty():
			continue
		var a: Vector3 = poses[k][0]
		var b: Vector3 = poses[k + 1][0]
		if a.distance_to(b) > 0.9:
			continue  # elle passerait dans le vide, du mur à la galerie
		var normale: Vector3 = poses[k][1]
		var cote := normale.cross((b - a).normalized()).normalized()
		var la := large * (1.0 - 0.75 * float(k) / points.size())
		var lb := large * (1.0 - 0.75 * float(k + 1) / points.size())
		st.set_normal(normale)
		for bande: Array in bandes:
			var coins := [[a + cote * la * bande[0], bande[2]], [a + cote * la * bande[1], bande[3]],
				[b + cote * lb * bande[1], bande[3]], [b + cote * lb * bande[0], bande[2]]]
			for c: int in [0, 1, 2, 0, 2, 3]:
				st.set_color(coins[c][1])
				st.add_vertex(coins[c][0])


static func _sur_la_pierre(cibles: Array, devant: Vector3, point: Vector3) -> Array:
	var trouve := []
	var depart := point + devant * 12.0
	for cible: Array in cibles:
		var ou: Transform3D = cible[1]
		var vers := ou.affine_inverse()
		var touche: Dictionary = (cible[0] as TriangleMesh).intersect_ray(vers * depart, (vers.basis * -devant).normalized())
		if touche.is_empty():
			continue
		var ici := ou * (touche["position"] as Vector3)
		if trouve.is_empty() or ici.distance_squared_to(depart) < (trouve[0] as Vector3).distance_squared_to(depart):
			var normale := (ou.basis * (touche["normal"] as Vector3)).normalized()
			trouve = [ici, normale if normale.dot(devant) > 0.0 else -normale]
	if not trouve.is_empty():
		trouve[0] += (trouve[1] as Vector3) * AU_RAS
	return trouve
