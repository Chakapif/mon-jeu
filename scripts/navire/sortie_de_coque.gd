extends RefCounted
## =============================================================================
## sortie_de_coque.gd — Le navire n'enferme personne dans sa coque
## =============================================================================
## Le navire avance d'un bloc (pont_du_navire.gd) : qui se tient sur sa route se retrouve sous
## le pont, entre ses flancs, où il n'y a rien à faire et d'où rien ne sort. Celui-là est
## reposé dehors, au sol, contre le flanc du côté de la côte (x du navire), au premier endroit
## où son corps ne touche plus le navire. Sur le pont, personne n'est déplacé.
##
## Pour un navire d'une autre taille, à revoir : la boîte du pont (« navire.pont »,
## navire_fantome.json ; « de_y » sous le pont le plus bas, sinon on sort ceux qui sont à bord,
## et pas de cale où descendre), HAUT_M, LOIN_M, BOUTS_M, et le côté de la côte, son +x.

const POITRINE_M := 0.9
const HAUT_M := 30.0     # plus haut que ses mâts
const PAS_M := 0.5
const LOIN_M := 14.0     # au-delà du flanc, on ne cherche plus
const SOL_M := 40.0
const BOUTS_M := 6.0     # la coque dépasse la boîte du pont, à la proue et à la poupe


## Vrai si [param corps] est dans la coque : plus bas que le pont, et sous lui ou entre les flancs.
static func enferme(pont: CollisionObject3D, corps: Node3D, boite: Dictionary) -> bool:
	var ici := pont.to_local(corps.global_position)
	if absf(ici.x) > float(boite["demi_x"]) or ici.z < float(boite["de_z"]) - BOUTS_M or ici.z > float(boite["a_z"]) + BOUTS_M \
			or ici.y >= float(boite["de_y"]):
		return false
	if _entre_les_flancs(pont, corps, corps.global_position, boite):
		return true
	if ici.z < float(boite["de_z"]) or ici.z > float(boite["a_z"]):
		return false
	var de := corps.global_position + Vector3.UP * POITRINE_M
	return _rayon(pont, corps, de, de + Vector3.UP * HAUT_M, true).get("collider") == pont


# Entre le bord du pont et le flanc, une bande n'a rien au-dessus d'elle : le corps y tient sans
# toucher le navire, et il est encore dedans. Du navire des deux côtés, à la poitrine.
static func _entre_les_flancs(pont: CollisionObject3D, corps: CollisionObject3D, ou: Vector3, boite: Dictionary) -> bool:
	var demi := float(boite["demi_x"])
	if absf(pont.to_local(ou).x) > demi:
		return false
	var de := ou + Vector3.UP * POITRINE_M
	return [1.0, -1.0].all(func(cote: float) -> bool:
		return _rayon(pont, corps, de, de + pont.global_basis.x * cote * (2.0 * demi + 1.0), true).get("collider") == pont)


## Sort [param corps] de la coque s'il y est. Renvoie où il est reposé, ou null : il n'y était
## pas, ou aucune place n'est libre le long du flanc (à l'appelant de choisir).
static func sortir(pont: CollisionObject3D, corps: CharacterBody3D, boite: Dictionary) -> Variant:
	if not enferme(pont, corps, boite):
		return null
	var forme := corps.get_node_or_null("Collision") as CollisionShape3D
	var pas := 0.0
	while pas <= float(boite["demi_x"]) + LOIN_M:
		pas += PAS_M
		var ou := corps.global_position + pont.global_basis.x * pas
		var sol := _rayon(pont, corps, ou + Vector3.UP * SOL_M, ou + Vector3.DOWN * SOL_M, false)
		if sol.is_empty():
			continue
		ou.y = sol["position"].y + 0.1
		if _entre_les_flancs(pont, corps, ou, boite) or _touche_le_navire(pont, corps, forme, ou):
			continue
		corps.velocity = Vector3.ZERO
		corps.global_position = ou
		corps.reset_physics_interpolation()
		return ou
	return null


static func _touche_le_navire(pont: CollisionObject3D, corps: CharacterBody3D, forme: CollisionShape3D, ou: Vector3) -> bool:
	var de := ou + Vector3.UP * POITRINE_M
	if _rayon(pont, corps, de, de + Vector3.UP * HAUT_M, true).get("collider") == pont:
		return true  # encore dessous
	if forme == null:
		return false
	var demande := PhysicsShapeQueryParameters3D.new()
	demande.shape = forme.shape
	demande.transform = Transform3D(Basis.IDENTITY, ou + forme.position)
	demande.collision_mask = pont.collision_layer
	demande.exclude = [corps.get_rid()]
	return corps.get_world_3d().direct_space_state.intersect_shape(demande, 16).any(
		func(touche: Dictionary) -> bool: return touche["collider"] == pont)


# Le premier corps touché ; [param navire] : le navire seul compte, sinon tout sauf lui.
static func _rayon(pont: CollisionObject3D, corps: CollisionObject3D, de: Vector3, a: Vector3, navire: bool) -> Dictionary:
	var sauf: Array[RID] = [corps.get_rid()]
	if not navire:
		sauf.append(pont.get_rid())
	for essai in 8:
		var touche := pont.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(de, a, pont.collision_layer, sauf))
		if touche.is_empty() or not navire or touche["collider"] == pont:
			return touche
		sauf.append(touche["rid"])
	return {}
