@tool
extends Node3D
## =============================================================================
## escalier_colimacon.gd — Un escalier en colimaçon, construit d'après ses mesures
## =============================================================================
## Godot n'en fournit pas et les modèles KayKit n'ont que des volées droites. Il
## se règle dans l'inspecteur et se voit dans l'éditeur. L'origine est au sol, au
## centre. Les angles sont en degrés : 0 vers +Z, 90 vers +X ; il monte dans ce
## sens. Le héros marche sur une pente lisse, les marches ne sont que dessinées.
##
## Le jour du centre reste ouvert : la caméra voit à travers. Le bas est plein
## jusqu'à « plein_jusqu_a », pour ne pas se coincer dessous. En haut, le plafond
## est percé au-dessus des dernières marches ; un mur les resserre à
## « rayon_sortie », pour sortir au milieu d'un plancher plus petit que la tour.

@export var rayon_interieur := 1.1
@export var rayon_exterieur := 3.82
## Les marches s'enfoncent dans le mur jusque-là.
@export var rayon_marches := 3.95
@export var hauteur := 17.6
@export var angle_depart := 50.0
@export var angle_total := 1172.0
@export var nombre_marches := 60
@export var plein_jusqu_a := 2.3
@export var hauteur_rampe := 1.15
## Épaisseur du plancher du haut (m) et place au-dessus de la tête.
@export var epaisseur_plafond := 0.4
@export var degagement := 2.1
@export var rayon_sortie := 2.85
## À cliquer dans l'éditeur après avoir changé une mesure.
@export_tool_button("Reconstruire") var _bouton := construire
@export var matiere_pierre: Material
@export var matiere_bois: Material

const Calques := preload("res://scripts/calques.gd")
const PAS := 5.0  # degrés, finesse des surfaces


func _ready() -> void:
	construire()


## Hauteur de la pente à [param angle], compté depuis la première marche.
func hauteur_a(angle: float) -> float:
	return hauteur * clampf(angle / angle_total, 0.0, 1.0)


## Angle, depuis la première marche, où commence le trou du plancher.
func angle_trou() -> float:
	return angle_total * (hauteur - epaisseur_plafond - degagement) / hauteur


## Point de la pente, à [param rayon] du centre (repère de l'escalier).
func point(angle: float, rayon: float) -> Vector3:
	return _autour(angle + angle_depart, rayon, hauteur_a(angle))


## Le trou du plancher : des contours convexes vus de dessus (y = 0), à retirer.
func contours_du_trou() -> Array[PackedVector3Array]:
	var contours: Array[PackedVector3Array] = []
	var debut := angle_trou()
	var parts := ceili((angle_total - debut) / 20.0)
	for i in parts:
		var a := lerpf(debut, angle_total, float(i) / parts) + angle_depart
		var b := lerpf(debut, angle_total, float(i + 1) / parts) + angle_depart
		contours.append(PackedVector3Array([_autour(a, rayon_interieur, 0.0), _autour(a, rayon_sortie, 0.0),
			_autour(b, rayon_sortie, 0.0), _autour(b, rayon_interieur, 0.0)]))
	return contours


func construire() -> void:
	for enfant in get_children():
		if enfant.has_meta("construit"):
			enfant.free()
	_marches()
	_rampe()
	_plafond()
	if not Engine.is_editor_hint():
		_collisions()


func _autour(degres: float, rayon: float, y: float) -> Vector3:
	var a := deg_to_rad(degres)
	return Vector3(sin(a) * rayon, y, cos(a) * rayon)


# Rayon du mur : il se resserre avant la sortie.
func _mur(angle: float) -> float:
	return lerpf(rayon_exterieur, rayon_sortie, smoothstep(angle_trou() - 35.0, angle_trou() - 5.0, angle))


func _ajouter(noeud: Node3D, nom: String) -> void:
	noeud.name = nom
	noeud.set_meta("construit", true)
	add_child(noeud)


func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	for p in _face(a, b, c, d):
		st.add_vertex(p)


func _fini(st: SurfaceTool, matiere: Material) -> ArrayMesh:
	st.generate_normals()
	st.set_material(matiere)
	return st.commit()


