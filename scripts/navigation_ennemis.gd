extends Node
## =============================================================================
## navigation_ennemis.gd — Carte des chemins pour contourner les obstacles
## =============================================================================
## La carte (un « maillage de navigation ») est calculée à CHAQUE lancement, à
## partir des collisions de la scène : déplacer un mur ou un arbre dans Godot
## suffit, il n'y a rien à régénérer ni à enregistrer.
##
## Rien à ajouter dans une scène : le premier ennemi crée ce nœud. Le calcul se
## fait en tâche de fond ; tant qu'il n'est pas fini, chemin() renvoie un tableau
## vide et l'ennemi va tout droit.

const Calques := preload("res://scripts/calques.gd")
const NOM := "NavigationEnnemis"
## Taille des cases du calcul, en mètres. Plus petit = plus précis mais plus long.
const CASE := 0.5
## À 0,25 m, Godot signale des arêtes en trop sur le relief (« edge errors »).
const HAUTEUR_CASE := 0.5

var duree_lecture_ms := 0  # lecture des collisions (bloque le jeu)
var duree_calcul_ms := 0   # calcul de la carte (en tâche de fond)
var nombre_polygones := 0

var _racine: Node
var _maillage := NavigationMesh.new()
var _geometrie := NavigationMeshSourceGeometryData3D.new()
var _carte := RID()
var _region := RID()
var _debut_calcul := 0
var _posee := false
var _prete := false
var _base: Array[PackedInt32Array] = []  # les polygones calculés au lancement
var _trous := {}  # clé -> {centre, rayon} : obstacles retirés depuis
var _rustines := {}  # clé -> polygones qui comblent le trou


## Renvoie le nœud de la scène qui contient "noeud", en le créant au besoin.
static func pour(noeud: Node) -> Node:
	var racine := noeud
	while racine.get_parent() != noeud.get_tree().root:
		racine = racine.get_parent()
	if racine.has_meta(NOM):
		return racine.get_meta(NOM)
	var navigation: Node = (load("res://scripts/navigation_ennemis.gd") as GDScript).new()
	navigation.name = NOM
	navigation._racine = racine
	racine.set_meta(NOM, navigation)
	# Différé : la scène n'a pas fini de se construire.
	racine.add_child.call_deferred(navigation)
	return navigation


func _ready() -> void:
	_maillage.cell_size = CASE
	_maillage.cell_height = HAUTEUR_CASE
	_maillage.agent_radius = 0.5  # capsule de l'ennemi : 0,4
	_maillage.agent_height = 2.0
	_maillage.agent_max_climb = 0.5
	_maillage.agent_max_slope = 45.0  # comme CharacterBody3D
	_maillage.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	_maillage.geometry_collision_mask = Calques.OBSTACLES  # pas les ennemis

	# Une carte à part : ses cases n'ont pas à suivre les réglages du projet.
	_carte = NavigationServer3D.map_create()
	NavigationServer3D.map_set_cell_size(_carte, CASE)
	NavigationServer3D.map_set_cell_height(_carte, HAUTEUR_CASE)
	# Une seule région : rien à raccorder. La grille de fusion plus fine sépare
	# les arêtes très proches.
	NavigationServer3D.map_set_use_edge_connections(_carte, false)
	NavigationServer3D.map_set_merge_rasterizer_cell_scale(_carte, 0.1)
	NavigationServer3D.map_set_active(_carte, true)

	var debut := Time.get_ticks_msec()
	NavigationServer3D.parse_source_geometry_data(_maillage, _geometrie, _racine)
	duree_lecture_ms = Time.get_ticks_msec() - debut
	_debut_calcul = Time.get_ticks_msec()
	NavigationServer3D.bake_from_source_geometry_data_async(_maillage, _geometrie, _calcul_fini)


func _calcul_fini() -> void:
	# Peut être appelé hors du fil principal : on repasse par lui.
	_poser.call_deferred()


func _poser() -> void:
	duree_calcul_ms = Time.get_ticks_msec() - _debut_calcul
	nombre_polygones = _maillage.get_polygon_count()
	if nombre_polygones == 0:
		push_error("navigation_ennemis.gd : carte vide, les ennemis iront tout droit.")
		return
	_region = NavigationServer3D.region_create()
	NavigationServer3D.region_set_map(_region, _carte)
	NavigationServer3D.region_set_navigation_mesh(_region, _maillage)
	_posee = true
	for cle in _trous.keys():
		_combler(cle)
	_appliquer()


