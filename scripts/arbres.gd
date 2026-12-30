extends RefCounted
## =============================================================================
## arbres.gd — L'UNIQUE point d'accès aux arbres et aux gros rochers du monde
## =============================================================================
## Un arbre est un StaticBody3D dont le nom commence par « Tree ». Son dessin est
## soit un enfant « Mesh » (decors, decors_forest), soit une instance d'un paquet
## MultiMesh « Arbres_* » voisin (forest_far), éventuellement redécoupé en cases,
## soit tenu par nature.gd (carte d'essai), qui laisse sa fiche sur le corps.
## Un gros rocher est pareil, avec un enfant « Mesh » et un nom en « Rocher ».
## Tout code qui cherche, cache ou remet un arbre passe par ici : un changement de
## rangement du décor (cases, calque des arbres) ne se corrige qu'à cet endroit.
##
##     const Arbres := preload("res://scripts/arbres.gd")

## Le début de leur nom.
const ARBRE := "Tree"
const ROCHER := "Rocher"
## La fiche laissée par nature.gd sur un corps qu'il dessine : {nature, modele, rang, hauteur}.
const DESSIN := "dessin_nature"
## Les maillages qui restent au sol, pour un corps que nature.gd ne dessine pas.
const RESTES := "restes"

## Calques physiques des troncs. Le calque 3 sert aussi s'ils passent à part.
const MASQUE := 1 | 4


static func est_un_arbre(noeud: Object, debut_du_nom := ARBRE) -> bool:
	return noeud is StaticBody3D and String((noeud as Node).name).begins_with(debut_du_nom)


## Le tronc (ou le rocher) sous ce point de l'écran, ou null. Un mur devant le masque.
static func sous(camera: Camera3D, point: Vector2, exclus: Array[RID],
		debut_du_nom := ARBRE) -> StaticBody3D:
	var depart := camera.project_ray_origin(point)
	var rayon := PhysicsRayQueryParameters3D.create(depart,
		depart + camera.project_ray_normal(point) * 100.0, MASQUE, exclus)
	var touche := camera.get_world_3d().direct_space_state.intersect_ray(rayon)
	return touche.collider if not touche.is_empty() \
		and est_un_arbre(touche.collider, debut_du_nom) else null


## Rayon du tronc ; d'un rocher, le plus large.
static func rayon_tronc(arbre: StaticBody3D) -> float:
	var forme := arbre.get_node("Collision") as CollisionShape3D
	var large := 0.0
	if forme.shape is ConvexPolygonShape3D:
		for p in (forme.shape as ConvexPolygonShape3D).points:
			large = maxf(large, Vector2(p.x, p.z).length())
	else:
		large = (forme.shape as CapsuleShape3D).radius
	return large * forme.global_basis.x.length()


## Hauteur du feuillage au-dessus du pied, en mètres.
static func hauteur(arbre: StaticBody3D) -> float:
	if arbre.has_meta(DESSIN):
		return arbre.get_meta(DESSIN)["hauteur"]
	for dessin in _dessins(arbre):
		var boite: AABB = dessin["repere"] * (dessin["maillage"] as Mesh).get_aabb()
		return boite.end.y - arbre.global_position.y
	return 0.0


## Debout ou coupé : un arbre coupé ne bloque plus et ne se clique plus.
static func est_debout(arbre: StaticBody3D) -> bool:
	return not (arbre.get_node("Collision") as CollisionShape3D).disabled


## Son dessin est-il à sa place, ni coupé, ni cassé, ni détaché ?
static func est_dessine(corps: StaticBody3D) -> bool:
	var dessins := _dessins(corps)
	return not dessins.is_empty() and dessins.all(func(dessin: Dictionary) -> bool:
		if dessin.has("nature"):
			return dessin["nature"].est_montre(dessin["modele"], dessin["rang"])
		if dessin.has("indice"):
			return absf(dessin["repere"].basis.determinant()) > 1.0e-9
		return dessin["noeud"].visible)


## Le dessin de ce corps, tel quel. null : il n'en a pas.
static func maillage(corps: StaticBody3D) -> Mesh:
	var dessins := _dessins(corps)
	return null if dessins.is_empty() else dessins[0]["maillage"]


