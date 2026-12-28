extends RefCounted
## Petites formes, matières et sons communs à la plateforme de foudre, et les deux
## charges : 1, une boule pleine ; 0, un anneau vide. Partout le même signe : pylône,
## entrée, fil, joueur, morceau de l'Élémentaire.

const EffetsSorts := preload("res://scripts/effets_sorts.gd")
const Calques := preload("res://scripts/calques.gd")
const SYMBOLE := preload("res://scripts/boss_final/foudre/symbole.gdshader")
const RIDEAU := preload("res://scripts/boss_final/foudre/rideau.gdshader")
const GRAVURE := preload("res://scripts/boss_final/foudre/gravure.gdshader")
const RIEN := -1
const ZERO := 0
const UN := 1


static func reglages() -> Dictionary:
	return ReglagesBossFinal.lire("foudre")


static func couleur(nom: String, alpha := 1.0) -> Color:
	return Color(Color(str(reglages()["couleurs"][nom])), alpha)


## La couleur d'une charge.
static func teinte(charge: int) -> Color:
	return couleur("positif" if charge == UN else "negatif" if charge == ZERO else "case")


static func contraire(charge: int) -> int:
	return RIEN if charge == RIEN else 1 - charge


## Une matière qui brille sans dépendre du soleil.
static func lumineuse(teinte_voulue: Color) -> StandardMaterial3D:
	var matiere := StandardMaterial3D.new()
	matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	matiere.cull_mode = BaseMaterial3D.CULL_DISABLED
	if teinte_voulue.a < 1.0:
		matiere.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	matiere.albedo_color = teinte_voulue
	return matiere


## Le métal sombre des plateformes, des arches et des pylônes.
static func metal(clarte := 0.16) -> StandardMaterial3D:
	var matiere := StandardMaterial3D.new()
	matiere.albedo_color = Color(clarte, clarte * 1.12, clarte * 1.45)
	matiere.metallic = 0.55
	matiere.roughness = 0.42
	return matiere


static func maille(forme: Mesh, matiere: Material) -> MeshInstance3D:
	var noeud := MeshInstance3D.new()
	noeud.mesh = forme
	noeud.material_override = matiere
	noeud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return noeud


static func boite(taille: Vector3, matiere: Material) -> MeshInstance3D:
	var forme := BoxMesh.new()
	forme.size = taille
	return maille(forme, matiere)


static func cylindre(haut: float, bas: float, hauteur: float, matiere: Material, cotes := 24) -> MeshInstance3D:
	var forme := CylinderMesh.new()
	forme.top_radius = haut
	forme.bottom_radius = bas
	forme.height = hauteur
	forme.radial_segments = cotes
	return maille(forme, matiere)


## Un anneau couché, d'un rayon donné.
static func anneau(rayon: float, epaisseur: float, matiere: Material) -> MeshInstance3D:
	var tore := TorusMesh.new()
	tore.inner_radius = rayon - epaisseur
	tore.outer_radius = rayon
	tore.rings = 32
	tore.ring_segments = 6
	return maille(tore, matiere)


## Le signe d'une charge, debout et vu de devant (+Z). [param de_face] : il se tourne
## tout seul vers la caméra. Il se change avec regler_symbole().
static func symbole(charge: int, rayon: float, de_face := false) -> MeshInstance3D:
	var carre := QuadMesh.new()
	carre.size = Vector2.ONE * rayon * 3.0  # le signe tient dans les deux tiers, puis le halo
	var matiere := ShaderMaterial.new()
	matiere.shader = SYMBOLE
	matiere.set_shader_parameter("de_face", de_face)
	matiere.render_priority = 2
	var noeud := maille(carre, matiere)
	regler_symbole(noeud, charge)
	return noeud


static func regler_symbole(noeud: MeshInstance3D, charge: int) -> void:
	noeud.visible = charge != RIEN
	var matiere: ShaderMaterial = noeud.material_override
	matiere.set_shader_parameter("teinte", teinte(charge))
	matiere.set_shader_parameter("creux", 1.0 if charge == ZERO else 0.0)


