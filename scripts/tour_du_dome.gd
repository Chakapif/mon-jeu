extends "res://scripts/tour_ouverte.gd"
## =============================================================================
## tour_du_dome.gd — Une des quatre tours du dôme s'ouvre : on monte au cristal
## =============================================================================
## Système « tours_du_dome ». Posée quatre fois par dome_magique.gd, sous chaque
## tour ; le principe est dans batiment_ouvert.gd, l'escalier dans
## escalier_colimacon.gd. La même scène, scenes/tour_du_dome.tscn, sert aux quatre.
##
## Système « tours_du_nord » : le modèle et la porte viennent de ambiance.json (« tour_du_nord »).
## Sinon, la porte orange est celle du modèle : elle est détachée, reçoit une épaisseur,
## et devient le battant de porte_battante.gd. Le cristal est aminci et posé sur le
## toit, pour qu'on tourne autour ; il garde sa hauteur, son rayon et le dôme.
##
## Système « coffres_des_tours » : un coffre au sommet, au repère PlaceCoffre.

const SCENE_COFFRE := preload("res://scenes/coffre.tscn")

## La porte dans le modèle, et le contour de son panneau (origine au milieu du bas).
@export var porte_du_modele: AABB
@export var contour_porte := PackedVector2Array()
@export var epaisseur_porte := 0.16
## Rayon du cristal, au plus large (m).
@export var rayon_cristal := 2.3

## Les quatre tours sont la même : le modèle et le mur ne sont percés qu'une fois.
static var _deja_perces := {}
## Leur cristal aussi : son enveloppe est longue à calculer. [maillage, étirement, hauteur] -> points.
static var _cristaux := {}


# Avant tout le monde : la porte construit son battant dès qu'elle est prête.
func _enter_tree() -> void:
	if get_parent().has_meta("interieur"):  # la tour du Nord : sa porte est à part
		super()
		return
	var modele: MeshInstance3D = get_parent().get_node("Mesh/Modele")
	var ici := modele.transform.affine_inverse() * porte_du_modele
	$PorteBattante.battant = _battant(Decoupe.trier(modele.mesh, ici, true), modele)
	modele.mesh = Decoupe.trier(modele.mesh, ici, false)


func _amenager() -> void:
	# Le mur rond, percé à la porte ; on touche ce que l'on voit.
	_percer($Salle/Murs, _boites(ouvertures))
	var mur := ConcavePolygonShape3D.new()
	mur.backface_collision = true
	mur.set_faces($Salle/Murs/Fut.transform * $Salle/Murs/Fut.mesh.get_faces())
	$Corps/Fut.shape = mur
	_amincir_le_cristal()
	_degager_le_perron()


# L'enveloppe pleine de la tour, que lit la carte des chemins, avance jusqu'au bout des
# marches du modèle. Ramenée au ras de la porte, elle laisse les ennemis monter sur le
# perron.
func _degager_le_perron() -> void:
	var enveloppe: ConvexPolygonShape3D = _batiment.get_node("Collision").shape
	var points := enveloppe.points
	for i in points.size():
		if points[i].y < arche[0].y:  # plus bas que le seuil
			points[i].z = minf(points[i].z, arche_z.x)
	enveloppe.points = points


func _percer(modele: Node3D, volumes: Array[Array], au_batiment := true) -> void:
	var mailles := modele.find_children("*", "MeshInstance3D", true, false)
	# Le chemin distingue les deux modèles de tour : on peut en changer en jeu.
	var cle := String(modele.name) + (mailles[0] as MeshInstance3D).mesh.resource_path
	if _deja_perces.has(cle):
		for i in mailles.size():
			mailles[i].mesh = _deja_perces[cle][i]
		return
	super(modele, volumes, au_batiment)
	_deja_perces[cle] = mailles.map(func(maille: MeshInstance3D) -> Mesh: return maille.mesh)


# Le coffre cherche le sol sous lui : il faut que le toit soit déjà là.
func _changer_les_collisions() -> void:
	super()
	if Catalogue.systeme_actif("coffres_des_tours"):
		var coffre := SCENE_COFFRE.instantiate()
		coffre.sorte = "tour"
		$PlaceCoffre.add_child(coffre)


