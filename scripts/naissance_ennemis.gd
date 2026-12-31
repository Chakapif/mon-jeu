extends RefCounted
## =============================================================================
## naissance_ennemis.gd — Où un ennemi peut naître : ni dans les murs, ni sous les yeux
## =============================================================================
## L'enceinte du château : vagues.json, « enceinte » (la carte d'essai la remplit ; vide,
## tout est permis). Le héros dedans, une vague part de dehors, devant la porte la plus
## proche : ouverte, elle entre ; fermée, elle la frappe jusqu'à ce qu'elle cède.
## Exceptions voulues, qui ne passent pas par ici : ceux qui sortent de terre avec leur
## animation (nécromancien, météorites) et les boss dans leur arène.

## Dehors, devant la porte (ou le mur), en m : là où la vague part.
const DEHORS_M := 6.0
const MURS := 1  # le calque des murs et du sol
const LARGEUR_M := 0.9  # de son milieu au bout de son arme


## Le rectangle de l'enceinte, à plat (x, z) ; vide sans enceinte sur cette carte.
static func enceinte() -> Rect2:
	var bords: Array = Catalogue.reglages_vagues().get("enceinte", [])
	if bords.size() != 4:
		return Rect2()
	return Rect2(bords[0], bords[1], float(bords[2]) - float(bords[0]), float(bords[3]) - float(bords[1]))


static func dans_l_enceinte(point: Vector3) -> bool:
	var rectangle := enceinte()
	return rectangle.has_area() and rectangle.has_point(Vector2(point.x, point.z))


## "" s'il peut naître en [param point] ; sinon pourquoi pas. Sans enceinte sur la carte, tout
## est permis : les autres cartes ne changent pas.
## [param taille] : sa hauteur ; un éléphant dépasse d'un mur qui cache un squelette.
static func refus(vue: Viewport, point: Vector3, heros: Vector3, taille := 1.8) -> String:
	if not enceinte().has_area():
		return ""
	if dans_l_enceinte(point):
		return "dans l'enceinte"
	var camera := vue.get_camera_3d() if vue != null else null
	if sous_les_yeux(camera, point, heros, taille):
		return "sous les yeux du joueur"
	return ""


## Vrai si le joueur pourrait le voir naître : à l'écran, c'est vu. Une seule exception, le héros dans
## l'enceinte : la vague part de derrière la porte, et les murs la cachent. Il suffit alors qu'ils la
## cachent tout entière. Sans cela, un héros qui regardait la porte du château depuis la cour ou le
## toit du donjon empêchait la vague de venir. [param heros] : où il est.
static func sous_les_yeux(camera: Camera3D, point: Vector3, heros: Vector3, taille := 1.8) -> bool:
	if camera == null or not camera.is_position_in_frustum(point + Vector3.UP):
		return false
	if not dans_l_enceinte(heros):
		return true
	var espace := camera.get_world_3d().direct_space_state
	var corps: Array[RID] = []  # le héros ne cache rien : la caméra est dans son dos
	for joueur: Node in camera.get_tree().get_nodes_in_group("joueur"):
		if joueur is CollisionObject3D:
			corps.append(joueur.get_rid())
	# Des pieds à la tête, et d'une épaule à l'autre, armes comprises : rien ne doit dépasser.
	for cote: float in [-LARGEUR_M, 0.0, LARGEUR_M]:
		for haut: float in [0.2, taille * 0.5, taille + 0.4]:
			var la := point + camera.global_basis.x * cote + Vector3.UP * haut
			if espace.intersect_ray(PhysicsRayQueryParameters3D.create(camera.global_position, la, MURS, corps)).is_empty():
				return true
	return false


## Le héros est dans l'enceinte : {"depart", "porte", "ouverte"}, d'où la vague part (dehors,
## devant la porte la plus proche de lui, ouverte, fermée ou enfoncée) et laquelle. Ouverte,
## elle entre par là ; fermée, son chemin y bute et elle la frappe (ennemi.gd, forcer()).
## {} s'il est dehors.
static func vers_la_porte(arbre: SceneTree, heros: Vector3) -> Dictionary:
	if not dans_l_enceinte(heros):
		return {}
	var chateau := arbre.get_first_node_in_group("chateau_cassable")
	var choix := {}
	for porte: Node3D in chateau.portes.values() if chateau != null else []:
		if choix.is_empty() or heros.distance_squared_to(porte.global_position) < heros.distance_squared_to(choix["point"]):
			var sens := porte.global_basis.z.normalized() * DEHORS_M
			var depart := porte.global_position + (sens if not dans_l_enceinte(porte.global_position + sens) else -sens)
			choix = {"depart": depart, "porte": porte.reglages["nom"], "ouverte": porte.ouverte or porte.est_perce(),
				"point": porte.global_position}
	if not choix.is_empty():
		return choix
	# Sans porte : devant le mur le plus proche du héros, dehors.
	var r := enceinte()
	var x := heros.x - r.position.x
	var z := heros.z - r.position.y
	var ecarts := {Vector3(r.position.x - DEHORS_M, heros.y, heros.z): x,
		Vector3(r.end.x + DEHORS_M, heros.y, heros.z): r.size.x - x,
		Vector3(heros.x, heros.y, r.position.y - DEHORS_M): z,
		Vector3(heros.x, heros.y, r.end.y + DEHORS_M): r.size.y - z}
	var depart: Vector3 = ecarts.keys().reduce(func(a: Vector3, b: Vector3) -> Vector3: return a if ecarts[a] <= ecarts[b] else b)
	return {"depart": depart, "porte": "le mur le plus proche", "ouverte": false, "point": depart}
