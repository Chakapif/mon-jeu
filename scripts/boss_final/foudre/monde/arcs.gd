extends Node3D
## =============================================================================
## arcs.gd — Les pointes de fer au bord des pics, leurs arcs et leurs étincelles
## =============================================================================
## Ce qu'on voit seulement, et toujours hors du sol où l'on marche : au-delà du bord, sur les
## flancs, ou sous les passages. Trois dessins en tout pour la carte graphique : les pointes,
## les arcs (arc.gdshader), les étincelles (etincelle.gdshader), qui s'animent tout seuls.
## Réglages : « arcs » dans bdd/data/boss_final/monde_foudre.json.

const Formes := preload("res://scripts/boss_final/foudre/formes.gd")
const ARC := preload("res://scripts/boss_final/foudre/monde/arc.gdshader")
const ETINCELLE := preload("res://scripts/boss_final/foudre/monde/etincelle.gdshader")
const MORCEAUX := 30
const BRANCHES := 3
const PAR_BRANCHE := 7

var _r: Dictionary = ReglagesBossFinal.lire("monde_foudre")["arcs"]
var _hasard := RandomNumberGenerator.new()
var _pointes: Array[Transform3D] = []
var _bouts: Array[Vector3] = []
var _arcs: Array = []  # [départ, aller, courbe, largeur, rythme, force]


## Autour du sanctuaire, un carré de [param demi] mètres de demi-côté, et des plateformes
## rondes de [param rayon] mètres, une par repère (-Z vers la suivante).
func planter(demi: float, reperes: Array[Transform3D], rayon: float) -> void:
	_hasard.seed = 31
	_autour_du_carre(demi, reperes[-1].origin)
	for i in reperes.size():
		var voisins: Array[Vector3] = [reperes[i + 1].origin if i + 1 < reperes.size() else Vector3.ZERO]
		if i > 0:
			voisins.append(reperes[i - 1].origin)
		_autour_du_rond(reperes[i].origin, rayon, voisins)
		_sur_les_flancs(reperes[i].origin, rayon * 0.95, int(_r["flancs_par_pic"]))
		# D'un pic au suivant, bien en dessous du passage.
		var la := reperes[i].origin + Vector3.DOWN * 7.0
		var vers := voisins[0] + Vector3.DOWN * 7.0
		var sens := (vers - la).normalized()
		_arc(la + sens * rayon * 0.8, vers - sens * (demi if i + 1 == reperes.size() else rayon * 0.8), Vector3.UP * 1.5, 0.16, 0.5)
	_sur_les_flancs(Vector3.ZERO, demi * 1.05, int(_r["flancs_du_grand"]))
	_dessiner()


## Plus d'arcs ni d'étincelles ; les pointes de fer restent.
func eteindre() -> void:
	get_node("Arcs").hide()
	get_node("Etincelles").hide()


func _autour_du_carre(demi: float, entree: Vector3) -> void:
	var par_cote := int(_r["pointes_par_cote"])
	var avant := []
	for cote in 4:
		var dehors := Vector3.FORWARD.rotated(Vector3.UP, cote * PI / 2.0)
		var long := dehors.cross(Vector3.UP)
		for k in par_cote:
			var ou := dehors * (demi + 0.75) + long * demi * 1.7 * ((k + 0.5) / par_cote - 0.5)
			avant.append(null if Vector2(ou.x - entree.x, ou.z - entree.z).length() < entree.length() - demi + 7.0 else _pointe(ou, dehors))
	_relier(avant, 9.0)


func _autour_du_rond(milieu: Vector3, rayon: float, voisins: Array[Vector3]) -> void:
	var nombre := int(_r["pointes_par_rond"])
	var avant := []
	for k in nombre:
		var dehors := Vector3.FORWARD.rotated(Vector3.UP, TAU * k / nombre + milieu.x)
		var libre := voisins.all(func(v: Vector3) -> bool: return dehors.angle_to(v - milieu) > 0.62)
		avant.append(_pointe(milieu + dehors * (rayon + 0.35), dehors) if libre else null)
	_relier(avant, 9.0)


# Penchée vers le vide ; son bout dépasse à peine le bord. Rend le rang de son bout.
func _pointe(pied: Vector3, dehors: Vector3) -> int:
	var axe := (Vector3.UP + dehors * _hasard.randf_range(0.30, 0.55) + dehors.cross(Vector3.UP) * _hasard.randf_range(-0.2, 0.2)).normalized()
	var haut := _hasard.randf_range(0.8, 1.2)
	var base := Basis(Quaternion(Vector3.UP, axe)) * Basis(Vector3.UP, _hasard.randf() * TAU)
	pied += Vector3.DOWN * 1.9
	_pointes.append(Transform3D(base.scaled(Vector3.ONE * haut), pied))
	_bouts.append(pied + axe * 3.3 * haut)
	return _bouts.size() - 1


# Un arc entre deux pointes voisines, et un autre de la pointe à la roche.
func _relier(rangs: Array, trop_loin: float) -> void:
	for i in rangs.size():
		if rangs[i] == null:
			continue
		var ici := _bouts[rangs[i]]
		var autre = rangs[(i + 1) % rangs.size()]
		var dehors := Vector3(_pointes[rangs[i]].basis.y.x, 0.0, _pointes[rangs[i]].basis.y.z).normalized()
		if autre != null and ici.distance_to(_bouts[autre]) < trop_loin:
			_arc(ici, _bouts[autre], dehors * 0.8 + Vector3.DOWN * 0.5, 0.055, 1.0)
		if i % 2 == 0:
			_arc(ici, ici + Vector3.DOWN * _hasard.randf_range(5.0, 8.0) - dehors * 1.2, dehors * 1.3, 0.055, 0.9)


