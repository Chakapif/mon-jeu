extends SceneTree
## Rien n'arrête le joueur sans se voir, sur la carte d'essai : des marcheurs de
## la taille du héros courent en ligne droite, dans 8 directions, depuis une
## grille de points ; chaque arrêt de plus de 0,3 s doit s'expliquer.
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_obstacles.gd
## « -- avant » : sans les corrections, pour comparer. Code 1 si un test échoue.

const Obstacles := preload("res://scripts/obstacles_visibles.gd")
const LAC := Vector2(100, -105)
const ESCALIER := Vector2(60, -104)
const PAS := 8.0
const MARCHEURS := 512
const IMAGES := 72          # une course : 1,2 s
const FENETRE := 18         # 0,3 s
const VITESSE := 10.0
const EXPLIQUES := ["bord", "château", "grand obstacle"]

var _scene: Node
var _joueur: CharacterBody3D
var _marcheurs: Array[CharacterBody3D] = []
var _rayons := {}  # corps d'arbre -> rayon du tronc affiché (m)
var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	var avant := "avant" in OS.get_cmdline_user_args()
	print("=== Obstacles invisibles (%s) ===" % ("avant" if avant else "après"))
	_scene = load("res://scenes/essai.tscn").instantiate()
	var origines := _relever_les_collisions()
	root.add_child(_scene)
	_joueur = _scene.get_node("Player")
	for i in 30:
		await physics_frame
	if avant:
		for collision: CollisionShape3D in origines:
			collision.shape = origines[collision][0]
			collision.disabled = origines[collision][1]
		_joueur.floor_block_on_wall = true
	_mesurer_les_troncs()
	await _preparer_le_terrain_de_course()
	var combat: Array[Vector2] = []
	var reste: Array[Vector2] = []
	var x := -244.0
	while x <= 244.0:
		var z := -244.0
		while z <= 244.0:
			var p := Vector2(x, z)
			if p.distance_to(LAC) <= 60.0 or p.distance_to(ESCALIER) <= 60.0:
				combat.append(p)
			else:
				reste.append(p)
			z += PAS
		x += PAS
	await _balayer("zone du combat", combat)
	await _balayer("reste de la carte", reste)
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


## Formes d'avant tout réglage : la scène n'est pas encore entrée en jeu.
func _relever_les_collisions() -> Dictionary:
	var trouvees := {}
	for nom in ["Decors", "DecorsForest", "ForestFar"]:
		for c: CollisionShape3D in _scene.get_node(nom).find_children("*", "CollisionShape3D", true, false):
			trouvees[c] = [c.shape, c.disabled]
	return trouvees


func _mesurer_les_troncs() -> void:
	for nom in ["Decors", "DecorsForest"]:
		for corps in _scene.get_node(nom).get_children():
			var collision := corps.get_node_or_null("Collision") as CollisionShape3D
			if collision == null or not collision.shape is CapsuleShape3D:
				continue
			for maille: MeshInstance3D in corps.find_children("*", "MeshInstance3D", true, false):
				_rayons[corps] = Obstacles.rayon_tronc(maille.mesh) * corps.global_basis.x.length()
				break
	var lointaine := _scene.get_node("ForestFar")
	var dessins := lointaine.find_children("*", "MultiMeshInstance3D", false, false)
	var arbres := lointaine.find_children("TreeFar_*", "StaticBody3D", false, false)
	var par_dessin := arbres.size() / dessins.size()
	for k in arbres.size():
		_rayons[arbres[k]] = Obstacles.rayon_tronc(dessins[k / par_dessin].multimesh.mesh) \
				* arbres[k].global_basis.x.length()


