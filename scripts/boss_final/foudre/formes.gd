extends RefCounted
## Petites formes, matières et sons communs à la plateforme de foudre.

const EffetsSorts := preload("res://scripts/effets_sorts.gd")


static func reglages() -> Dictionary:
	return ReglagesBossFinal.lire("foudre")


static func couleur(nom: String, alpha := 1.0) -> Color:
	return Color(Color(str(reglages()["couleurs"][nom])), alpha)


static func contraire(charge: String) -> String:
	return "violet" if charge == "bleu" else "bleu"


## Une matière qui brille sans dépendre du soleil.
static func lumineuse(teinte: Color) -> StandardMaterial3D:
	var matiere := StandardMaterial3D.new()
	matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	matiere.cull_mode = BaseMaterial3D.CULL_DISABLED
	if teinte.a < 1.0:
		matiere.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	matiere.albedo_color = teinte
	return matiere


static func maille(forme: Mesh, matiere: Material) -> MeshInstance3D:
	var noeud := MeshInstance3D.new()
	noeud.mesh = forme
	noeud.material_override = matiere
	noeud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return noeud


## Un anneau couché, d'un rayon donné.
static func anneau(rayon: float, epaisseur: float, matiere: Material) -> MeshInstance3D:
	var tore := TorusMesh.new()
	tore.inner_radius = rayon - epaisseur
	tore.outer_radius = rayon
	tore.rings = 32
	tore.ring_segments = 6
	return maille(tore, matiere)


## Un ruban plat qui suit [param points] (coordonnées du monde).
static func ruban(dessin: ImmediateMesh, points: PackedVector3Array, demi_largeur: float) -> void:
	if points.size() < 2:
		return
	dessin.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in points.size():
		var sens := points[mini(i + 1, points.size() - 1)] - points[maxi(i - 1, 0)]
		var cote := sens.cross(Vector3.UP).normalized() * demi_largeur
		dessin.surface_add_vertex(points[i] - cote)
		dessin.surface_add_vertex(points[i] + cote)
	dessin.surface_end()


## L'éclair du sort « foudre », d'un point à un autre.
static func eclair(noeud: Node3D, depuis: Vector3, vers: Vector3) -> void:
	EffetsSorts.eclair(noeud, depuis, vers)


## Un son de la table « sons » de foudre.json.
static func son(noeud: Node, nom: String, point: Vector3) -> void:
	var sons := noeud.get_node_or_null("/root/Sons")
	if sons != null:
		sons.jouer(reglages()["sons"][nom], point)


static func a_plat(un: Vector3, autre: Vector3) -> float:
	return Vector2(un.x - autre.x, un.z - autre.z).length()
