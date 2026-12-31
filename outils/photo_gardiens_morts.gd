extends SceneTree
## =============================================================================
## photo_gardiens_morts.gd — Les gardiens des îles morts : couchés au sol, ou en l'air ?
## =============================================================================
##   godot --fixed-fps 60 --path . -s res://outils/photo_gardiens_morts.gd -- dossier [id…]
## Carte d'essai, sur l'île du gardien. Chaque gardien est tué, puis, sa chute finie :
##  - mesure : le point le plus bas de son corps (le maillage dans sa pose) au-dessus du
##    sol juste en dessous, et la part de son corps qui touche le sol (moins de 15 cm) ;
##  - deux photos à hauteur du sol, de côté et de face.
## Sans id : le Cerf, le Fléau et le Passeur. N'écrit que ces images.

const Cartes := preload("res://scripts/cartes.gd")
const TAILLE := Vector2i(1600, 900)
const DESSINEES := 4
const PRES_DU_SOL := 0.15  # m
const BETES := ["gardien_cerf", "gardien_fleau", "gardien_passeur"]

var _dossier := "photos"
var _iles: Node3D
var _gardiens: Node3D
var _joueur: CharacterBody3D


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	var mots := OS.get_cmdline_user_args()
	if not mots.is_empty():
		_dossier = mots[0]
	var ids: Array = mots.slice(1) if mots.size() > 1 else BETES
	DirAccess.make_dir_recursive_absolute(_dossier)
	root.size = TAILLE
	RenderingServer.render_loop_enabled = false
	Catalogue.choisir_reglages(Cartes.CARTES["essai"]["reglages"])
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	while current_scene == null or current_scene.scene_file_path != Cartes.CARTES["essai"]["scene"]:
		await process_frame
	await _images(10)
	await _installer_les_iles()
	for calque: CanvasLayer in root.find_children("*", "CanvasLayer", true, false):
		calque.visible = false
	var camera := Camera3D.new()
	camera.fov = 40.0
	current_scene.add_child(camera)
	for id: String in ids:
		await _une_bete(id, camera)
	quit()


func _une_bete(id: String, camera: Camera3D) -> void:
	var bete := await _faire_venir(id)
	if bete == null:
		print("[photo] %s : pas venu" % id)
		return
	await _images(30)
	bete.subir_degats(bete.pv_max * 2)
	await _images(180)
	var bas := _plus_bas(bete)
	var milieu: Vector3 = bas[1]
	var sol := _sol_sous(milieu, bete)
	print("[photo] %s : corps à %.2f m du sol au plus bas, %d %% du corps à moins de %d cm du sol" % [
		id, bas[0].y - _sol_sous(bas[0], bete), roundi(_part_au_sol(bete) * 100.0), roundi(PRES_DU_SOL * 100.0)])
	_joueur.visible = false  # hors de la photo, sans quitter l'île
	# L'herbe haute (des MultiMesh) cache le corps à hauteur du sol : retirée de la photo, pas du sol.
	var caches: Array[MultiMeshInstance3D] = []
	for herbe: MultiMeshInstance3D in current_scene.find_children("*", "MultiMeshInstance3D", true, false):
		if herbe.visible and not bete.is_ancestor_of(herbe):
			herbe.visible = false
			caches.append(herbe)
	print("[photo] %s : %d paquets d'herbe retirés de la photo" % [id, caches.size()])
	var cote := Vector3.RIGHT.rotated(Vector3.UP, bete.modele_racine.global_rotation.y)
	var face := cote.cross(Vector3.UP)
	for vue: Array in [["cote", cote], ["face", face]]:
		var ou: Vector3 = milieu + vue[1] * 7.0
		ou.y = sol + 0.35
		camera.look_at_from_position(ou, Vector3(milieu.x, sol + 0.3, milieu.z))
		camera.current = true
		await _prendre("%s-%s" % [id, vue[0]])
	for herbe in caches:
		herbe.visible = true
	_joueur.visible = true