## Ni ennemis ni scène : les îles (et leur escalier) sont mises en place.
func _preparer_le_terrain_de_course() -> void:
	_scene.find_child("EvenementManche", true, false).process_mode = Node.PROCESS_MODE_DISABLED
	for nom in ["Ennemis", "BulleEnnemis"]:
		_scene.get_node(nom).process_mode = Node.PROCESS_MODE_DISABLED
		for corps: CollisionObject3D in _scene.get_node(nom).find_children("*", "CharacterBody3D", true, false):
			corps.collision_layer = 0
	_joueur.process_mode = Node.PROCESS_MODE_DISABLED
	_joueur.collision_layer = 0
	var iles: Node3D = _scene.get_node("Essais/IlesVolantes")
	iles.process_mode = Node.PROCESS_MODE_INHERIT
	iles.position.y = 0.0
	iles.visible = true
	iles.faire_surgir()
	while not iles.presentes:
		await process_frame
	var forme := CapsuleShape3D.new()
	forme.radius = 0.35
	forme.height = 1.7
	for i in MARCHEURS:
		var corps := CharacterBody3D.new()
		corps.collision_layer = 0
		corps.collision_mask = _joueur.collision_mask
		corps.floor_snap_length = _joueur.floor_snap_length
		corps.floor_max_angle = _joueur.floor_max_angle
		corps.floor_block_on_wall = _joueur.floor_block_on_wall
		var collision := CollisionShape3D.new()
		collision.shape = forme
		collision.position.y = 0.85
		corps.add_child(collision)
		_scene.add_child(corps)
		_marcheurs.append(corps)
	for i in 3:
		await physics_frame


func _sol(p: Vector2) -> float:
	var sol: Node = _scene.get_node("Terrain")
	var rayon := PhysicsRayQueryParameters3D.create(Vector3(p.x, 200, p.y), Vector3(p.x, -50, p.y), 1)
	var exclus: Array[RID] = []
	for i in 40:
		rayon.exclude = exclus
		var touche := root.world_3d.direct_space_state.intersect_ray(rayon)
		if touche.is_empty():
			break
		# Dans l'arène du montreur, on marche sur son plancher, posé au-dessus du terrain.
		if sol.is_ancestor_of(touche.collider) or _dans_l_arene(touche.collider):
			return touche.position.y
		exclus.append(touche.rid)
	return INF


# Sous une butte de terre (lieux/tumulus/butte.gd) : sa collision n'est qu'une peau, un départ
# dans sa masse ne se voit pas comme un départ dans un obstacle.
func _enfoui(point: Vector3) -> bool:
	for construction: Node in get_nodes_in_group("constructions"):
		if construction.has_method("enfoui") and construction.enfoui(point):
			return true
	return false


func _dans_l_arene(corps: Node) -> bool:
	var arene := _scene.get_node_or_null("Galerie")
	return arene != null and arene.is_ancestor_of(corps)


func _balayer(nom: String, points: Array[Vector2]) -> void:
	var courses: Array = []
	for p in points:
		var y := _sol(p)
		if y == INF or _enfoui(Vector3(p.x, y, p.y)):
			continue
		for k in 8:
			courses.append([Vector3(p.x, y + 0.05, p.y), Vector3(cos(k * TAU / 8), 0, sin(k * TAU / 8))])
	var bilan := {}   # catégorie -> nombre d'arrêts
	var exemples := {}
	for debut in range(0, courses.size(), MARCHEURS):
		var lot := courses.slice(debut, debut + MARCHEURS)
		var positions: Array = []
		var actifs: Array[bool] = []
		for i in lot.size():
			var m := _marcheurs[i]
			m.global_position = lot[i][0]
			m.velocity = Vector3.ZERO
			# Un départ dans un obstacle ne compte pas.
			actifs.append(not m.test_move(m.global_transform, Vector3.ZERO, null, 0.001, false))
			positions.append([])
		for image in IMAGES:
			await physics_frame
			for i in lot.size():
				if not actifs[i]:
					continue
				var m := _marcheurs[i]
				var d: Vector3 = lot[i][1]
				var chute := 0.0 if m.is_on_floor() else m.velocity.y - 18.0 / 60.0
				m.velocity = Vector3(d.x * VITESSE, chute, d.z * VITESSE)
				m.move_and_slide()
				positions[i].append(m.global_position.dot(d))
				var n: int = positions[i].size()
				if n > FENETRE and positions[i][n - 1] - positions[i][n - 1 - FENETRE] < 0.5:
					actifs[i] = false
					var cause := _cause(m, d)
					bilan[cause] = bilan.get(cause, 0) + 1
					if not exemples.has(cause):
						exemples[cause] = []
					if exemples[cause].size() < 8:
						exemples[cause].append("(%.1f, %.1f, %.1f) %s" % [
							m.global_position.x, m.global_position.y, m.global_position.z, _contre(m)])
	var anormaux := 0
	for cause: String in bilan:
		if not cause in EXPLIQUES:
			anormaux += bilan[cause]
	print("%s : %d courses, %d arrêts anormaux ; par cause : %s" % [nom, courses.size(), anormaux, bilan])
	for cause: String in exemples:
		if not cause in EXPLIQUES:
			print("  %s : %s" % [cause, exemples[cause]])
	var ok := anormaux == 0
	print("[OK] " if ok else "[ECHEC] ", "%s : aucun arrêt inexpliqué" % nom)
	if not ok:
		_echecs += 1