func _amincir_le_cristal() -> void:
	var cristal: MeshInstance3D = _batiment.get_node("Cristal")
	var taille := cristal.mesh.get_aabb()
	var sommet: float = cristal.position.y + taille.end.y * cristal.scale.y
	var pied: float = $Salle/Escalier.position.y + $Salle/Escalier.hauteur - 0.05
	var large := 0.0
	for point in cristal.mesh.get_faces():
		large = maxf(large, Vector2(point.x, point.z).length())
	var haut := (sommet - pied) / taille.size.y
	cristal.scale = Vector3(rayon_cristal / large, haut, rayon_cristal / large)
	cristal.position.y = pied - taille.position.y * haut
	var cle := [cristal.mesh, cristal.transform]
	if not _cristaux.has(cle):
		_cristaux[cle] = cristal.transform * cristal.mesh.create_convex_shape(true, true).points
	var forme := ConvexPolygonShape3D.new()
	forme.points = _cristaux[cle]
	var collision := CollisionShape3D.new()
	collision.name = "CollisionCristal"  # voir collisions_gardees
	collision.shape = forme
	_batiment.add_child(collision)


# La porte du modèle n'a qu'une face : la même derrière, et une tranche autour.
func _battant(porte: Mesh, modele: MeshInstance3D) -> ArrayMesh:
	var seuil := Vector3(porte_du_modele.get_center().x, porte_du_modele.position.y, 0.0)
	seuil.z = _devant_du_panneau(porte, modele)
	var vers := modele.transform.translated(-seuil)
	var tableaux := porte.surface_get_arrays(0)
	var sommets: PackedVector3Array = vers * (tableaux[Mesh.ARRAY_VERTEX] as PackedVector3Array)
	var normales: PackedVector3Array = tableaux[Mesh.ARRAY_NORMAL]
	var uv: PackedVector2Array = tableaux[Mesh.ARRAY_TEX_UV]
	var ordre: PackedInt32Array = tableaux[Mesh.ARRAY_INDEX]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for t in range(0, ordre.size(), 3):
		for k: int in [0, 1, 2, 5, 4, 3]:
			var i := ordre[t + k % 3]
			var miroir := Vector3(1.0, 1.0, 1.0 if k < 3 else -1.0)
			st.set_normal(normales[i] * miroir)
			st.set_uv(uv[i])
			st.add_vertex(sommets[i] * miroir + Vector3(0.0, 0.0, 0.0 if k < 3 else -epaisseur_porte))
	# La couleur du bois : celle du coin du panneau.
	var coin := 0
	for i in ordre:
		if sommets[i].distance_to(_en_3d(contour_porte[0])) < sommets[coin].distance_to(_en_3d(contour_porte[0])):
			coin = i
	st.set_uv(uv[coin])
	for i in contour_porte.size() - 1:
		var a := _en_3d(contour_porte[i])
		var b := _en_3d(contour_porte[i + 1])
		var dehors := Vector3.FORWARD.cross(b - a).normalized()
		if dehors.dot((a + b) * 0.5 - Vector3(0.0, porte_du_modele.size.y * 0.5, 0.0)) < 0.0:
			dehors = -dehors
		var fond := Vector3(0.0, 0.0, -epaisseur_porte)
		var coins := [a, b, b + fond, a, b + fond, a + fond]
		if Plane(coins[0], coins[1], coins[2]).normal.dot(dehors) < 0.0:
			coins.reverse()
		st.set_normal(dehors)
		for p: Vector3 in coins:
			st.add_vertex(p)
	st.set_material(modele.get_surface_override_material(0))
	return st.commit()


# Le panneau est la face la plus en arrière qui porte le contour.
func _devant_du_panneau(porte: Mesh, modele: MeshInstance3D) -> float:
	for point in modele.transform * porte.get_faces():
		if is_equal_approx(point.y, porte_du_modele.position.y):
			return point.z
	return porte_du_modele.position.z


func _en_3d(p: Vector2) -> Vector3:
	return Vector3(p.x, p.y, 0.0)
