extends RefCounted
## Petites formes, matières et sons communs à la plateforme de foudre, et les deux
## charges : 1, une boule pleine ; 0, un anneau vide. Partout le même signe : pylône,
## entrée, fil, joueur, morceau de l'Élémentaire.

const EffetsSorts := preload("res://scripts/effets_sorts.gd")
const Calques := preload("res://scripts/calques.gd")
const EffetZone := preload("res://scripts/effets_zone/effet_zone.gd")
const SYMBOLE := preload("res://scripts/boss_final/foudre/symbole.gdshader")
const RIDEAU := preload("res://scripts/boss_final/foudre/rideau.gdshader")
const GRAVURE := preload("res://scripts/boss_final/foudre/gravure.gdshader")
## La vieille pierre et ses gravures, comme les portails du Néant, mouillée par l'orage.
const PIERRE := preload("res://scripts/boss_final/foudre/monde/pierre_orage.gdshader")
const IMAGES := "res://assets/boss_final/neant/"
## Les modèles taillés par outils/foudre/pierres.py.
const PIERRES := preload("res://assets/boss_final/foudre/pierres.glb")
const DALLE_M := 2.9  # le côté du modèle « Dalle3 »
const RIEN := -1
const REPOS := 0.22  # la foudre d'un fil sans charge : à peine une lueur, pour suivre son tracé
const ZERO := 0
const UN := 1


static func reglages() -> Dictionary:
	return ReglagesBossFinal.lire("foudre")


## « jaune » n'a pas de couleur à lui : c'est l'or de tout ce qui se pare (effets_zone.json).
static func couleur(nom: String, alpha := 1.0) -> Color:
	if nom == "jaune":
		return Color(EffetZone.couleur_du_geste("parer"), alpha)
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


## Un grain de lumière rond, au bord fondu, toujours tourné vers la caméra : pour des
## particules. Il s'efface avec leur « color_ramp ».
static func grain(teinte_voulue: Color, taille: float) -> QuadMesh:
	var rond := GradientTexture2D.new()
	rond.gradient = Gradient.new()
	rond.gradient.offsets = PackedFloat32Array([0.0, 0.18, 1.0])
	rond.gradient.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0.55), Color(1, 1, 1, 0)])
	rond.fill = GradientTexture2D.FILL_RADIAL
	rond.fill_from = Vector2(0.5, 0.5)
	rond.fill_to = Vector2(1.0, 0.5)
	var matiere := lumineuse(Color(teinte_voulue, 0.9))
	matiere.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	matiere.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	matiere.vertex_color_use_as_albedo = true
	matiere.albedo_texture = rond
	var forme := QuadMesh.new()
	forme.size = Vector2.ONE * taille
	forme.material = matiere
	return forme


## Du vieux fer noirci.
static func fer() -> StandardMaterial3D:
	var matiere := StandardMaterial3D.new()
	matiere.albedo_color = Color(0.13, 0.13, 0.15)
	matiere.metallic = 0.6
	matiere.roughness = 0.62
	return matiere


## Une pierre sombre et usée. La foudre court dans ses runes, si le modèle en porte.
static func pierre(teinte_des_runes: Color, eveil := 1.6) -> ShaderMaterial:
	var matiere := ShaderMaterial.new()
	matiere.shader = PIERRE
	matiere.set_shader_parameter("roche", load(IMAGES + "roche.webp"))
	matiere.set_shader_parameter("relief", load(IMAGES + "roche_relief.webp"))
	matiere.set_shader_parameter("gravure", load(IMAGES + "gravure.png"))
	matiere.set_shader_parameter("bruit", load(IMAGES + "bruit.png"))
	matiere.set_shader_parameter("pierre", Color(str(reglages()["couleurs"]["pierre"])))
	matiere.set_shader_parameter("teinte", teinte_des_runes)
	matiere.set_shader_parameter("eveil", eveil)
	return matiere


## Un modèle de pierres.glb : Porte, Pylone, Griffes, Borne, Socle, Plateforme, Dalle3,
## Dalle4 ou Mur.
static func modele(nom: String, matiere: Material) -> MeshInstance3D:
	return maille(maillage(nom), matiere)


static func maillage(nom: String) -> Mesh:
	var scene := PIERRES.get_state()
	for i in scene.get_node_count():
		if scene.get_node_name(i) == nom:
			for j in scene.get_node_property_count(i):
				if scene.get_node_property_name(i, j) == "mesh":
					return scene.get_node_property_value(i, j)
	push_error("formes.gd : pas de modèle « %s » dans pierres.glb" % nom)
	return null


## Une borne dressée, posée au sol : le montant d'un voile de foudre.
static func borne(haut: float, teinte_des_runes: Color) -> MeshInstance3D:
	var noeud := modele("Borne", pierre(teinte_des_runes, 3.0))
	noeud.scale = Vector3(1.2, haut / 1.2, 1.2)
	return noeud


