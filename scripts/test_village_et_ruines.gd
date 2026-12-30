extends SceneTree
## =============================================================================
## test_village_et_ruines.gd — Le village et l'abbaye des terres du Nord
## =============================================================================
##   godot --headless --path . -s res://scripts/test_village_et_ruines.gd
## Rien ne flotte, tout tient dans sa place et se dessine en peu de fois ; on entre dans le
## village et on en sort à pied, le chemin de la tombe reste libre au pied de l'abbaye ;
## les trois autres cartes n'en reçoivent rien.

const Monde := preload("res://scripts/monde/monde.gd")
const Cartes := preload("res://scripts/cartes.gd")
const Navigation := preload("res://scripts/navigation_ennemis.gd")
const DecorDeLieu := preload("res://scripts/monde/decor_de_lieu.gd")
const SCENE := "res://scenes/mondes/nord.tscn"
const ATTENTE_CHEMINS := 180000  # ms
## Où l'on doit pouvoir aller depuis le départ (x, z) : la rue du sud au nord, la porte de la
## palissade, la forge, puis le chemin de la tombe jusqu'à son bout.
const TRAJETS := {"entrée sud du village": Vector2(-60, 384), "rue du village": Vector2(-60.5, 352),
	"porte nord": Vector2(-61, 332), "forge": Vector2(-58, 361), "au pied de l'abbaye": Vector2(47, 314),
	"derrière l'abbaye": Vector2(66, 336), "bout du chemin de la tombe": Vector2(112, 352)}
const CHEMIN_DE_LA_TOMBE := [Vector2(28, 292), Vector2(66, 336), Vector2(112, 352)]
## Ce que chaque lieu a le droit de coûter : bâtiments de près, triangles de près et de loin.
## L'abbaye n'a plus de modèle : une forme simple attend celui que l'utilisateur prendra.
const COUTS := {"village": [5, 75000, 9000]}

var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _ouvrir(scene: String) -> void:
	change_scene_to_file(scene)
	for i in 600:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == scene:
			break
	for i in 30:
		await physics_frame