func _contre(m: CharacterBody3D) -> String:
	for i in m.get_slide_collision_count():
		var c := m.get_slide_collision(i)
		if c.get_normal().y < 0.7:
			return str(_scene.get_path_to(c.get_collider()))
	var tous := []
	for i in m.get_slide_collision_count():
		var c := m.get_slide_collision(i)
		tous.append("%s normale %s" % [_scene.get_path_to(c.get_collider()), c.get_normal().snappedf(0.01)])
	return "au_sol=%s vitesse=%s %s" % [m.is_on_floor(), m.velocity.snappedf(0.1), tous]


func _cause(m: CharacterBody3D, d: Vector3) -> String:
	var contre: Node = null
	for i in m.get_slide_collision_count():
		var c := m.get_slide_collision(i)
		if c.get_normal().y < 0.7:
			contre = c.get_collider()
			break
	if contre == null:
		return "sans contact"
	if _scene.get_node("Terrain").is_ancestor_of(contre) and contre.name != "Sol":
		return "bord"
	# Le dôme, très haut : seuls les départs posés sur le mur du bord le touchent.
	if contre.name == "LimiteDuJoueur":
		return "bord"
	if _scene.get_node("Chateau").is_ancestor_of(contre):
		return "château"
	# Les gradins de l'arène et les flancs de sa rampe se voient, mais leur modèle est à côté
	# du corps (galerie/arene.gd).
	if _dans_l_arene(contre):
		return "grand obstacle"
	# Un bûcher d'alarme non plus n'a pas son bois sous son corps (lieux/feux/bucher.gd).
	var feux := _scene.get_node_or_null("Feux")
	if feux != null and feux.is_ancestor_of(contre):
		return "grand obstacle"
	# La butte du tumulus et ses pierres debout non plus : leurs dessins sont à côté de leur corps
	# (lieux/tumulus/butte.gd).
	for construction: Node in get_nodes_in_group("constructions"):
		if construction.has_method("enfoui") and construction.is_ancestor_of(contre):
			return "grand obstacle"
	if contre.name == "PerronChoc":
		return "grand obstacle"  # la pente de planches de l'église, prise par le côté : elle se voit, et on la monte de face
	# Libre 0,6 m plus haut : ce qui arrête est un petit objet ou un rebord.
	var plus_haut := m.global_transform.translated(Vector3.UP * Obstacles.HAUTEUR_FRANCHIE)
	if not m.test_move(plus_haut, d * 0.5):
		return "petit obstacle"
	if _rayons.has(contre):
		var collision := contre.get_node("Collision") as CollisionShape3D
		var rayon: float = collision.shape.radius * contre.global_basis.x.length()
		return "collision trop grande" if rayon - _rayons[contre] > 0.2 else "grand obstacle"
	var iles: Node = _scene.get_node("Essais/IlesVolantes")
	for connu: Node in [iles, _scene.get_node("Terrain"), _scene.get_node("Decors")]:
		if connu.is_ancestor_of(contre):
			return "grand obstacle"
	# Une maison posée par /poser : ses murs se voient, mais leur modèle est à part (maison.gd).
	var posees := _scene.get_node_or_null("Maquette")
	if posees != null and posees.is_ancestor_of(contre):
		return "grand obstacle"
	# Leur dessin est à côté de leur corps : la campagne (paysage.gd, un dessin par carré), ses arbres
	# (dessinés par nature.gd), l'église noire (eglise.gd) et les repères du chemin (chose_posee.gd).
	for nom: String in ["Paysage", "EgliseNoire", "Reperes"]:
		var lieu := _scene.get_node_or_null(nom)
		if lieu != null and lieu.is_ancestor_of(contre):
			return "grand obstacle"
	if contre.name.begins_with("TreePaysage"):
		return "grand obstacle"
	if contre.find_children("*", "MeshInstance3D", true, false).is_empty():
		return "sans modèle"
	return "grand obstacle"
