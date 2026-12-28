extends RefCounted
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