# Un secteur d'anneau plein : une marche, un morceau de plafond.
func _secteur(st: SurfaceTool, r1: float, r2: float, a1: float, a2: float, y1: float, y2: float) -> void:
	st.set_smooth_group(-1)
	var parts := maxi(1, ceili((a2 - a1) / 10.0))
	for i in parts:
		var a := lerpf(a1, a2, float(i) / parts)
		var b := lerpf(a1, a2, float(i + 1) / parts)
		_quad(st, _autour(a, r1, y2), _autour(b, r1, y2), _autour(b, r2, y2), _autour(a, r2, y2))
		_quad(st, _autour(a, r2, y1), _autour(b, r2, y1), _autour(b, r1, y1), _autour(a, r1, y1))
		_quad(st, _autour(a, r2, y2), _autour(b, r2, y2), _autour(b, r2, y1), _autour(a, r2, y1))
		if r1 > 0.0:
			_quad(st, _autour(b, r1, y2), _autour(a, r1, y2), _autour(a, r1, y1), _autour(b, r1, y1))
	_quad(st, _autour(a1, r1, y2), _autour(a1, r2, y2), _autour(a1, r2, y1), _autour(a1, r1, y1))
	_quad(st, _autour(a2, r2, y2), _autour(a2, r1, y2), _autour(a2, r1, y1), _autour(a2, r2, y1))


# Toutes les marches sont la même, dessinées d'un coup (MultiMesh). Celles du bas
# descendent jusqu'au sol.
func _marches() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pas := angle_total / nombre_marches
	_secteur(st, rayon_interieur, rayon_marches, 0.0, pas, -1.0, 0.0)
	var marches := MultiMesh.new()
	marches.transform_format = MultiMesh.TRANSFORM_3D
	marches.mesh = _fini(st, matiere_pierre)
	marches.instance_count = nombre_marches
	var contremarche := hauteur / nombre_marches
	for i in nombre_marches:
		var haut := (i + 0.5) * contremarche
		var epais := haut if haut < plein_jusqu_a else contremarche + 0.12
		var base := Basis(Vector3.UP, deg_to_rad(angle_depart + i * pas)).scaled_local(Vector3(1.0, epais, 1.0))
		marches.set_instance_transform(i, Transform3D(base, Vector3.UP * haut))
	var vue := MultiMeshInstance3D.new()
	vue.multimesh = marches
	_ajouter(vue, "Marches")


# Rampe du côté du jour : elle suit l'escalier, puis borde le trou du plancher.
func _rampe() -> void:
	var bas: Array[Vector3] = []
	var pas := angle_total / nombre_marches
	for i in nombre_marches:
		bas.append(point((i + 0.5) * pas, rayon_interieur + 0.05))
	var poteaux: Array[Transform3D] = []
	var lisses: Array[Transform3D] = []
	for ligne: Array[Vector3] in [bas, _bord_du_trou()]:
		for i in ligne.size():
			poteaux.append(Transform3D(Basis.from_scale(Vector3(0.09, hauteur_rampe, 0.09)),
				ligne[i] + Vector3.UP * hauteur_rampe * 0.5))
			if i > 0:
				var de := ligne[i - 1] + Vector3.UP * hauteur_rampe
				var vers := ligne[i] + Vector3.UP * hauteur_rampe
				lisses.append(Transform3D(Basis.looking_at(vers - de).scaled_local(
					Vector3(0.14, 0.09, de.distance_to(vers) + 0.08)), (de + vers) * 0.5))
	var cube := BoxMesh.new()
	cube.material = matiere_bois
	var pieces := MultiMesh.new()
	pieces.transform_format = MultiMesh.TRANSFORM_3D
	pieces.mesh = cube
	pieces.instance_count = poteaux.size() + lisses.size()
	for i in pieces.instance_count:
		pieces.set_instance_transform(i, poteaux[i] if i < poteaux.size() else lisses[i - poteaux.size()])
	var vue := MultiMeshInstance3D.new()
	vue.multimesh = pieces
	_ajouter(vue, "Rampe")


# Le dessous du plancher, percé, et le mur qui resserre la sortie.
func _plafond() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var debut := angle_trou() + angle_depart
	var fin := angle_total + angle_depart
	var bas := hauteur - epaisseur_plafond
	var haut := hauteur - 0.01
	_secteur(st, 0.0, rayon_interieur, 0.0, 360.0, bas, haut)
	_secteur(st, rayon_interieur, rayon_sortie, fin, debut + 360.0, bas, haut)
	_secteur(st, rayon_sortie, rayon_marches, 0.0, 360.0, bas, bas + 0.1)
	for bande: Array in _bandes(angle_trou() - 35.0, angle_total):
		_quad(st, bande[0], bande[1], bande[2], bande[3])
	var vue := MeshInstance3D.new()
	vue.mesh = _fini(st, matiere_pierre)
	_ajouter(vue, "Plafond")


