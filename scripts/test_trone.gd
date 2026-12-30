extends SceneTree
## =============================================================================
## test_trone.gd — Le trône au fond de la grande salle (carte d'essai)
## =============================================================================
##   godot --headless --path . -s res://scripts/test_trone.gd
## Sur son estrade de pierre, au milieu du mur du fond, tourné vers la porte, le coffre personnel
## sur le côté ; il arrête le héros, ne touche ni l'escalier ni ses piliers, et laisse libre le passage de la porte.

const Cartes := preload("res://scripts/cartes.gd")
const Calques := preload("res://scripts/calques.gd")
const SOL := 0.96          # le sol de la salle, dans le repère du bâtiment
const TRIANGLES_MAX := 8500
## Les formes de la salle qu'il a le droit de toucher : le sol sous lui, le mur dans son dos.
const VOISINS := ["Sol", "MurNord"]

var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("[OK]    " if condition else "[ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _lancer() -> void:
	var scene: String = Cartes.CARTES["essai"]["scene"]
	change_scene_to_file(scene)
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == scene and i > 10:
			break
	var donjon := current_scene.get_node("Chateau").find_child("DonjonOuvert", true, false) as Node3D
	_verifier(donjon != null, "la grande tour est ouverte")
	if donjon == null:
		_finir()
		return
	for i in 120:
		await physics_frame
		if donjon.ouvert:
			break
	var trone := donjon.get_node_or_null("Salle/Habillage/Trone") as StaticBody3D
	_verifier(trone != null, "le trône est dans la grande salle")
	if trone == null:
		_finir()
		return
	var batiment := donjon.get_parent() as Node3D
	var ici := func(p: Vector3) -> Vector3: return batiment.to_local(p)
	var siege := trone.get_node("Siege") as Node3D
	var place: Vector3 = ici.call(siege.global_position)
	_verifier(place.z < -4.5 and absf(place.x) < 0.2, "au milieu du mur du fond (%s)" % place.snappedf(0.01))
	var porte: Vector3 = donjon.entree_dedans
	var devant: Vector3 = (batiment.global_basis.inverse() * siege.global_basis.z).normalized()
	_verifier(devant.dot((porte - place).normalized()) > 0.95, "il regarde la porte")
	var marche := trone.get_node("Marche") as MeshInstance3D
	var bas: float = ici.call(marche.global_position).y - (marche.mesh as BoxMesh).size.y / 2.0
	_verifier(absf(bas - SOL) < 0.03, "l'estrade est posée sur le sol (%.2f m, sol à %.2f)" % [bas, SOL])
	var dessins := siege.find_children("*", "MeshInstance3D", true, false)
	var triangles := 0
	for d: MeshInstance3D in dessins:
		triangles += d.mesh.get_faces().size() / 3
	_verifier(triangles > 0 and triangles <= TRIANGLES_MAX, "%d triangles, au plus %d" % [triangles, TRIANGLES_MAX])
	_verifier(dessins.all(func(d: MeshInstance3D) -> bool: return d.visibility_range_end > 0.0), "dessiné de près seulement, comme le reste de la salle")
	_verifier(trone.collision_layer & Calques.DECOR != 0, "il arrête le héros (calque %d)" % trone.collision_layer)
	_verifier(_ne_touche_rien(donjon, trone), "il ne touche ni l'escalier, ni les piliers, ni les autres murs, ni la place du coffre")
	var espace: PhysicsDirectSpaceState3D = (current_scene as Node3D).get_world_3d().direct_space_state
	var vers := func(a: Vector3, b: Vector3) -> Dictionary:
		var de: Vector3 = batiment.to_global(a)
		return espace.intersect_ray(PhysicsRayQueryParameters3D.create(de, batiment.to_global(b), Calques.DECOR))
	var choc: Dictionary = vers.call(Vector3(place.x, SOL + 1.2, -3.0), Vector3(place.x, SOL + 1.2, -6.5))
	_verifier(choc.get("collider") == trone, "en marchant vers lui, on bute sur le trône (%s)" % choc.get("collider"))
	var vu: Dictionary = vers.call(Vector3(0, SOL + 1.6, 5.0), Vector3(0, SOL + 1.6, -5.5))
	_verifier(vu.get("collider") == trone, "de la porte, on le voit en face, rien devant (%s)" % vu.get("collider"))
	var coffre := ici.call((donjon.get_node("PlaceCoffrePersonnel") as Node3D).global_position) as Vector3
	_verifier(absf(coffre.x) > 3.0, "le coffre personnel est sur le côté, loin du trône (%s)" % coffre.snappedf(0.01))
	var passage: Dictionary = vers.call(Vector3(0, SOL + 0.5, 5.0), Vector3(0, SOL + 0.5, -3.0))
	_verifier(passage.is_empty(), "de la porte au pied de l'estrade, rien ne barre la salle (%s)" % passage.get("collider"))
	_finir()


# Les formes du trône, dans le repère du bâtiment, contre celles de la salle.
func _ne_touche_rien(donjon: Node3D, trone: StaticBody3D) -> bool:
	var batiment := donjon.get_parent() as Node3D
	var touche := []
	var formes := func(n: Node) -> Array: return n.get_children().filter(func(e: Node) -> bool: return e is CollisionShape3D)
	# La place du coffre personnel, comme test_donjon_ouvert.gd la veut libre : au-dessus de 1,06 m.
	var coffre := donjon.get_node("PlaceCoffrePersonnel") as Node3D
	var place_du_coffre := AABB(batiment.to_local(coffre.global_position) + Vector3(-1.2, 0.1, -0.8), Vector3(2.4, 2.0, 1.6))
	for forme: CollisionShape3D in formes.call(trone):
		var boite := _boite(batiment, forme).grow(-0.02)
		for autre: CollisionShape3D in formes.call(donjon.get_node("Corps")):
			if not autre.name in VOISINS and boite.intersects(_boite(batiment, autre)):
				touche.append("%s/%s" % [forme.name, autre.name])
		if boite.intersects(place_du_coffre):
			touche.append("%s/coffre personnel" % forme.name)
	if not touche.is_empty():
		print("  touche : ", touche)
	return touche.is_empty()


func _boite(batiment: Node3D, forme: CollisionShape3D) -> AABB:
	var vers := batiment.global_transform.affine_inverse() * forme.global_transform
	return vers * forme.shape.get_debug_mesh().get_aabb()


func _finir() -> void:
	print("RÉSULTAT : %s" % ("SUCCÈS" if _echecs == 0 else "%d ÉCHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)