## Une copie libre du dessin, sous un pivot posé au pied de l'arbre : on peut la
## secouer ou la coucher. L'original est caché jusqu'à remettre().
static func detacher(arbre: StaticBody3D, parent: Node3D) -> Node3D:
	var pivot := Node3D.new()
	parent.add_child(pivot)
	pivot.global_position = arbre.global_position
	var caches: Array = []
	for dessin in _dessins(arbre):
		# Les cases redécoupées portent le même arbre : une seule copie suffit.
		if pivot.get_child_count() == 0:
			var copie := MeshInstance3D.new()
			copie.mesh = dessin["maillage"]
			pivot.add_child(copie)
			copie.global_transform = dessin["repere"]
		if dessin.has("indice"):
			var paquet: MultiMesh = dessin["paquet"]
			var origine := _lire(paquet, dessin["indice"])
			caches.append([paquet, dessin["indice"], origine])
			_ecrire(paquet, dessin["indice"],
				Transform3D(Basis.from_scale(Vector3.ZERO), origine.origin))
		elif dessin.has("nature"):
			dessin["nature"].montrer(dessin["modele"], dessin["rang"], false)
			caches.append([dessin["nature"], [dessin["modele"], dessin["rang"]]])
		else:
			(dessin["noeud"] as Node3D).visible = false
			caches.append([dessin["noeud"]])
	pivot.set_meta("caches", caches)
	return pivot


## Remet le dessin d'origine. Le pivot (s'il existe encore) n'est pas libéré.
static func remettre(caches: Array) -> void:
	for cache in caches:
		if cache.size() == 3:
			_ecrire(cache[0], cache[1], cache[2])
		elif cache.size() == 2 and is_instance_valid(cache[0]):
			cache[0].montrer(cache[1][0], cache[1][1], true)
		elif is_instance_valid(cache[0]):
			cache[0].visible = true


## Ce qui reste au sol de ce corps, dans le style de son dessin. Vide : comme avant.
static func restes(corps: StaticBody3D) -> Array:
	if corps.has_meta(RESTES):
		return corps.get_meta(RESTES)
	if not corps.has_meta(DESSIN):
		return []
	return corps.get_meta(DESSIN)["nature"].restes("rocher" if est_un_arbre(corps, ROCHER) else "arbre")


static func activer_collision(arbre: StaticBody3D, active: bool) -> void:
	(arbre.get_node("Collision") as CollisionShape3D).set_deferred("disabled", not active)


# Chaque dessin de cet arbre : {maillage, repere, et noeud OU paquet + indice OU fiche de nature.gd}.
static func _dessins(arbre: StaticBody3D) -> Array:
	var trouves: Array = []
	if arbre.has_meta(DESSIN):
		var fiche: Dictionary = arbre.get_meta(DESSIN)
		return [{"maillage": fiche["nature"].maillage(fiche["modele"]),
			"repere": fiche["nature"].repere(fiche["modele"], fiche["rang"])}.merged(fiche)]
	var mesh := arbre.get_node_or_null("Mesh")
	if mesh != null:
		for noeud: MeshInstance3D in mesh.find_children("*", "MeshInstance3D", true, false):
			trouves.append({"maillage": noeud.mesh, "repere": noeud.global_transform,
				"noeud": mesh})
		return trouves
	var pied := arbre.global_position
	var a_voir: Array[Node] = [arbre.get_parent()]
	while not a_voir.is_empty():
		var noeud: Node = a_voir.pop_back()
		a_voir.append_array(noeud.get_children(true))
		var instance := noeud as MultiMeshInstance3D
		if instance == null or not String(instance.name).begins_with("Arbres_"):
			continue
		for i in instance.multimesh.instance_count:
			var repere := instance.global_transform * _lire(instance.multimesh, i)
			if Vector2(repere.origin.x - pied.x, repere.origin.z - pied.z).length() < 0.05:
				trouves.append({"maillage": instance.multimesh.mesh, "repere": repere,
					"paquet": instance.multimesh, "indice": i})
				break
	return trouves


# Par le tampon, comme bulle_decor.gd : en --headless (les tests),
# get_instance_transform() de Godot ne rend rien.
# 12 nombres par instance, plus les couleurs éventuelles.
static func _lire(paquet: MultiMesh, i: int) -> Transform3D:
	return lire_dans(paquet.buffer, paquet.instance_count, i)


## La même chose dans un tampon déjà lu : le relire à chaque instance est lent.
static func lire_dans(d: PackedFloat32Array, instances: int, i: int) -> Transform3D:
	@warning_ignore("integer_division")
	var o := i * (d.size() / instances)
	return Transform3D(Basis(Vector3(d[o], d[o + 4], d[o + 8]), Vector3(d[o + 1], d[o + 5], d[o + 9]),
		Vector3(d[o + 2], d[o + 6], d[o + 10])), Vector3(d[o + 3], d[o + 7], d[o + 11]))


static func _ecrire(paquet: MultiMesh, i: int, t: Transform3D) -> void:
	var d := paquet.buffer
	@warning_ignore("integer_division")
	var o := i * (d.size() / paquet.instance_count)
	for ligne in 3:
		for colonne in 3:
			d[o + 4 * ligne + colonne] = t.basis[colonne][ligne]
		d[o + 4 * ligne + 3] = t.origin[ligne]
	paquet.buffer = d