## Un mur d'électricité, debout, vu de devant comme de derrière.
static func rideau(taille: Vector2, teinte_voulue: Color, voile := 0.22) -> MeshInstance3D:
	var carre := QuadMesh.new()
	carre.size = taille
	var matiere := ShaderMaterial.new()
	matiere.shader = RIDEAU
	matiere.set_shader_parameter("teinte", teinte_voulue)
	matiere.set_shader_parameter("taille", taille)
	matiere.set_shader_parameter("voile", voile)
	matiere.render_priority = 1
	return maille(carre, matiere)


## Des traits gravés, où la foudre court : [param traits] est une liste de points à plat
## (y vers le haut), vus de devant (+Z).
static func gravure(traits: Array, demi_largeur: float, teinte_voulue: Color) -> MeshInstance3D:
	var outil := SurfaceTool.new()
	outil.begin(Mesh.PRIMITIVE_TRIANGLES)
	for points: PackedVector2Array in traits:
		_graver(outil, points, demi_largeur)
	var matiere := ShaderMaterial.new()
	matiere.shader = GRAVURE
	matiere.set_shader_parameter("teinte", teinte_voulue)
	return maille(outil.commit(), matiere)


# Un ruban à plat ; aux angles, les deux bords se rejoignent.
static func _graver(outil: SurfaceTool, points: PackedVector2Array, demi_largeur: float) -> void:
	var fin := points.size() - 1
	var ferme := points[0].is_equal_approx(points[fin])
	var bords := []
	var long := 0.0
	for i in points.size():
		if i > 0:
			long += points[i].distance_to(points[i - 1])
		var avant := points[i] - points[i - 1] if i > 0 else (points[fin] - points[fin - 1] if ferme else points[1] - points[0])
		var apres := points[i + 1] - points[i] if i < fin else (points[1] - points[0] if ferme else avant)
		var cote := (avant.normalized() + apres.normalized()).normalized().orthogonal()
		# Dans un angle aigu, la pointe serait sans fin.
		var large := demi_largeur / maxf(cote.dot(apres.normalized().orthogonal()), 0.5)
		bords.append([points[i], cote * large, long, cote.y])
	for i in range(1, bords.size()):
		for coin: Array in [[i - 1, -1.0], [i - 1, 1.0], [i, 1.0], [i - 1, -1.0], [i, 1.0], [i, -1.0]]:
			var bord: Array = bords[coin[0]]
			var place: Vector2 = bord[0] + bord[1] * coin[1]
			outil.set_uv(Vector2(bord[2], coin[1]))
			outil.set_color(Color(clampf(0.5 - 0.5 * bord[3] * coin[1], 0.0, 1.0), 0.0, 0.0))
			outil.set_normal(Vector3.BACK)
			outil.add_vertex(Vector3(place.x, place.y, 0.0))


## Un corps immobile. [param calque] : ARBRES, la caméra passe au travers.
static func corps(forme: Shape3D, calque := Calques.DECOR) -> StaticBody3D:
	var nouveau := StaticBody3D.new()
	nouveau.collision_layer = calque
	nouveau.collision_mask = 0
	var collision := CollisionShape3D.new()
	collision.name = "Forme"
	collision.shape = forme
	nouveau.add_child(collision)
	return nouveau


static func corps_en_boite(taille: Vector3, calque := Calques.DECOR) -> StaticBody3D:
	var forme := BoxShape3D.new()
	forme.size = taille
	return corps(forme, calque)


## Un ruban plat qui suit [param points] (coordonnées du monde).
static func ruban(dessin: ImmediateMesh, points: PackedVector3Array, demi_largeur: float) -> void:
	if points.size() < 2:
		return
	dessin.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in points.size():
		var sens := points[mini(i + 1, points.size() - 1)] - points[maxi(i - 1, 0)]
		var cote := sens.cross(Vector3.UP).normalized() * demi_largeur
		if cote == Vector3.ZERO:  # il monte tout droit
			cote = Vector3.RIGHT * demi_largeur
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
