extends SceneTree
## =============================================================================
## test_trone.gd — Le trône au fond de la grande salle (carte d'essai)
## =============================================================================
##   godot --headless --path . -s res://scripts/test_trone.gd
## Le trône de pierre sur son estrade de trois marches, au milieu du mur du fond, dans l'axe des
## portes, le coffre personnel sur le côté ; il arrête le héros, ne touche ni l'escalier ni ses piliers, et laisse libre le passage de la porte.
## Sa pierre est celle des murs, son dossier d'environ 3 m, les pieds du vieux roi posent sur le marchepied.

const Cartes := preload("res://scripts/cartes.gd")
const Calques := preload("res://scripts/calques.gd")
const SOL := 0.96          # le sol de la salle, dans le repère du bâtiment
const TRIANGLES_MAX := 8500
const PIERRE_DE_LA_SALLE := "res://assets/chateau_nord/pierre_sans_uv.tres"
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
	var marche := trone.get_node("FormeMarche1") as CollisionShape3D
	var bas: float = ici.call(marche.global_position).y - (marche.shape as BoxShape3D).size.y / 2.0
	_verifier(absf(bas - SOL) < 0.03, "l'estrade est posée sur le sol (%.2f m, sol à %.2f)" % [bas, SOL])
	var dessins := siege.find_children("*", "MeshInstance3D", true, false)
	var triangles := 0
	for d: MeshInstance3D in dessins:
		triangles += d.mesh.get_faces().size() / 3
	_verifier(triangles > 0 and triangles <= TRIANGLES_MAX, "%d triangles, au plus %d" % [triangles, TRIANGLES_MAX])
	_verifier(dessins.all(func(d: MeshInstance3D) -> bool: return d.visibility_range_end > 0.0), "dessiné de près seulement, comme le reste de la salle")
	_verifier(trone.collision_layer & Calques.DECOR != 0, "il arrête le héros (calque %d)" % trone.collision_layer)
	_verifier(_ne_touche_rien(donjon, trone), "il ne touche ni l'escalier, ni les piliers, ni les autres murs, ni la place du coffre")
	var haut := 0.0
	for d: MeshInstance3D in dessins:
		haut = maxf(haut, (batiment.global_transform.affine_inverse() * d.global_transform * d.get_aabb()).end.y)
	_verifier(haut - SOL > 3.5 and haut - SOL < 4.5, "les pierres levées montent à %.1f m au-dessus du sol" % (haut - SOL))
	var dossier := (trone.get_node("FormeDossier") as CollisionShape3D).shape as BoxShape3D
	_verifier(dossier.size.y > 2.8 and dossier.size.y < 3.3, "un dossier de %.1f m, à la mesure du vieux roi assis" % dossier.size.y)
	_verifier(dossier.size.x < 2.0, "et à sa carrure : %.2f m de large" % dossier.size.x)
	var pierre: Material = trone.get("pierre")
	var pose := pierre != null and pierre.resource_path == PIERRE_DE_LA_SALLE
	for d: MeshInstance3D in dessins:
		pose = pose and d.material_override == pierre
	_verifier(pose, "la pierre des murs de la salle, à l'échelle (%s)" % (pierre.resource_path if pierre else "aucune"))
	var tentures := trone.get_node("Tentures").find_children("*", "MeshInstance3D", true, false)
	var plissees := tentures.size() == 2
	for d: MeshInstance3D in tentures:
		plissees = plissees and d.material_override != null and d.visibility_range_end > 0.0 and d.get_aabb().size.z > 0.06
	_verifier(plissees, "deux tentures plissées, de toile teinte (%d)" % tentures.size())
	var assise: Vector3 = ici.call((trone.get_node("Assise") as Node3D).global_position)
	_verifier(absf(assise.y - SOL - 1.146) < 0.05 and absf(assise.x) < 0.05, "l'assise à %.2f m du sol, au milieu, pour le vieux roi" % (assise.y - SOL))
	var espace: PhysicsDirectSpaceState3D = (current_scene as Node3D).get_world_3d().direct_space_state
	var vers := func(a: Vector3, b: Vector3) -> Dictionary:
		var de: Vector3 = batiment.to_global(a)
		return espace.intersect_ray(PhysicsRayQueryParameters3D.create(de, batiment.to_global(b), Calques.DECOR))
	var choc: Dictionary = vers.call(Vector3(place.x, SOL + 1.2, -3.0), Vector3(place.x, SOL + 1.2, -6.5))
	_verifier(choc.get("collider") == trone, "en marchant vers lui, on bute sur le trône (%s)" % choc.get("collider"))
	var vu: Dictionary = vers.call(Vector3(0, SOL + 1.6, 5.0), Vector3(0, SOL + 1.6, -5.5))
	_verifier(vu.get("collider") == trone, "de la porte, on le voit en face, rien devant (%s)" % vu.get("collider"))
	for x: float in [-0.32, 0.32]:  # sous ses semelles (geste « assis », à sa taille : 0,50 m sous l'assise)
		var pied: Dictionary = vers.call(Vector3(x, assise.y - 0.2, assise.z + 0.72), Vector3(x, SOL, assise.z + 0.72))
		var sous: float = ici.call(pied.get("position", Vector3.ZERO)).y if not pied.is_empty() else SOL
		_verifier(pied.get("collider") == trone and assise.y - sous > 0.46 and assise.y - sous < 0.54,
			"ses pieds posent sur le marchepied, %.2f m sous l'assise" % (assise.y - sous))
	var coffre := ici.call((donjon.get_node("PlaceCoffrePersonnel") as Node3D).global_position) as Vector3
	_verifier(absf(coffre.x) > 3.0, "le coffre personnel est sur le côté, loin du trône (%s)" % coffre.snappedf(0.01))
	var passage: Dictionary = vers.call(Vector3(0, SOL + 0.5, 5.0), Vector3(0, SOL + 0.5, -3.0))
	_verifier(passage.is_empty(), "de la porte au pied de l'estrade, rien ne barre la salle (%s)" % passage.get("collider"))
	_finir()


# Les formes du trône contre celles de la salle, par le moteur physique (pas leurs boîtes :
# l'escalier monte en biais au-dessus du dossier). La place du coffre, elle, est une boîte.
func _ne_touche_rien(donjon: Node3D, trone: StaticBody3D) -> bool:
	var batiment := donjon.get_parent() as Node3D
	var corps := donjon.get_node("Corps") as StaticBody3D
	var espace := trone.get_world_3d().direct_space_state
	var touche := []
	var formes := trone.get_children().filter(func(e: Node) -> bool: return e is CollisionShape3D)
	# La place du coffre personnel, comme test_donjon_ouvert.gd la veut libre : au-dessus de 1,06 m.
	var coffre := donjon.get_node("PlaceCoffrePersonnel") as Node3D
	var place_du_coffre := AABB(batiment.to_local(coffre.global_position) + Vector3(-1.2, 0.1, -0.8), Vector3(2.4, 2.0, 1.6))
	for forme: CollisionShape3D in formes:
		var requete := PhysicsShapeQueryParameters3D.new()
		requete.shape = forme.shape
		requete.transform = forme.global_transform
		requete.margin = -0.02
		requete.exclude = [trone.get_rid()]
		for choc: Dictionary in espace.intersect_shape(requete, 32):
			if choc["collider"] != corps:
				continue
			var nom := String(corps.shape_owner_get_owner(corps.shape_find_owner(choc["shape"])).name)
			if not nom in VOISINS:
				touche.append("%s/%s" % [forme.name, nom])
		if _boite(batiment, forme).grow(-0.02).intersects(place_du_coffre):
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
