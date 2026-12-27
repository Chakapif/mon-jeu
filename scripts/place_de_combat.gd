extends RefCounted
## =============================================================================
## place_de_combat.gd — Où un gros ennemi peut se tenir pour se battre
## =============================================================================
## Au sec, rien au-dessus ni dans son corps, à 12 m au moins de l'escalier des
## îles, et atteignable à pied en ligne droite. Les îles et l'escalier sont
## évités même avant d'être sortis. "monde" : un nœud 3D de la carte.
## (La navigation de Godot ne convient pas ici : sa carte couvre le fond du lac
## et ignore les îles.)

const NIVEAU_EAU := -0.55
const MARGE_ESCALIER := 12.0
const RAYON := 4.0        # la place qu'occupe son corps
const HAUTEUR := 12.0     # à laisser libre au-dessus de lui
const MARCHE := 1.0       # dénivelé toléré d'un mètre au suivant


## La hauteur du terrain sous un point, sans les créatures, les îles ni leur
## escalier. null : aucun sol.
static func terrain(monde: Node3D, point: Vector3) -> Variant:
	var touche := _rayon(monde, point + Vector3.UP * 0.5, point + Vector3.DOWN * 80.0)
	return touche["position"].y if not touche.is_empty() else null


static func libre(monde: Node3D, point: Vector3) -> bool:
	var sol: Variant = terrain(monde, point + Vector3.UP * 4.0)
	if sol == null or sol < NIVEAU_EAU + 0.1:
		return false
	for i in 8:
		var bord := point + Vector3.FORWARD.rotated(Vector3.UP, i * TAU / 8.0) * RAYON
		var y: Variant = terrain(monde, bord + Vector3.UP * 4.0)
		if y == null or y < NIVEAU_EAU + 0.1 or absf(y - sol) > 1.5:
			return false
	if _pres_des_iles(monde, point):
		return false
	var boite := BoxShape3D.new()
	boite.size = Vector3(RAYON * 2.0, HAUTEUR, RAYON * 2.0)
	var demande := PhysicsShapeQueryParameters3D.new()
	demande.shape = boite
	demande.transform = Transform3D(Basis.IDENTITY,
		Vector3(point.x, sol + 1.6 + HAUTEUR / 2.0, point.z))
	return monde.get_world_3d().direct_space_state.intersect_shape(demande, 32).all(
		func(t): return t["collider"] is CharacterBody3D or _est_une_ile(t["collider"]))


## Vrai si on y va de "depart" tout droit, au sec, sans marche ni mur.
static func accessible(monde: Node3D, depart: Vector3, arrivee: Vector3) -> bool:
	var longueur := Vector2(arrivee.x - depart.x, arrivee.z - depart.z).length()
	var avant_y: Variant = terrain(monde, depart + Vector3.UP * 4.0)
	var yeux := Vector3.ZERO
	for i in int(ceil(longueur)) + 1:
		var ici := depart.lerp(arrivee, minf(float(i) / maxf(longueur, 0.01), 1.0))
		var y: Variant = terrain(monde, Vector3(ici.x, (avant_y if avant_y != null else ici.y) + 3.0, ici.z))
		if y == null or y < NIVEAU_EAU or (avant_y != null and absf(y - avant_y) > MARCHE):
			return false
		avant_y = y
		var tete := Vector3(ici.x, y + 2.5, ici.z)
		if i > 0 and not _rayon(monde, yeux, tete).is_empty():
			return false
		yeux = tete
	return true


## La place libre la plus proche de "vers", atteignable depuis "depuis" ; null
## s'il n'y en a pas.
static func chercher(monde: Node3D, depuis: Vector3, vers: Vector3) -> Variant:
	var candidats: Array[Vector3] = []
	for distance: float in [6.0, 10.0, 15.0, 20.0, 26.0, 34.0]:
		for i in 16:
			candidats.append(depuis + Vector3.FORWARD.rotated(Vector3.UP, i * TAU / 16.0) * distance)
	candidats.sort_custom(func(a: Vector3, b: Vector3):
		return a.distance_squared_to(vers) < b.distance_squared_to(vers))
	for point in candidats:
		if libre(monde, point) and accessible(monde, depuis, point):
			point.y = terrain(monde, point + Vector3.UP * 4.0)
			return point
	return null


# Trop près de l'escalier, ou sous une île ou un pont.
static func _pres_des_iles(monde: Node3D, point: Vector3) -> bool:
	var ici := Vector2(point.x, point.z)
	for iles: Node3D in monde.get_tree().get_nodes_in_group("iles_volantes"):
		var trajets: Array = iles._calculer_trajets()
		for t in trajets.size():
			var a: Vector3 = iles.to_global(trajets[t][0])
			var b: Vector3 = iles.to_global(trajets[t][3])
			var proche := Geometry2D.get_closest_point_to_segment(ici, Vector2(a.x, a.z), Vector2(b.x, b.z))
			var escalier: bool = t == 0 and iles.ile_escalier >= 0
			if proche.distance_to(ici) < (MARGE_ESCALIER if escalier else RAYON):
				return true
		for i in iles.positions.size():
			var centre: Vector3 = iles.to_global(iles.centre(i))
			if Vector2(centre.x, centre.z).distance_to(ici) < iles.positions[i].w + RAYON:
				return true
	return false


static func _est_une_ile(noeud: Node) -> bool:
	while noeud != null:
		if noeud.is_in_group("iles_volantes"):
			return true
		noeud = noeud.get_parent()
	return false


# Premier décor touché : ni les créatures ni les îles.
static func _rayon(monde: Node3D, de: Vector3, a: Vector3) -> Dictionary:
	var exclus: Array[RID] = []
	for essai in 30:
		var touche := monde.get_world_3d().direct_space_state.intersect_ray(
			PhysicsRayQueryParameters3D.create(de, a, 1, exclus))
		if touche.is_empty():
			return touche
		if not touche["collider"] is CharacterBody3D and not _est_une_ile(touche["collider"]):
			return touche
		exclus.append(touche["rid"])
	return {}