# Ils grimpent de la mer de nuages jusque sous le bord.
func _sur_les_flancs(milieu: Vector3, rayon: float, nombre: int) -> void:
	for k in nombre:
		var dehors := Vector3.FORWARD.rotated(Vector3.UP, TAU * (k + _hasard.randf() * 0.7) / nombre)
		var bas := milieu + dehors * rayon * 1.12 + Vector3.DOWN * _hasard.randf_range(16.0, 21.0)
		var haut := milieu + dehors.rotated(Vector3.UP, _hasard.randf_range(-0.3, 0.3)) * rayon * 1.04 + Vector3.DOWN * _hasard.randf_range(2.5, 5.0)
		_arc(bas, haut, dehors * 2.0, 0.12, 0.8)


func _arc(de: Vector3, a: Vector3, courbe: Vector3, large: float, force: float) -> void:
	_arcs.append([de, a - de, courbe, large, _hasard.randf_range(float(_r["rythme"][0]), float(_r["rythme"][1])), force * float(_r["force"])])


func _dessiner() -> void:
	var fers := lot(_forme_de_pointe(), _pointes.size(), false)
	for i in _pointes.size():
		fers.set_instance_transform(i, _pointes[i])
	_poser("Pointes", fers, Formes.fer())

	var arcs := lot(forme_d_arc(), _arcs.size(), true)
	for i in _arcs.size():
		var a: Array = _arcs[i]
		arcs.set_instance_transform(i, Transform3D(Basis(a[1], a[2], (a[1] as Vector3).cross(a[2])), a[0]))
		arcs.set_instance_custom_data(i, Color(_hasard.randf(), a[3], a[4], a[5]))
	_poser("Arcs", arcs, _matiere(ARC))

	var carre := QuadMesh.new()
	var par_pointe := int(_r["etincelles_par_pointe"])
	var etincelles := lot(carre, _bouts.size() * par_pointe, true)
	for i in etincelles.instance_count:
		etincelles.set_instance_transform(i, Transform3D(Basis.IDENTITY, _bouts[i / par_pointe]))
		# Celles d'une même pointe partent presque ensemble : une gerbe, puis plus rien.
		var gerbe := fposmod((i / par_pointe) * 0.618, 1.0)
		etincelles.set_instance_custom_data(i, Color(gerbe + _hasard.randf() * 0.03, gerbe, _hasard.randf(), _hasard.randf()))
	_poser("Etincelles", etincelles, _matiere(ETINCELLE))


func _matiere(shader: Shader) -> ShaderMaterial:
	var matiere := ShaderMaterial.new()
	matiere.shader = shader
	matiere.set_shader_parameter("coeur", Color(str(_r["coeur"])))
	matiere.set_shader_parameter("halo", Color(str(_r["halo"])))
	return matiere


static func lot(forme: Mesh, nombre: int, tirages: bool) -> MultiMesh:
	var nouveau := MultiMesh.new()
	nouveau.transform_format = MultiMesh.TRANSFORM_3D
	nouveau.use_custom_data = tirages
	nouveau.mesh = forme
	nouveau.instance_count = nombre
	return nouveau


func _poser(nom: String, le_lot: MultiMesh, matiere: Material) -> void:
	var noeud := MultiMeshInstance3D.new()
	noeud.name = nom
	noeud.multimesh = le_lot
	noeud.material_override = matiere
	noeud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	noeud.custom_aabb = AABB(Vector3(-110, -40, -110), Vector3(220, 60, 220))
	add_child(noeud)


# Une barre de fer forgé, un anneau, et trois crocs ouverts au bout. 3,3 m de haut.
func _forme_de_pointe() -> ArrayMesh:
	var outil := SurfaceTool.new()
	outil.begin(Mesh.PRIMITIVE_TRIANGLES)
	_cone(outil, Transform3D(Basis.IDENTITY, Vector3.UP * 1.65), 0.075, 0.018, 3.3)
	_cone(outil, Transform3D(Basis.IDENTITY, Vector3.UP * 2.45), 0.12, 0.10, 0.12)
	for k in 3:
		var tourne := Basis(Vector3.UP, TAU * k / 3.0) * Basis(Vector3.RIGHT, 0.65)
		_cone(outil, Transform3D(tourne, Vector3.UP * 2.5 + tourne.y * 0.3), 0.04, 0.006, 0.6)
	return outil.commit()


static func _cone(outil: SurfaceTool, ou: Transform3D, bas: float, haut: float, hauteur: float) -> void:
	var forme := CylinderMesh.new()
	forme.bottom_radius = bas
	forme.top_radius = haut
	forme.height = hauteur
	forme.radial_segments = 6
	forme.rings = 0
	outil.append_from(forme, 0, ou)


# Un ruban, et ses branches : le shader les place.
static func forme_d_arc() -> ArrayMesh:
	var outil := SurfaceTool.new()
	outil.begin(Mesh.PRIMITIVE_TRIANGLES)
	for rang in BRANCHES + 1:
		var fin := MORCEAUX if rang == 0 else PAR_BRANCHE
		for i in fin:
			for coin: Vector2 in [Vector2(i, -1), Vector2(i, 1), Vector2(i + 1, 1), Vector2(i, -1), Vector2(i + 1, 1), Vector2(i + 1, -1)]:
				outil.set_uv(Vector2(coin.x / fin if rang == 0 else 0.0, coin.y))
				outil.set_uv2(Vector2(0.0 if rang == 0 else coin.x / fin, rang))
				outil.add_vertex(Vector3.ZERO)
	return outil.commit()
