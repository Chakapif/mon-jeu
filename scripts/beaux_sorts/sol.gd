extends RefCounted
## =============================================================================
## sol.gd — Le maillage posé sur le relief pour une zone de sort
## =============================================================================
## Pas les Decal de Godot : ils traversent les murs, et gl_compatibility n'en montre que 8
## par surface, or le terrain n'en est qu'une.
## Le bord du maillage est le bord de la zone de dégâts, avec les règles de
## explosion.gd : même rayon, et rien derrière un mur.

const Explosion := preload("res://scripts/explosion.gd")
const Calques := preload("res://scripts/calques.gd")

const TRANCHES := 32
const ANNEAUX := 3
## On ne cherche le sol qu'à cette distance au-dessus et au-dessous du centre.
const MONTEE := 1.5
const DESCENTE := 4.0


## Rayon, au sol, d'une explosion de [param rayon] dont le centre est à
## [param hauteur] du sol. Un corps debout est touché jusqu'à cette distance.
static func rayon_au_sol(rayon: float, hauteur: float) -> float:
	var vide := maxf(hauteur - Explosion.TAILLE_CORPS, 0.0)
	return sqrt(maxf(rayon * rayon - vide * vide, 0.0))


## Point du sol sous [param point] ({} s'il n'y en a pas assez près).
static func sous(monde: Node3D, point: Vector3, descente := DESCENTE) -> Dictionary:
	return _rayon(monde, point + Vector3.UP * 0.3, point + Vector3.DOWN * descente)


## Maillage rond autour de [param centre] (repère du monde, centré sur
## l'origine : poser le nœud en [param centre]). null sans sol dessous.
## [param coupee] : faux pour une simple marque, qui n'a pas de zone. Une zone garde
## aussi son relevé du sol (« pied », « releve », « herbe »), pour souffle.gd.
static func maille(monde: Node3D, centre: Vector3, rayon: float, coupee := true) -> ArrayMesh:
	var pied := sous(monde, centre, maxf(DESCENTE, rayon))
	if pied.is_empty() or rayon <= 0.0:
		return null
	var points := PackedVector3Array([pied.position - centre + Vector3.UP * 0.05])
	var places := PackedVector2Array([Vector2.ZERO])
	var couleurs := PackedColorArray([Color.WHITE])
	# Près de 300 rayons par explosion : requêtes et exclus ne sont préparés qu'une fois.
	var espace := monde.get_world_3d().direct_space_state
	var vers_le_sol := _requete(monde, Calques.DECOR)
	var regard := _requete(monde, Calques.OBSTACLES)  # les règles d'Explosion.voit()
	regard.from = centre
	var tranches := TRANCHES if coupee else 12
	var anneaux := ANNEAUX if coupee else 2
	var releve := PackedVector4Array()  # par tranche : trois hauteurs, puis les anneaux atteints
	for i in tranches:
		var direction := Vector3.FORWARD.rotated(Vector3.UP, i * TAU / tranches)
		var libre := true  # rien ne coupe encore cette direction
		var ligne := Vector4.ZERO
		for k in range(1, anneaux + 1):
			var a_plat := direction * rayon * k / anneaux
			var haut := Vector3(centre.x, pied.position.y, centre.z) + a_plat
			vers_le_sol.from = haut + Vector3.UP * MONTEE
			vers_le_sol.to = haut + Vector3.DOWN * DESCENTE
			var sol := espace.intersect_ray(vers_le_sol)
			var visible_ici := not sol.is_empty()
			var point: Vector3 = sol.position if visible_ici else haut
			if coupee and visible_ici and libre:
				regard.to = point + Explosion.HAUTEUR_CORPS
				libre = espace.intersect_ray(regard).is_empty()
				if not libre:
					regard.to = point + Explosion.HAUTEUR_TETE
					libre = espace.intersect_ray(regard).is_empty()
			points.append(point - centre + Vector3.UP * 0.05)
			places.append(Vector2(a_plat.x, a_plat.z))
			couleurs.append(Color(1, 1, 1, 1.0 if visible_ici and libre else 0.0))
			if coupee:
				ligne[k - 1] = point.y - centre.y
				if visible_ici and libre:
					ligne.w = k
		releve.append(ligne)
	var indices := PackedInt32Array()
	for i in tranches:
		var ici := 1 + i * anneaux
		var suivant := 1 + (i + 1) % tranches * anneaux
		indices.append_array([0, ici, suivant])
		for k in anneaux - 1:
			indices.append_array([ici + k, ici + k + 1, suivant + k,
				suivant + k, ici + k + 1, suivant + k + 1])
	var donnees := []
	donnees.resize(Mesh.ARRAY_MAX)
	donnees[Mesh.ARRAY_VERTEX] = points
	donnees[Mesh.ARRAY_TEX_UV] = places
	donnees[Mesh.ARRAY_COLOR] = couleurs
	donnees[Mesh.ARRAY_INDEX] = indices
	var forme := ArrayMesh.new()
	forme.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, donnees)
	if coupee:
		forme.set_meta("pied", pied.position.y - centre.y)
		forme.set_meta("releve", releve)
		forme.set_meta("herbe", _en_herbe(pied.collider))
	return forme


## Le terrain et les îles sont en herbe ; les dalles, les planchers et la pierre, non.
static func _en_herbe(corps: Node) -> bool:
	while corps != null:
		if corps.name == &"Terrain" or corps.is_in_group("iles_volantes"):
			return true
		corps = corps.get_parent()
	return false


static func _rayon(monde: Node3D, depuis: Vector3, vers: Vector3) -> Dictionary:
	var requete := _requete(monde, Calques.DECOR)
	requete.from = depuis
	requete.to = vers
	return monde.get_world_3d().direct_space_state.intersect_ray(requete)


static func _requete(monde: Node3D, calques: int) -> PhysicsRayQueryParameters3D:
	# Les joueurs sont sur le calque du décor : ils ne sont ni du sol ni des murs.
	var exclus: Array[RID] = []
	for joueur in monde.get_tree().get_nodes_in_group("joueur"):
		exclus.append(joueur.get_rid())
	return PhysicsRayQueryParameters3D.create(Vector3.ZERO, Vector3.ZERO, calques, exclus)
