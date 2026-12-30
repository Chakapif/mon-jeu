extends RefCounted
## =============================================================================
## voie.gd — La voie du train : sa courbe, son talus, ses rails
## =============================================================================
## Son tracé est dans gare.json (« trace »), un par carte. Deux sortes :
## - une impasse, tout droit de la gare à la galerie : au retour, le train recule ;
## - une boucle : il sort de la galerie, longe le quai et rentre dans la même galerie, la
##   locomotive toujours devant. Les premiers et les derniers mètres (COMMUN) sont la même
##   voie.
##
## La courbe est celle de Godot (Curve3D) ; gare.gd y fait rouler le train. Le talus et
## les rails d'une boucle la suivent par balayer(), fait ici : CSGPolygon3D sait le faire
## aussi, mais seulement à l'image suivante, trop tard pour ce qui lit les obstacles au
## chargement.

const Decoupe := preload("res://scripts/decoupe_maillage.gd")
const Tunnel := preload("res://scripts/tunnel.gd")

## Ce que le début et la fin d'une boucle ont en commun : du fond de la galerie au
## croisement (m).
const COMMUN := 52.0
const PAS := 1.0            # m entre deux tranches
const HAUT_DU_RAIL := 0.14
const LARGE_DU_RAIL := 0.07
const PAS_TRAVERSES := 0.75
## La terre de la galerie est claire ; dehors, sur la lande, elle est plus sombre.
const TEINTE_DU_TALUS := Color(0.42, 0.4, 0.39)
## Le talus, coupé en travers : des bords en pente, qu'on passe à pied (34 degrés).
const TALUS := [Vector2(-4.0, -1.75), Vector2(-1.7, -0.2), Vector2(1.7, -0.2), Vector2(4.0, -1.75)]


## [param points] : [x, y, z], ou avec ses deux poignées, [x, y, z, celle d'arrivée (3),
## celle de départ (3)].
static func courbe(points: Array) -> Curve3D:
	var voie := Curve3D.new()
	for p: Array in points:
		if p.size() == 9:
			voie.add_point(Vector3(p[0], p[1], p[2]), Vector3(p[3], p[4], p[5]), Vector3(p[6], p[7], p[8]))
		else:
			voie.add_point(Vector3(p[0], p[1], p[2]))
	return voie


static func droite(longueur: float, hauteur: float) -> Curve3D:
	var voie := Curve3D.new()
	voie.add_point(Vector3(0.0, hauteur, -longueur / 2.0))
	voie.add_point(Vector3(0.0, hauteur, longueur / 2.0))
	return voie


## La place et le sens de la voie à [param distance] mètres de son début, l'avant vers -Z.
static func repere(voie: Curve3D, distance: float) -> Transform3D:
	var devant := voie.sample_baked(minf(distance + 0.5, voie.get_baked_length())) \
		- voie.sample_baked(maxf(distance - 0.5, 0.0))
	return Transform3D(Basis.looking_at(devant), voie.sample_baked(distance))


## Une impasse : un talus droit par morceaux, et les rails de [param modele].
static func poser_droit(parent: Node3D, voie: Curve3D, modele: PackedScene) -> void:
	var talus := StaticBody3D.new()
	talus.name = "Talus"
	parent.add_child(talus)
	for i in voie.point_count - 1:
		var a := voie.get_point_position(i)
		var b := voie.get_point_position(i + 1)
		var ou := Transform3D(Basis.looking_at(b - a), (a + b) / 2.0)
		ou.origin -= ou.basis.y * 1.05
		var taille := Vector3(3.4, 2.0, a.distance_to(b) + 0.06)
		Tunnel.boite(talus, taille, Vector3.ZERO, Tunnel.matiere(Tunnel.TERRE)).transform = ou
		var forme := BoxShape3D.new()
		forme.size = taille
		var collision := CollisionShape3D.new()
		collision.shape = forme
		collision.transform = ou
		talus.add_child(collision)
	var rails: Node3D = modele.instantiate()
	var dessin: MeshInstance3D = rails.find_children("*", "MeshInstance3D", true, false)[0]
	var dans_le_modele := dessin.transform
	# 18 m dans le modèle : on n'en garde que le milieu, qui suit mieux la pente.
	var pas := 6.0
	var en_trop: Array[Array] = []
	for cote: float in [-1.0, 1.0]:
		en_trop.append(Decoupe.boite(AABB(Vector3(cote * (pas / 2.0 + 10.0) - 10.0, -5.0, -5.0),
			Vector3(20.0, 10.0, 10.0)), dans_le_modele.affine_inverse()))
	var morceau := MultiMesh.new()
	morceau.transform_format = MultiMesh.TRANSFORM_3D
	morceau.mesh = Decoupe.retirer(dessin.mesh, en_trop)
	# Le modèle n'a pas de couleur : deux surfaces blanches, les rails puis les traverses.
	morceau.mesh.surface_set_material(0, Tunnel.acier())
	morceau.mesh.surface_set_material(1, Tunnel.bois())
	morceau.instance_count = floori(voie.get_baked_length() / pas)
	for i in morceau.instance_count:
		var d := pas * (i + 0.5)
		var vers := (voie.sample_baked(d + 1.0) - voie.sample_baked(d - 1.0)).normalized()
		morceau.set_instance_transform(i, Transform3D(Basis.looking_at(vers), voie.sample_baked(d))
			* Transform3D(Basis(Vector3.UP, PI / 2.0) * Basis.from_scale(Vector3(1.0, 1.3, 1.6)), Vector3.ZERO)
			* dans_le_modele)
	rails.free()
	var pose := MultiMeshInstance3D.new()
	pose.name = "Rails"
	pose.multimesh = morceau
	parent.add_child(pose)