# Le point le plus bas du maillage dans sa pose, et le milieu du corps (global).
func _plus_bas(bete: Node3D) -> Array:
	var bas := Vector3(0.0, INF, 0.0)
	var somme := Vector3.ZERO
	var n := 0
	for maillage: MeshInstance3D in bete.modele_racine.find_children("*", "MeshInstance3D", true, false):
		if not maillage.is_visible_in_tree() or maillage.skin == null:
			continue
		var cuit := maillage.bake_mesh_from_current_skeleton_pose()
		for surface in cuit.get_surface_count():
			for point: Vector3 in cuit.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]:
				var g := maillage.global_transform * point
				somme += g
				n += 1
				if g.y < bas.y:
					bas = g
	return [bas, somme / maxf(n, 1)]


# La part des points du dessous du corps (le quart le plus bas) à moins de PRES_DU_SOL du sol.
func _part_au_sol(bete: Node3D) -> float:
	var hauteurs: Array[float] = []
	for maillage: MeshInstance3D in bete.modele_racine.find_children("*", "MeshInstance3D", true, false):
		if not maillage.is_visible_in_tree() or maillage.skin == null:
			continue
		var cuit := maillage.bake_mesh_from_current_skeleton_pose()
		for surface in cuit.get_surface_count():
			var points: PackedVector3Array = cuit.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]
			for i in range(0, points.size(), 25):
				var g := maillage.global_transform * points[i]
				hauteurs.append(g.y - _sol_sous(g, bete))
	hauteurs.sort()
	var dessous := hauteurs.slice(0, maxi(1, hauteurs.size() / 4))
	return dessous.filter(func(h: float) -> bool: return h < PRES_DU_SOL).size() / float(dessous.size())


func _sol_sous(point: Vector3, bete: Node3D) -> float:
	var requete := PhysicsRayQueryParameters3D.create(point + Vector3.UP * 3.0, point + Vector3.DOWN * 20.0)
	var exclus: Array[RID] = []
	for corps: CollisionObject3D in bete.find_children("*", "CollisionObject3D", true, false):
		exclus.append(corps.get_rid())
	if bete is CollisionObject3D:
		exclus.append(bete.get_rid())
	exclus.append(_joueur.get_rid())
	requete.exclude = exclus
	var touche: Dictionary = current_scene.get_world_3d().direct_space_state.intersect_ray(requete)
	return touche["position"].y if not touche.is_empty() else -INF


func _faire_venir(id: String) -> Node3D:
	_gardiens.reinitialiser()
	await _images(5)
	var garde: Dictionary = _gardiens.reglages["monstres"]
	if not garde.has(id):
		return null
	_gardiens.reglages["monstres"] = {id: garde[id]}
	_gardiens.dernier = ""
	_joueur.global_position = _iles.to_global(_iles.centre(3)) + Vector3(0.0, 0.2, float(_iles.positions[3].w) * 0.5)
	_joueur.velocity = Vector3.ZERO
	for i in 600:
		await physics_frame
		if _gardiens.gardien != null and _gardiens.gardien.actif:
			break
	_gardiens.reglages["monstres"] = garde
	return _gardiens.gardien


# Des îles à elles, sans le reste des combats (comme test_gardiens_realistes.gd).
func _installer_les_iles() -> void:
	for nom in ["EvenementManche", "Essais/EvenementManche", "Essais/IlesVolantes", "Essais/DragonVolant", "Essais/BossDragon", "Ennemis", "BulleEnnemis"]:
		var noeud := current_scene.get_node_or_null(nom)
		if noeud != null:
			noeud.free()
	_joueur = current_scene.get_node("Player")
	root.get_node("Joueur").personnage.invulnerable = true
	_iles = load("res://scenes/essais/iles_volantes.tscn").instantiate()
	_iles.au_chargement = true
	current_scene.add_child(_iles)
	while not _iles.presentes:
		await physics_frame
	await _images(10)
	_gardiens = _iles.get_node("Gardiens")


func _images(nombre: int) -> void:
	for i in nombre:
		await physics_frame


func _prendre(nom: String) -> void:
	RenderingServer.render_loop_enabled = true
	for i in DESSINEES:
		await process_frame
	await RenderingServer.frame_post_draw
	var chemin := _dossier.path_join(nom + ".jpg")
	var erreur := root.get_texture().get_image().save_jpg(chemin, 0.9)
	print("[photo] %s : %s" % [chemin, "ok" if erreur == OK else "erreur %d" % erreur])
	RenderingServer.render_loop_enabled = false