## Un bloc de pierre aux arêtes droites, pour les murs dont la longueur change. Ses faces
## avant et arrière portent une frise de runes haute de [param frise] mètres (0 : sans).
static func bloc(taille: Vector3, matiere: Material, frise := 0.0) -> MeshInstance3D:
	var forme := BoxMesh.new()
	forme.size = taille
	var donnees := forme.get_mesh_arrays()
	var sommets: PackedVector3Array = donnees[Mesh.ARRAY_VERTEX]
	var bande := PackedVector2Array()
	var clartes := PackedColorArray()
	for sommet in sommets:
		bande.append(Vector2(sommet.x, sommet.y / frise + 0.5) if frise > 0.0 else Vector2(0.0, -9.0))
		clartes.append(Color(0.35, 0.0, 0.0))
	donnees[Mesh.ARRAY_TEX_UV] = bande
	donnees[Mesh.ARRAY_COLOR] = clartes
	var taillee := ArrayMesh.new()
	taillee.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, donnees)
	return maille(taillee, matiere)


## Un sol de vieilles dalles, le dessus à la hauteur 0, une rangée sur deux décalée.
static func pavage(largeur: float, long: float, epaisseur: float, matiere: Material) -> MultiMeshInstance3D:
	var rangees := maxi(roundi(long / 1.9), 1)
	var colonnes := maxi(roundi(largeur / 2.3), 1)
	var profond := long / rangees
	var large := largeur / colonnes
	var places := []
	for i in rangees:
		var bords := range(colonnes + 1).map(func(k: int) -> float: return k * large)
		if i % 2 == 1:
			bords = [0.0] + range(colonnes).map(func(k: int) -> float: return (k + 0.5) * large) + [largeur]
		for k in bords.size() - 1:
			var cote: float = bords[k + 1] - bords[k]
			places.append(Transform3D(Basis.from_scale(Vector3(cote * 0.985 / DALLE_M, epaisseur / 0.4, profond * 0.985 / DALLE_M)),
				Vector3((bords[k] + bords[k + 1] - largeur) / 2.0, 0.0, (i + 0.5) * profond - long / 2.0)))
	return dalles(maillage("Dalle3"), places, matiere)


## Le même maillage à plusieurs [param places], chacun un peu plus clair ou plus sombre.
static func dalles(forme: Mesh, places: Array, matiere: Material) -> MultiMeshInstance3D:
	var toutes := MultiMesh.new()
	toutes.transform_format = MultiMesh.TRANSFORM_3D
	toutes.use_colors = true
	toutes.mesh = forme
	toutes.instance_count = places.size()
	for i in places.size():
		toutes.set_instance_transform(i, places[i])
		toutes.set_instance_color(i, Color(fposmod(i * 0.618, 1.0), 0.0, 0.0))
	var noeud := MultiMeshInstance3D.new()
	noeud.multimesh = toutes
	noeud.material_override = matiere
	noeud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return noeud


static func maille(forme: Mesh, matiere: Material) -> MeshInstance3D:
	var noeud := MeshInstance3D.new()
	noeud.mesh = forme
	noeud.material_override = matiere
	noeud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return noeud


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
static func gravure(traits: Array, demi_largeur: float, teinte_voulue: Color, force := 1.0) -> MeshInstance3D:
	var outil := SurfaceTool.new()
	outil.begin(Mesh.PRIMITIVE_TRIANGLES)
	for points: PackedVector2Array in traits:
		_graver(outil, points, demi_largeur)
	var matiere := ShaderMaterial.new()
	matiere.shader = GRAVURE
	matiere.set_shader_parameter("teinte", teinte_voulue)
	matiere.set_shader_parameter("force", force)
	return maille(outil.commit(), matiere)


## Les mêmes traits, creusés dans le sol : y vers -Z.
static func sillon(traits: Array, demi_largeur: float, teinte_voulue: Color, force := 1.0) -> MeshInstance3D:
	var noeud := gravure(traits, demi_largeur, teinte_voulue, force)
	noeud.rotation.x = -PI / 2.0
	return noeud


static func rond(rayon: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in 49:
		points.append(Vector2.from_angle(TAU * i / 48.0) * rayon)
	points[48] = points[0]
	return points


## La foudre d'un trait gravé prend la couleur d'une charge ; sans charge, [param repos].
static func charger(trait_grave: MeshInstance3D, charge: int, repos := REPOS) -> void:
	var matiere: ShaderMaterial = trait_grave.material_override
	matiere.set_shader_parameter("teinte", teinte(charge))
	matiere.set_shader_parameter("force", repos if charge == RIEN else 1.0)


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
