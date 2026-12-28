extends RefCounted
## =============================================================================
## fissures.gd — Des traits sombres sur les deux faces d'un mur
## =============================================================================
## Pour un mur du château (mur_cassable.gd) et un mur de la maison (maison_attaquee.gd).
## Le mur est vu de face : x le long, y en hauteur, son axe en z = 0.

const COULEUR := Color(0.03, 0.035, 0.04)
const TRAITS := 7
const MORCEAUX := 5


## Les traits partent de [param depart] et descendent en éventail, sans sortir de
## [param bornes]. [param longueur] : 1 pour des morceaux de 35 à 80 cm. [param epaisseur] :
## de l'axe du mur à une face, selon la hauteur.
static func tracer(hasard: RandomNumberGenerator, depart: Vector2, bornes: Rect2, longueur: float,
		epaisseur: Callable) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for face: float in [1.0, -1.0]:
		for i in TRAITS:
			var angle := lerpf(-PI * 0.95, -PI * 0.05, float(i) / (TRAITS - 1)) + hasard.randf_range(-0.15, 0.15)
			var ici := depart
			var large := 0.11
			for k in MORCEAUX:
				var suite := ici + Vector2(cos(angle), sin(angle)) * hasard.randf_range(0.35, 0.8) * longueur
				suite = suite.clamp(bornes.position, bornes.end)
				var travers := (suite - ici).orthogonal().normalized() * large / 2.0
				var fin := large * 0.7
				for p: Vector2 in [ici - travers, ici + travers, suite + travers * 0.7,
						ici - travers, suite + travers * 0.7, suite - travers * 0.7]:
					st.set_normal(Vector3(0, 0, face))
					st.add_vertex(Vector3(p.x, p.y, face * (float(epaisseur.call(p.y)) + 0.02)))
				ici = suite
				large = fin
				angle += hasard.randf_range(-0.7, 0.7)
	var piece := MeshInstance3D.new()
	piece.name = "Fissures"
	piece.mesh = st.commit()
	var matiere := StandardMaterial3D.new()
	matiere.albedo_color = COULEUR
	matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	matiere.cull_mode = BaseMaterial3D.CULL_DISABLED
	piece.material_override = matiere
	piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return piece
