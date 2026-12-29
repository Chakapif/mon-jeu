extends RefCounted
## =============================================================================
## voie.gd — La voie du train : une boucle, pour qu'il ne recule jamais
## =============================================================================
## Il sort de la galerie, monte vers le château, longe le quai devant la porte sud,
## redescend et rentre dans la même galerie : la locomotive est toujours devant. Les
## premiers et les derniers mètres (COMMUN) sont la même voie.
##
## La courbe est celle de Godot (Curve3D) ; gare.gd y fait rouler le train. Le talus et
## les rails la suivent par balayer(), fait ici : CSGPolygon3D sait le faire aussi, mais
## seulement à l'image suivante, trop tard pour ce qui lit les obstacles au chargement.

const Tunnel := preload("res://scripts/tunnel.gd")

## Point, poignée d'arrivée, poignée de départ. y : le dessus des rails, toujours
## au-dessus du sol des deux cartes (outils/terrain_source.csv).
const POINTS := [
	[Vector3(104.5, 0.35, 197.0), Vector3.ZERO, Vector3.ZERO],  # le fond de la galerie
	[Vector3(104.5, 0.35, 145.0), Vector3.ZERO, Vector3.ZERO],
	[Vector3(104.5, 0.55, 120.0), Vector3.ZERO, Vector3.ZERO],
	[Vector3(104.5, 1.0, 100.0), Vector3.ZERO, Vector3.ZERO],
	[Vector3(104.5, 1.1, 80.0), Vector3.ZERO, Vector3.ZERO],
	[Vector3(104.5, 1.35, 57.0), Vector3(0.0, 0.0, 5.0), Vector3(0.0, -0.1, -7.18)],
	[Vector3(91.5, 0.45, 44.0), Vector3(7.18, 0.1, 0.0), Vector3.ZERO],  # le long du quai
	[Vector3(80.0, 0.45, 44.0), Vector3.ZERO, Vector3(-7.18, 0.0, 0.0)],
	[Vector3(67.0, 1.25, 57.0), Vector3(0.0, -0.35, -7.18), Vector3(0.0, 0.25, 5.0)],
	[Vector3(67.0, 1.95, 72.0), Vector3(0.0, 0.0, -5.0), Vector3(0.0, 0.0, 4.0)],
	[Vector3(67.0, 1.75, 84.0), Vector3(0.0, 0.15, -4.0), Vector3(0.0, -0.2, 4.0)],
	[Vector3(67.0, 0.85, 98.0), Vector3(0.0, 0.3, -6.0), Vector3(0.0, -0.8, 28.0)],
	[Vector3(104.5, 0.35, 145.0), Vector3(0.0, 0.0, -24.0), Vector3.ZERO],  # les deux voies se rejoignent
	[Vector3(104.5, 0.35, 197.0), Vector3.ZERO, Vector3.ZERO],
]
const COMMUN := 52.0
const PAS := 1.0            # m entre deux tranches
const HAUT_DU_RAIL := 0.14
const LARGE_DU_RAIL := 0.07
const PAS_TRAVERSES := 0.75
## Le talus, coupé en travers : des bords en pente, qu'on passe à pied (34 degrés).
const TALUS := [Vector2(-4.0, -1.75), Vector2(-1.7, -0.2), Vector2(1.7, -0.2), Vector2(4.0, -1.75)]


static func boucle() -> Curve3D:
	var voie := Curve3D.new()
	for point: Array in POINTS:
		voie.add_point(point[0], point[1], point[2])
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


## Le talus, solide, entre deux distances.
static func poser_le_talus(parent: Node3D, voie: Curve3D, de: float, a: float) -> void:
	var talus := StaticBody3D.new()
	talus.name = "Talus"
	parent.add_child(talus)
	var dessin := MeshInstance3D.new()
	dessin.mesh = balayer(voie, de, a, PackedVector2Array(TALUS))
	dessin.material_override = Tunnel.matiere(Tunnel.TERRE)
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
