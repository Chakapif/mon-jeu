extends Node3D
## =============================================================================
## terrain_du_monde.gd — Le sol d'un petit monde, fait de deux images
## =============================================================================
## Lit relief.exr (hauteurs en mètres, un pixel par point) et matieres.png (rouge
## terre, vert roche, bleu végétation, alpha matière du monde) : le format commun
## des mondes. Fabrique des morceaux de 40 m à trois niveaux de détail et la
## collision.
## Provisoire : la nouvelle grande carte apporte le même terrain pour tous les
## mondes (scripts/monde/terrain_monde.gd) ; il remplacera ce fichier.
## Godot fournit tout ce qui sert ici : HeightMapShape3D et les détails (« lods »)
## d'ArrayMesh.

const MORCEAU := 40           # mètres, donc points
const JUPE := 2.5             # m : bord rabattu, cache les fentes entre deux détails
const ERREURS := {2: 0.30, 4: 0.95}  # pas -> écart toléré en mètres

var cote := 0                 # points moins un
var _hauteurs := PackedFloat32Array()
var _matieres: Image


func construire(relief: Image, matieres: Image, matiere: Material) -> void:
	cote = relief.get_width() - 1
	_matieres = matieres
	relief.convert(Image.FORMAT_RF)
	_hauteurs = relief.get_data().to_float32_array()
	for j in range(0, cote, MORCEAU):
		for i in range(0, cote, MORCEAU):
			_morceau(i, j, matiere)
	_collision()


## Hauteur du sol, en coordonnées du monde (son origine est au milieu).
func hauteur(x: float, z: float) -> float:
	var u := clampf(x + cote / 2.0, 0.0, cote - 0.001)
	var v := clampf(z + cote / 2.0, 0.0, cote - 0.001)
	var i := int(u)
	var j := int(v)
	return lerpf(lerpf(_h(i, j), _h(i + 1, j), u - i), lerpf(_h(i, j + 1), _h(i + 1, j + 1), u - i), v - j)


## Part de glace vive (0 à 1) : ce qui n'est ni terre, ni roche, ni herbe, ni neige.
func glace(x: float, z: float) -> float:
	var c := _matieres.get_pixel(clampi(roundi(x + cote / 2.0), 0, cote), clampi(roundi(z + cote / 2.0), 0, cote))
	return clampf(1.0 - c.r - c.g - c.b - c.a, 0.0, 1.0)


func _h(i: int, j: int) -> float:
	return _hauteurs[clampi(j, 0, cote) * (cote + 1) + clampi(i, 0, cote)]


func _morceau(i0: int, j0: int, matiere: Material) -> void:
	var points := PackedVector3Array()
	var normales := PackedVector3Array()
	var couleurs := PackedColorArray()
	var n := MORCEAU + 1
	var origine := Vector3(i0 - cote / 2.0, 0.0, j0 - cote / 2.0)
	for j in n:
		for i in n:
			points.append(Vector3(i, _h(i0 + i, j0 + j), j))
			normales.append(_normale(i0 + i, j0 + j))
			couleurs.append(_couleur(i0 + i, j0 + j))
	# La jupe : le tour du morceau, rabattu vers le bas.
	var tour := PackedInt32Array()
	for k in MORCEAU:
		tour.append(k)
	for k in MORCEAU:
		tour.append(k * n + MORCEAU)
	for k in MORCEAU:
		tour.append(MORCEAU * n + MORCEAU - k)
	for k in MORCEAU:
		tour.append((MORCEAU - k) * n)
	for k in tour:
		points.append(points[k] + Vector3.DOWN * JUPE)
		normales.append(normales[k])
		couleurs.append(couleurs[k])

	var tableaux := []
	tableaux.resize(Mesh.ARRAY_MAX)
	tableaux[Mesh.ARRAY_VERTEX] = points
	tableaux[Mesh.ARRAY_NORMAL] = normales
	tableaux[Mesh.ARRAY_COLOR] = couleurs
	tableaux[Mesh.ARRAY_INDEX] = _triangles(1, tour)
	var details := {}
	for pas: int in ERREURS:
		details[ERREURS[pas]] = _triangles(pas, tour)
	var maille := ArrayMesh.new()
	maille.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, tableaux, [], details)
	maille.surface_set_material(0, matiere)
	var noeud := MeshInstance3D.new()
	noeud.name = "Morceau_%d_%d" % [i0 / MORCEAU, j0 / MORCEAU]
	noeud.mesh = maille
	noeud.position = origine
	add_child(noeud)


func _triangles(pas: int, tour: PackedInt32Array) -> PackedInt32Array:
	var n := MORCEAU + 1
	var index := PackedInt32Array()
	for j in range(0, MORCEAU, pas):
		for i in range(0, MORCEAU, pas):
			var a := j * n + i
			var b := a + pas
			var c := a + pas * n
			index.append_array([a, b, c, b, c + pas, c])
	var debut := n * n
	for k in range(0, tour.size(), pas):
		var suivant := (k + pas) % tour.size()
		index.append_array([tour[k], debut + k, tour[suivant], tour[suivant], debut + k, debut + suivant])
	return index


func _normale(i: int, j: int) -> Vector3:
	return Vector3(_h(i - 1, j) - _h(i + 1, j), 2.0, _h(i, j - 1) - _h(i, j + 1)).normalized()


# Rouge : roche. Vert : glace. Bleu : creux (plus bas que ce qui l'entoure).
func _couleur(i: int, j: int) -> Color:
	var c := _matieres.get_pixel(clampi(i, 0, cote), clampi(j, 0, cote))
	var autour := (_h(i - 4, j) + _h(i + 4, j) + _h(i, j - 4) + _h(i, j + 4)) / 4.0
	return Color(c.g, clampf(1.0 - c.r - c.g - c.b - c.a, 0, 1), clampf((autour - _h(i, j)) / 7.0, 0, 1))


func _collision() -> void:
	var forme := HeightMapShape3D.new()
	forme.map_width = cote + 1
	forme.map_depth = cote + 1
	forme.map_data = _hauteurs
	var porte := CollisionShape3D.new()
	porte.name = "Collision"
	porte.shape = forme
	var corps := StaticBody3D.new()
	corps.name = "Sol"
	corps.add_child(porte)
	add_child(corps)
