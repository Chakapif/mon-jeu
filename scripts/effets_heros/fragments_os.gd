extends RefCounted
## =============================================================================
## fragments_os.gd — Quatre vrais morceaux d'os cassé, dans un seul maillage
## =============================================================================
## Esquille, bout de côte, morceau d'articulation, éclat massif : des tubes irréguliers à
## facettes, longs d'un mètre sur X. Le shader n'en garde qu'un par grain (COLOR.r : son
## numéro, sur 3) : quatre formes, un seul dessin. COLOR.g : 1 sur une cassure, plus brune.
## Tous volent dans effets_os.gd : ceux des coups du héros comme ceux des morts.

const DESSIN := preload("res://scripts/effets_heros/fragments_os.gdshader")
const COTES := 5
## Pour chacune, d'un bout à l'autre : [le long, en travers, rayon].
const FORMES := [
	[[-0.5, 0.0, 0.015], [-0.2, 0.02, 0.07], [0.12, 0.0, 0.085], [0.36, -0.02, 0.05], [0.5, 0.0, 0.02]],
	[[-0.5, -0.16, 0.05], [-0.24, 0.02, 0.06], [0.04, 0.08, 0.055], [0.3, 0.0, 0.05], [0.5, -0.15, 0.03]],
	[[-0.5, 0.0, 0.1], [-0.4, 0.02, 0.21], [-0.2, 0.0, 0.17], [0.1, 0.0, 0.09], [0.5, 0.03, 0.07]],
	[[-0.4, 0.0, 0.08], [-0.2, 0.04, 0.24], [0.1, -0.03, 0.27], [0.4, 0.0, 0.11]],
]

static var _maille: ArrayMesh


static func maille() -> ArrayMesh:
	if _maille != null:
		return _maille
	var hasard := RandomNumberGenerator.new()
	hasard.seed = 41
	var outil := SurfaceTool.new()
	outil.begin(Mesh.PRIMITIVE_TRIANGLES)
	outil.set_smooth_group(-1)
	for forme in FORMES.size():
		var anneaux := []
		for place: Array in FORMES[forme]:
			var anneau := PackedVector3Array()
			for k in COTES:
				var a := (k + hasard.randf_range(-0.22, 0.22)) * TAU / COTES
				var r: float = place[2] * hasard.randf_range(0.7, 1.2)
				anneau.append(Vector3(place[0] + hasard.randf_range(-0.05, 0.05), place[1] + cos(a) * r, sin(a) * r))
			anneaux.append(anneau)
		for i in anneaux.size() - 1:
			for k in COTES:
				var a: Vector3 = anneaux[i][k]
				var b: Vector3 = anneaux[i][(k + 1) % COTES]
				var c: Vector3 = anneaux[i + 1][(k + 1) % COTES]
				var d: Vector3 = anneaux[i + 1][k]
				_face(outil, forme, 0.0, [a, c, b])
				_face(outil, forme, 0.0, [a, d, c])
		for k in range(1, COTES - 1):
			_face(outil, forme, 1.0, [anneaux[0][0], anneaux[0][k], anneaux[0][k + 1]])
			_face(outil, forme, 1.0, [anneaux[-1][0], anneaux[-1][k + 1], anneaux[-1][k]])
	outil.generate_normals()
	_maille = outil.commit()
	return _maille


static func _face(outil: SurfaceTool, forme: int, cassure: float, points: Array) -> void:
	for point: Vector3 in points:
		outil.set_color(Color(forme / 3.0, cassure, 0.0))
		outil.add_vertex(point)