func _lancer() -> void:
	Catalogue.choisir_reglages("essai")
	await _ouvrir(SCENE)
	_verifier(Monde.controler("nord").is_empty(), "aucun lieu n'en chevauche un autre %s" % [Monde.controler("nord")])
	for id: String in COUTS:
		var lieu := current_scene.get_node_or_null("Lieux/" + id)
		_verifier(lieu != null and lieu.get_child_count() == 1, "« %s » est posé" % id)
		if lieu != null and lieu.get_child_count() == 1:
			_controler_la_pose(id, lieu)
			_controler_le_cout(id, lieu.get_child(0))
	_controler_le_chemin_de_la_tombe()
	await _controler_les_trajets()
	for nom: String in ["jeu", "essai", "jeanzantest"]:
		Catalogue.choisir_reglages(Cartes.CARTES[nom].get("reglages", ""))
		await _ouvrir(Cartes.CARTES[nom]["scene"])
		_verifier(Monde.ouvert == "" and get_nodes_in_group("decors_de_lieu").is_empty(), "%s : ni village ni abbaye" % nom)
	print("RÉSULTAT : %s" % ("SUCCÈS" if _echecs == 0 else "%d ÉCHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _controler_la_pose(id: String, lieu: Node3D) -> void:
	var flottent: Array[String] = []
	var loin := 0.0
	for dessin: MeshInstance3D in DecorDeLieu.dessins(lieu):
		var boite := dessin.global_transform * dessin.get_aabb()
		var au_plus_bas := INF
		for u: float in [0.0, 0.5, 1.0]:
			for v: float in [0.0, 0.5, 1.0]:
				var pied := boite.position + boite.size * Vector3(u, 0.0, v)
				au_plus_bas = minf(au_plus_bas, Monde.hauteur("nord", pied.x, pied.z))
				loin = maxf(loin, Vector2(pied.x - lieu.global_position.x, pied.z - lieu.global_position.z).length())
		if boite.position.y > au_plus_bas + 0.1:
			flottent.append(dessin.name)
	_verifier(flottent.is_empty(), "%s : rien ne flotte %s" % [id, flottent])
	_verifier(loin < float(Monde.lieu("nord", id)["rayon_m"]) + 3.0, "%s : tout tient dans sa place (%.1f m du milieu au plus)" % [id, loin])


func _controler_le_cout(id: String, decor: Node3D) -> void:
	var pres := DecorDeLieu.dessins(decor.get_node("Pres"))
	var petits := DecorDeLieu.dessins(decor.get_node("Petits")) if decor.has_node("Petits") else []
	var loin := DecorDeLieu.dessins(decor.get_node("Loin"))
	var limites: Array = COUTS[id]
	_verifier(pres.size() == limites[0] and petits.size() <= 1 and _triangles(pres + petits) <= limites[1],
		"%s de près : %d dessins, %d triangles" % [id, pres.size() + petits.size(), _triangles(pres + petits)])
	_verifier(loin.size() == 1 and _triangles(loin) <= limites[2], "%s de loin : %d dessin, %d triangles" % [id, loin.size(), _triangles(loin)])
	_verifier(loin[0].cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF and loin[0].visibility_range_end > 0.0
		and pres.all(func(d: MeshInstance3D) -> bool: return d.get_node(d.visibility_parent) == loin[0]),
		"%s : de loin pas d'ombre, puis plus rien ; jamais le vrai et le léger ensemble" % id)
	_verifier(not decor.get_node("Loin").find_children("*", "StaticBody3D", true, false).is_empty(), "%s : on ne traverse pas les murs" % id)


func _triangles(dessins: Array) -> int:
	var n := 0
	for dessin: MeshInstance3D in dessins:
		n += dessin.mesh.get_faces().size() / 3
	return n


# Une bande de 4 m, à hauteur d'homme, tout le long : rien de l'abbaye ne la touche.
func _controler_le_chemin_de_la_tombe() -> void:
	var espace: PhysicsDirectSpaceState3D = (current_scene as Node3D).get_world_3d().direct_space_state
	var demande := PhysicsShapeQueryParameters3D.new()
	var homme := CylinderShape3D.new()
	homme.radius = 2.0
	homme.height = 1.0
	demande.shape = homme
	var abbaye := current_scene.get_node("Lieux/abbaye")
	var touches := 0
	for i in range(1, CHEMIN_DE_LA_TOMBE.size()):
		for pas in 21:
			var p: Vector2 = CHEMIN_DE_LA_TOMBE[i - 1].lerp(CHEMIN_DE_LA_TOMBE[i], pas / 20.0)
			demande.transform.origin = Vector3(p.x, Monde.hauteur("nord", p.x, p.y) + 1.5, p.y)
			for touche: Dictionary in espace.intersect_shape(demande):
				touches += 1 if abbaye.is_ancestor_of(touche["collider"]) else 0
	_verifier(touches == 0, "l'abbaye laisse libre le chemin de la tombe")


func _controler_les_trajets() -> void:
	var chemins := Navigation.pour(current_scene.get_node("Player"))
	var debut := Time.get_ticks_msec()
	while not chemins.est_prete() and Time.get_ticks_msec() - debut < ATTENTE_CHEMINS:
		await process_frame
	_verifier(chemins.est_prete(), "la carte des chemins est prête (%d polygones, calcul %d ms)" % [chemins.nombre_polygones, chemins.duree_calcul_ms])
	var depart: Vector3 = current_scene.get_node("Player").global_position
	for nom: String in TRAJETS:
		var p: Vector2 = TRAJETS[nom]
		var but := Vector3(p.x, Monde.hauteur("nord", p.x, p.y), p.y)
		var route: PackedVector3Array = chemins.chemin_complet(depart, but)
		var reste := INF if route.is_empty() else Vector2(route[-1].x - p.x, route[-1].z - p.y).length()
		_verifier(reste < 1.5, "à pied jusqu'ici : %s (reste %.1f m)" % [nom, reste])