## Une boucle : le talus, solide, entre deux distances.
static func poser_le_talus(parent: Node3D, voie: Curve3D, de: float, a: float) -> void:
	var talus := StaticBody3D.new()
	talus.name = "Talus"
	parent.add_child(talus)
	var dessin := MeshInstance3D.new()
	dessin.mesh = balayer(voie, de, a, PackedVector2Array(TALUS))
	var terre: StandardMaterial3D = Tunnel.matiere(Tunnel.TERRE).duplicate()
	terre.albedo_color = TEINTE_DU_TALUS
	dessin.material_override = terre
	dessin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF  # bas et en pente : elle ne se verrait pas
	talus.add_child(dessin)
	var collision := CollisionShape3D.new()
	var forme := dessin.mesh.create_trimesh_shape()
	forme.backface_collision = true
	collision.shape = forme
	talus.add_child(collision)


## Les deux rails et les traverses, entre deux distances. [param ecartement] : d'un rail
## à l'autre (m).
static func poser_les_rails(parent: Node3D, voie: Curve3D, de: float, a: float, ecartement: float) -> void:
	for cote: float in [-1.0, 1.0]:
		var x := cote * ecartement / 2.0
		var rail := MeshInstance3D.new()
		rail.name = "RailGauche" if cote < 0.0 else "RailDroit"
		var bord := LARGE_DU_RAIL / 2.0
		rail.mesh = balayer(voie, de, a, PackedVector2Array([Vector2(x - bord, -HAUT_DU_RAIL),
			Vector2(x - bord, 0.0), Vector2(x + bord, 0.0), Vector2(x + bord, -HAUT_DU_RAIL)]))
		rail.material_override = Tunnel.acier()
		rail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(rail)
	var bois := BoxMesh.new()
	bois.size = Vector3(ecartement + 0.9, 0.16, 0.26)
	bois.material = Tunnel.bois()
	var traverses := MultiMesh.new()
	traverses.transform_format = MultiMesh.TRANSFORM_3D
	traverses.mesh = bois
	traverses.instance_count = floori((a - de) / PAS_TRAVERSES)
	for i in traverses.instance_count:
		traverses.set_instance_transform(i, repere(voie, de + PAS_TRAVERSES * (i + 0.5))
			* Transform3D(Basis.IDENTITY, Vector3.DOWN * (HAUT_DU_RAIL + 0.06)))
	var pose := MultiMeshInstance3D.new()
	pose.name = "Traverses"
	pose.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pose.multimesh = traverses
	parent.add_child(pose)


## La forme obtenue en tirant [param profil] le long de la voie. Profil vu de derrière,
## x à droite, y en haut, dans le sens des aiguilles d'une montre.
static func balayer(voie: Curve3D, de: float, a: float, profil: PackedVector2Array) -> ArrayMesh:
	var outil := SurfaceTool.new()
	outil.begin(Mesh.PRIMITIVE_TRIANGLES)
	outil.set_smooth_group(-1)  # des arêtes nettes
	var tranches := ceili((a - de) / PAS)
	var avant := PackedVector3Array()
	for i in tranches + 1:
		var ou := repere(voie, lerpf(de, a, float(i) / tranches))
		var ici := PackedVector3Array()
		for point in profil:
			ici.append(ou * Vector3(point.x, point.y, 0.0))
		for j in (profil.size() if i > 0 else 0):
			var k := (j + 1) % profil.size()
			for sommet: Vector3 in [avant[j], ici[j], ici[k], avant[j], ici[k], avant[k]]:
				outil.add_vertex(sommet)
		avant = ici
	outil.generate_normals()
	return outil.commit()
