extends RefCounted
const Calques := preload("res://scripts/calques.gd")
## place_du_portail.gd — Où poser le portail noir au sommet de l'île la plus haute :
## à côté du tremplin, à plus de 7 m, loin du bord, sans arbre ni pont dessus.


## La place dans le monde, tournée vers le milieu de l'île. [param iles] : le nœud
## de iles_volantes.gd, une fois les îles là.
static func trouver(iles: Node3D) -> Transform3D:
	var fiche: Dictionary = ReglagesBossFinal.lire("ossature")["portail"]
	var sommet: int = iles.positions.size() - 1
	var milieu: Vector3 = iles.centre(sommet)
	var rayon: float = iles.positions[sommet].w - float(fiche["du_bord"])
	var tremplin: Vector3 = iles._point_tremplin()
	var de := float(fiche["du_tremplin"][0])
	var a := float(fiche["du_tremplin"][1])
	var meilleure := milieu
	var note_meilleure := -INF
	for pas in 5:
		for cran in 72:
			var point := tremplin + Vector3.FORWARD.rotated(Vector3.UP, cran * TAU / 72.0) \
				* lerpf(de, a, pas / 4.0)
			if point.distance_to(milieu) > rayon:
				continue
			var note := minf(_degagement(iles, sommet, point), float(fiche["degage"])) - pas * 0.1
			if note > note_meilleure:
				note_meilleure = note
				meilleure = point
	var vers := milieu - meilleure
	var base := Basis.looking_at(vers) if vers.length() > 0.5 else Basis.IDENTITY
	return iles.global_transform * Transform3D(base, meilleure)


## La place du coffre du Néant : quelques pas devant le [param portail], de face si rien
## n'y pousse, tournée vers lui.
static func du_coffre(iles: Node3D, portail: Transform3D) -> Transform3D:
	var fiche: Dictionary = ReglagesBossFinal.lire("ossature")["recompense"]
	var ici := iles.global_transform.affine_inverse() * portail
	var sommet: int = iles.positions.size() - 1
	var meilleure := ici
	var note_meilleure := -INF
	for degres: float in [0.0, 15.0, -15.0, 30.0, -30.0, 45.0, -45.0]:
		var place := ici * Transform3D(Basis(Vector3.UP, deg_to_rad(degres)), Vector3.ZERO) \
			.translated_local(Vector3.FORWARD * float(fiche["du_portail_m"]))
		var note := minf(_degagement(iles, sommet, place.origin), float(fiche["rayon"])) - absf(degres) / 100.0
		if note > note_meilleure:
			note_meilleure = note
			meilleure = place
	return iles.global_transform * meilleure


## Où arrive celui qui a gagné : debout devant le [param coffre], tourné vers lui.
static func face_au_coffre(coffre: Node3D) -> Transform3D:
	var loin := float(ReglagesBossFinal.lire("ossature")["recompense"]["du_joueur_m"])
	var la := coffre.global_transform.translated_local(Vector3.BACK * loin)
	var sol := _touche(coffre.get_world_3d().direct_space_state, la.origin + Vector3.UP * 2.0, la.origin + Vector3.DOWN * 4.0)
	if not sol.is_empty():
		la.origin = sol["position"]
	return la.translated(Vector3.UP * 0.1)


## Une place libre à quelques pas de [param joueur], devant lui si possible, au sol.
static func devant(joueur: CharacterBody3D) -> Transform3D:
	var loin := float(ReglagesBossFinal.lire("ossature")["recompense"]["du_joueur_m"])
	var monde := joueur.get_world_3d().direct_space_state
	var ici := joueur.global_position
	var face := Vector3(sin(joueur.cap), 0.0, cos(joueur.cap))
	for degres: float in [0.0, 45.0, -45.0, 90.0, -90.0, 135.0, -135.0, 180.0]:
		var vers := face.rotated(Vector3.UP, deg_to_rad(degres))
		var haut := ici + Vector3.UP * 1.2
		var bout := haut + vers * loin
		if not _touche(monde, haut, bout + vers * 1.5).is_empty():
			continue
		var sol := _touche(monde, bout, bout + Vector3.DOWN * 4.0)
		if not sol.is_empty():
			return Transform3D(Basis.looking_at(vers), sol["position"])
	return Transform3D(Basis.looking_at(face), ici + face * loin)


static func _touche(monde: PhysicsDirectSpaceState3D, de: Vector3, a: Vector3) -> Dictionary:
	return monde.intersect_ray(PhysicsRayQueryParameters3D.create(de, a, Calques.DECOR))


# Distance à ce qui pousse là ou au passage le plus proche.
static func _degagement(iles: Node3D, sommet: int, point: Vector3) -> float:
	var plus_pres := INF
	for nom: String in iles.plantations:
		for place: Transform3D in iles.plantations[nom]:
			if absf(place.origin.y - point.y) < 5.0:
				plus_pres = minf(plus_pres, place.origin.distance_to(point))
	for trajet: Array in iles.trajets:
		for entree: Vector3 in [trajet[1], trajet[2]]:
			if entree.distance_to(iles.centre(sommet)) <= iles.positions[sommet].w + 1.0:
				plus_pres = minf(plus_pres, entree.distance_to(point) - iles.LARGEUR / 2.0)
	return plus_pres