# Le mur de sortie, de la pente au plancher : [bas a, bas b, haut b, haut a].
func _bandes(de: float, a: float) -> Array:
	var bandes := []
	var parts := ceili((a - de) / PAS)
	for i in parts:
		var x := lerpf(de, a, float(i) / parts)
		var y := lerpf(de, a, float(i + 1) / parts)
		var bas_x := point(x, _mur(x)) + Vector3.DOWN * 0.5
		var bas_y := point(y, _mur(y)) + Vector3.DOWN * 0.5
		bandes.append([bas_x, bas_y, Vector3(bas_y.x, hauteur, bas_y.z), Vector3(bas_x.x, hauteur, bas_x.z)])
	return bandes


func _collisions() -> void:
	var decor := PackedVector3Array()
	var garde := PackedVector3Array()
	var haut := Vector3.UP * hauteur_rampe
	var plein := angle_total * plein_jusqu_a / hauteur
	var parts := ceili(angle_total / PAS)
	for i in parts:
		var x := angle_total * i / parts
		var y := angle_total * (i + 1) / parts
		var a := point(x, rayon_interieur)
		var b := point(y, rayon_interieur)
		decor.append_array(_face(a, b, point(y, rayon_marches), point(x, rayon_marches)))
		garde.append_array(_face(a - haut * 0.3, b - haut * 0.3, b + haut, a + haut))
		if x < plein:
			decor.append_array(_face(_au_sol(a), _au_sol(b), b, a))
	# Le dos du bas plein : on ne va pas sous les premières marches.
	var dedans := point(plein, rayon_interieur)
	var dehors := point(plein, rayon_marches)
	decor.append_array(_face(_au_sol(dedans), _au_sol(dehors), dehors, dedans))
	for bande: Array in _bandes(angle_trou() - 35.0, angle_total):
		decor.append_array(_face(bande[0], bande[1], bande[2], bande[3]))
	# Le plancher du haut, autour du trou. Un centimètre plus haut que celui qu'on
	# voit : deux sols au même niveau font buter le héros.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var debut := angle_trou() + angle_depart
	_secteur(st, 0.0, rayon_interieur, 0.0, 360.0, hauteur - epaisseur_plafond, hauteur + 0.01)
	_secteur(st, rayon_interieur, rayon_marches, angle_total + angle_depart, debut + 360.0,
		hauteur - epaisseur_plafond, hauteur + 0.01)
	decor.append_array(st.commit().get_faces())
	# Le garde-corps du haut : au début du trou, puis le long du jour.
	var bord := _bord_du_trou()
	for i in bord.size() - 1:
		garde.append_array(_face(bord[i], bord[i + 1], bord[i + 1] + haut, bord[i] + haut))
	_corps("Solide", decor, Calques.DECOR)
	_corps("GardeCorps", garde, Calques.ARBRES)  # la caméra passe à travers


# Où passe le garde-corps du haut, jusqu'un peu avant la dernière marche.
func _bord_du_trou() -> Array[Vector3]:
	var debut := angle_trou() + angle_depart
	var bord: Array[Vector3] = [_autour(debut - 1.0, rayon_sortie, hauteur),
		_autour(debut - 1.0, (rayon_interieur + rayon_sortie) * 0.5, hauteur)]
	for i in range(0, int(angle_total - angle_trou()) - 40, 20):
		bord.append(_autour(debut + i - 1.0, rayon_interieur - 0.05, hauteur))
	return bord


func _au_sol(p: Vector3) -> Vector3:
	return Vector3(p.x, 0.0, p.z)


func _face(a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> PackedVector3Array:
	return PackedVector3Array([a, b, c, a, c, d])


func _corps(nom: String, faces: PackedVector3Array, calque: int) -> void:
	var forme := ConcavePolygonShape3D.new()
	forme.set_faces(faces)
	forme.backface_collision = true
	var collision := CollisionShape3D.new()
	collision.shape = forme
	var corps := StaticBody3D.new()
	corps.collision_layer = calque
	corps.collision_mask = 0
	corps.add_child(collision)
	_ajouter(corps, nom)