## Un obstacle à peu près rond (un tronc) vient de disparaître : on comble le
## trou qu'il avait laissé, sans recalculer la carte. [param centre] est son
## pied, [param rayon] le sien. Sa collision doit déjà être désactivée.
func ouvrir(cle: Variant, centre: Vector3, rayon: float) -> void:
	_trous[cle] = {"centre": centre, "rayon": rayon}
	if _posee:
		_combler(cle)
		_appliquer()


## L'obstacle est revenu : le trou se rouvre.
func refermer(cle: Variant) -> void:
	_trous.erase(cle)
	if _rustines.erase(cle):
		_appliquer()


# Le bord du trou (arêtes d'un seul polygone, près du tronc) est relié au centre
# par des triangles. Une arête qu'un autre obstacle sépare du centre reste telle.
func _combler(cle: Variant) -> void:
	if _base.is_empty():
		for i in _maillage.get_polygon_count():
			_base.append(_maillage.get_polygon(i))
	var centre: Vector3 = _trous[cle]["centre"]
	var portee: float = _trous[cle]["rayon"] + _maillage.agent_radius + 2.0 * CASE
	var sommets := _maillage.get_vertices()
	var aretes := {}  # [petit, grand] -> [de, vers], ou [] si partagée
	for i in _maillage.get_polygon_count():
		var polygone := _maillage.get_polygon(i)
		for j in polygone.size():
			var a := polygone[j]
			var b := polygone[(j + 1) % polygone.size()]
			var paire := Vector2i(mini(a, b), maxi(a, b))
			aretes[paire] = [] if aretes.has(paire) else [a, b]
	var bord: Array = []
	var hauteur := 0.0
	var espace := (_racine as Node3D).get_world_3d().direct_space_state
	for arete in aretes.values():
		if arete.is_empty() or not (_proche(sommets[arete[0]], centre, portee)
				and _proche(sommets[arete[1]], centre, portee)):
			continue
		var milieu: Vector3 = (sommets[arete[0]] + sommets[arete[1]]) / 2.0
		var rayon := PhysicsRayQueryParameters3D.create(centre + Vector3.UP,
			milieu + Vector3.UP, _maillage.geometry_collision_mask)
		if not espace.intersect_ray(rayon).is_empty():
			continue
		bord.append(arete)
		hauteur += milieu.y
	_rustines.erase(cle)
	if bord.is_empty():
		return
	var indice := sommets.size()
	sommets.append(Vector3(centre.x, hauteur / bord.size(), centre.z))
	_maillage.set_vertices(sommets)
	var triangles: Array[PackedInt32Array] = []
	for arete in bord:
		triangles.append(PackedInt32Array([arete[1], arete[0], indice]))
	_rustines[cle] = triangles
	# Posés tout de suite : un trou voisin doit voir ce bord-ci comme fermé.
	for triangle in triangles:
		_maillage.add_polygon(triangle)


func _proche(sommet: Vector3, centre: Vector3, portee: float) -> bool:
	return Vector2(sommet.x - centre.x, sommet.z - centre.z).length() <= portee \
		and absf(sommet.y - centre.y) < 1.5


func _appliquer() -> void:
	if _base.is_empty():
		return
	_maillage.clear_polygons()
	for polygone in _base:
		_maillage.add_polygon(polygone)
	for cle in _rustines:
		for triangle in _rustines[cle]:
			_maillage.add_polygon(triangle)
	NavigationServer3D.region_set_navigation_mesh(_region, _maillage)


## Vrai quand la carte est calculée et interrogeable.
func est_prete() -> bool:
	if not _prete and _posee:
		# La recherche parcourt toute la carte : on s'arrête au premier succès.
		_prete = NavigationServer3D.map_get_iteration_id(_carte) > 0 \
			and NavigationServer3D.map_get_closest_point_owner(_carte, Vector3.ZERO).is_valid()
	return _prete


func chemin(depart: Vector3, arrivee: Vector3) -> PackedVector3Array:
	if not est_prete():
		return PackedVector3Array()
	return NavigationServer3D.map_get_path(_carte, depart, arrivee, true)


## Le point du sol praticable le plus proche ; [param point] lui-même tant que la
## carte n'est pas prête.
func point_praticable(point: Vector3) -> Vector3:
	return NavigationServer3D.map_get_closest_point(_carte, point) if est_prete() else point


func _exit_tree() -> void:
	if _region.is_valid():
		NavigationServer3D.free_rid(_region)
	if _carte.is_valid():
		NavigationServer3D.free_rid(_carte)
