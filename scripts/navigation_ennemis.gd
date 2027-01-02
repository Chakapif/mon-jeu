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
##
## Un gros ennemi (boss, éléphant) a sa propre carte, à son gabarit : pour_un_gros().
## Elle n'existe que s'il y en a un dans la scène.
##
## L'eau profonde a sa propre région, plus chère à traverser : un ennemi à pied la
## contourne quand le tour est plus rapide (eau_des_chemins.gd, système « nage »).

const Calques := preload("res://scripts/calques.gd")
const PlaceDeCombat := preload("res://scripts/place_de_combat.gd")
const EauDesChemins := preload("res://scripts/eau_des_chemins.gd")
const GROUPE := "navigations_ennemis"
const NOM := "NavigationEnnemis"
const NOM_GROS := "NavigationGros"
## Ce que le joueur a construit : ajouter_aux_chemins() et cacher_aux_chemins().
const CONSTRUCTIONS := &"constructions"
## Ce qui s'ouvre après le calcul (mur, porte) : ouvrir_les_chemins().
const OUVERTURES := &"ouvertures"
## Taille des cases du calcul, en mètres. Plus petit = plus précis mais plus long.
const CASE := 0.5
## À 0,25 m, Godot signale des arêtes en trop sur le relief (« edge errors »).
const HAUTEUR_CASE := 0.5
## Pour un gros : des cases plus grandes suffisent, et le calcul est dix fois
## plus court. Son rayon est arrondi à la case du dessus.
const CASE_GROS := 1.0
## Là où des murs se cassent : la moitié du rayon d'un éléphant, 1,35 m. Avec des cases de
## 1 m, il compterait pour 2 m et ne passerait plus entre la grande tour et l'arène.
const CASE_GROS_FINE := 0.675
const PARTS := [-0.4, 0.0, 0.4]  # les trois liens d'une large ouverture
const PRISE_LIEN := 2.0  # m entre le bout d'un lien et la carte
## Les liens des portes fermées ont leur couche : _route() cherche avec ou sans eux.
const COUCHE_OUVERTE := 1
const COUCHE_FERMEE := 2
const COUCHE_MUR := 4  # un mur à casser : murer()
## Dans un bâtiment, portes et volées sont étroites : des cases plus fines, et la taille
## d'un ennemi (sa capsule : 1,7 m) sous les planchers, qui passent à 2,1 m des marches.
const CASE_DEDANS := 0.125
const HAUTEUR_DEDANS := 1.75
## Le temps de lire un bâtiment : lui, et ce qui est posé dedans.
const LUS_DEDANS := &"lus_dedans"

var duree_lecture_ms := 0  # lecture des collisions (bloque le jeu)
var duree_calcul_ms := 0   # calcul de la carte (en tâche de fond)
var duree_dedans_ms := 0   # lecture des bâtiments où l'on entre (bloque le jeu)
var duree_calcul_dedans_ms := 0  # calcul de leurs cartes, au plus long (en tâche de fond)
var nombre_polygones := 0

var _racine: Node
var _gabarit := {}  # vide : un ennemi ordinaire ; sinon voir pour_un_gros()
var _maillage := NavigationMesh.new()
var _geometrie := NavigationMeshSourceGeometryData3D.new()
var _carte := RID()
var _region := RID()
var _region_eau := RID()  # l'eau profonde ; sans elle, tout est dans _region
var _eau_a_confier: NavigationMesh  # celle de la carte pas encore confiée ; null : rien de neuf
var _rive := {}  # les sommets partagés par la terre et l'eau profonde
var _debut_calcul := 0
var _posee := false
var _prete := false
var _temoin := Vector3.INF  # un point du bord de la grande carte, loin des bâtiments
var _base: Array[PackedInt32Array] = []  # les polygones calculés au lancement
var _trous := {}  # clé -> {centre, rayon} : obstacles retirés depuis
var _rustines := {}  # clé -> polygones qui comblent le trou
var _liens := {}  # clé -> lien qui traverse une ouverture
var _pays := {}  # nom d'un pays voisin -> sa région : voir ajouter_un_pays()
var _dedans := {}  # sorte de bâtiment -> {maillage, regions} : voir ouvrir_batiment()
var _passages := {}  # clé -> ouverture faite depuis le calcul, voir ouvrir_passage()
var _futur: NavigationMesh  # en cours de calcul ; null : aucun calcul
var _a_refaire := false
var _confiee := -1  # numéro de la région quand Godot a reçu la carte ; -1 : elle est en service
var _a_verifier := false  # l'eau est partie avec elle : voir _mise_en_service()
var _a_confier := false  # une carte plus récente attend : voir _confier()


## Renvoie le nœud de la scène qui contient "noeud", en le créant au besoin.
static func pour(noeud: Node) -> Node:
	return _obtenir(noeud, NOM, {})


## La carte d'un gros ennemi qui reste au sec et traverse les arbres. Rien n'y
## passe à moins de "rayon" d'un mur, de l'eau ou de l'escalier des îles, ni sous
## moins de "hauteur". Les gros de même gabarit partagent la leur : voir nom_d_un_gros().
## [param detruit] : il fait éclater le petit décor (decor_brise.gd), sa carte à lui l'ignore.
static func pour_un_gros(noeud: Node, rayon: float, hauteur: float, niveau_eau: float, detruit := false) -> Node:
	# Qui passe aussi les gués (duel_dragons/espace_libre.gd) a la sienne.
	var gue := "_gue" if niveau_eau < PlaceDeCombat.NIVEAU_EAU else ""
	return _obtenir(noeud, nom_d_un_gros(rayon, hauteur) + gue + ("_Detruit" if detruit else ""), {"detruit": detruit, "rayon": ceilf(rayon / _case_des_gros()) * _case_des_gros(),
		"hauteur": ceilf(hauteur / HAUTEUR_CASE) * HAUTEUR_CASE, "niveau_eau": niveau_eau})


## Sur celle d'un dragon, trop large pour une brèche, l'éléphant n'y passerait jamais.
## Là où aucun mur ne se casse, tous les gros gardent une seule carte : celle du premier.
static func nom_d_un_gros(rayon: float, hauteur: float) -> String:
	if not _des_murs_se_cassent():
		return NOM_GROS
	return "%s_%d_%d" % [NOM_GROS, ceili(rayon / _case_des_gros()), ceili(hauteur / HAUTEUR_CASE)]


static func _case_des_gros() -> float:
	return CASE_GROS_FINE if _des_murs_se_cassent() else CASE_GROS


static func _des_murs_se_cassent() -> bool:
	return ["murs_cassables", "chateau_cassable", "maison_attaquee"].any(Catalogue.systeme_actif)


static func _obtenir(noeud: Node, nom: String, gabarit: Dictionary) -> Node:
	var racine := noeud
	while racine.get_parent() != noeud.get_tree().root:
		racine = racine.get_parent()
	if racine.has_meta(nom) and is_instance_valid(racine.get_meta(nom)):
		return racine.get_meta(nom)
	var navigation: Node = (load("res://scripts/navigation_ennemis.gd") as GDScript).new()
	navigation.name = nom
	navigation._racine = racine
	navigation._gabarit = gabarit
	racine.set_meta(nom, navigation)
	# Différé : la scène n'a pas fini de se construire.
	racine.add_child.call_deferred(navigation)
	return navigation


## Les réglages d'une carte pour un ennemi ordinaire, aussi pour outils/mondes/cuire_chemins.gd.
static func maillage_ordinaire() -> NavigationMesh:
	var maillage := NavigationMesh.new()
	maillage.cell_size = CASE
	maillage.cell_height = HAUTEUR_CASE
	maillage.agent_radius = 0.5  # capsule de l'ennemi : 0,4
	maillage.agent_height = 2.0
	maillage.agent_max_climb = 0.5
	maillage.agent_max_slope = 45.0  # comme CharacterBody3D
	maillage.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	maillage.geometry_collision_mask = Calques.CORPS | Calques.CHEMINS  # pas les ennemis
	return maillage


func _ready() -> void:
	_maillage = maillage_ordinaire()
	# Sans limite, un très long triangle peut sortir en double (« edge errors »).
	# Ailleurs, la carte des chemins ne change pas.
	if _des_murs_se_cassent():
		_maillage.edge_max_length = 24.0
	var case := CASE
	if not _gabarit.is_empty():
		case = _case_des_gros()
		_maillage.cell_size = case
		_maillage.edge_max_length = roundf(_maillage.edge_max_length / case) * case  # un nombre entier de cases
		_maillage.agent_radius = _gabarit["rayon"]
		_maillage.agent_height = _gabarit["hauteur"]
		_maillage.geometry_collision_mask = Calques.DECOR | Calques.CRENEAUX

	# Une carte à part : ses cases n'ont pas à suivre les réglages du projet.
	_carte = NavigationServer3D.map_create()
	NavigationServer3D.map_set_cell_size(_carte, case)
	NavigationServer3D.map_set_cell_height(_carte, HAUTEUR_CASE)
	# Rien à raccorder par les bords : les intérieurs passent par un lien. La grille de
	# fusion plus fine sépare les arêtes très proches ; avec les grandes cases d'un gros,
	# il la faut de 1 cm.
	NavigationServer3D.map_set_use_edge_connections(_carte, false)
	NavigationServer3D.map_set_merge_rasterizer_cell_scale(_carte, 0.1 if _gabarit.is_empty() else 0.01)
	NavigationServer3D.map_set_link_connection_radius(_carte, PRISE_LIEN)
	NavigationServer3D.map_set_active(_carte, true)
	NavigationServer3D.map_changed.connect(_mise_en_service, CONNECT_DEFERRED)
	add_to_group(GROUPE)
	get_tree().call_group(OUVERTURES, "ouvrir_les_chemins")

	var debut := Time.get_ticks_msec()
	var voisine := _carte_d_un_autre_gros()
	if voisine != null:
		_geometrie = voisine._geometrie
	else:
		var decor: GDScript = load("res://scripts/decor_brise.gd") if _gabarit.get("detruit", false) else null
		get_tree().call_group(CONSTRUCTIONS, "cacher_aux_chemins", true)
		if decor != null:
			decor.cacher_aux_chemins(_racine, true)
		NavigationServer3D.parse_source_geometry_data(_maillage, _geometrie, _racine)
		get_tree().call_group(CONSTRUCTIONS, "cacher_aux_chemins", false)
		if decor != null:
			decor.cacher_aux_chemins(_racine, false)
	if not _gabarit.is_empty():
		_ecarter_l_eau()
		if voisine == null:
			_ecarter_l_escalier()
	elif Catalogue.systeme_actif("chemins_ennemis"):
		_ecarter_le_bas_de_l_escalier()
	duree_lecture_ms = Time.get_ticks_msec() - debut
	_calculer()


# Le décor qu'elle a lu sert aussi à celle-ci : le relire arrêterait le jeu un instant.
func _carte_d_un_autre_gros() -> Node:
	if _gabarit.is_empty():
		return null
	for autre: Node in get_tree().get_nodes_in_group(GROUPE):
		if autre != self and autre._racine == _racine and not autre._gabarit.is_empty() \
				and autre._gabarit["detruit"] == _gabarit["detruit"]:
			return autre
	return null


## Le joueur a construit (maison.gd) : chaque carte des chemins de la scène se
## refait en tâche de fond, et l'ancienne sert en attendant.
static func refaire(noeud: Node) -> void:
	if not noeud.is_inside_tree():  # la carte se referme : plus rien à refaire
		return
	var racine := noeud
	while racine.get_parent() != noeud.get_tree().root:
		racine = racine.get_parent()
	for navigation: Node in noeud.get_tree().get_nodes_in_group(GROUPE):
		if navigation._racine == racine:
			navigation._calculer()


# Le décor lu au lancement, plus ce que le joueur a construit.
func _calculer() -> void:
	if _futur != null:
		_a_refaire = true
		return
	var geometrie := _geometrie
	var constructions := get_tree().get_nodes_in_group(CONSTRUCTIONS)
	if not constructions.is_empty():
		geometrie = NavigationMeshSourceGeometryData3D.new()
		geometrie.merge(_geometrie)
		for construction in constructions:
			construction.ajouter_aux_chemins(geometrie)
	_futur = _maillage.duplicate()
	_futur.clear()
	_debut_calcul = Time.get_ticks_msec()
	NavigationServer3D.bake_from_source_geometry_data_async(_futur, geometrie, _calcul_fini)


# Le terrain plus bas que l'eau n'est pas calculé.
func _ecarter_l_eau() -> void:
	var bornes := _geometrie.get_bounds()
	var eau: float = _gabarit["niveau_eau"]
	_maillage.filter_baking_aabb = AABB(Vector3(bornes.position.x, eau, bornes.position.z),
		Vector3(bornes.size.x, maxf(bornes.end.y - eau, 1.0), bornes.size.z))


# L'escalier des îles devient un bloc plein, qu'il soit déjà sorti de l'eau ou non.
func _ecarter_l_escalier() -> void:
	var bornes := _geometrie.get_bounds()
	for iles: Node3D in _racine.get_tree().get_nodes_in_group("iles_volantes"):
		for contour in PlaceDeCombat.emprise_escalier(iles):
			_geometrie.add_projected_obstruction(contour, bornes.position.y, bornes.size.y, false)


# L'escalier des îles sort du lac après le calcul. On passe à côté de ses premières
# marches, et dessous quand elles sont assez hautes.
func _ecarter_le_bas_de_l_escalier() -> void:
	var bornes := _geometrie.get_bounds()
	for iles: Node3D in _racine.get_tree().get_nodes_in_group("iles_volantes"):
		var contour := PlaceDeCombat.bas_de_l_escalier(iles, _maillage.agent_height + 1.0)
		if not contour.is_empty():
			_geometrie.add_projected_obstruction(contour, bornes.position.y, bornes.size.y, false)


func _calcul_fini() -> void:
	# Peut être appelé hors du fil principal : on repasse par lui.
	_poser.call_deferred()


func _poser() -> void:
	duree_calcul_ms = Time.get_ticks_msec() - _debut_calcul
	_maillage = _futur
	_futur = null
	nombre_polygones = _maillage.get_polygon_count()
	var au_sec := _mettre_l_eau_a_part()
	_temoin = Vector3.INF
	for sommet in _maillage.get_vertices():
		if sommet.x < _temoin.x and sommet.y > au_sec:
			_temoin = sommet
	if nombre_polygones == 0:
		push_error("navigation_ennemis.gd : carte vide, les ennemis iront tout droit.")
		return
	if not _region.is_valid():
		_region = NavigationServer3D.region_create()
		NavigationServer3D.region_set_map(_region, _carte)
	_posee = true
	_base.clear()
	_rustines.clear()
	_combler(_trous.keys())
	_appliquer()
	if _a_refaire and is_inside_tree():  # la carte a pu se fermer pendant le calcul
		_a_refaire = false
		_calculer()


# L'eau profonde va dans sa région, et _maillage ne garde que le reste. Renvoie la hauteur
# au-dessus de laquelle on est sûrement au sec.
func _mettre_l_eau_a_part() -> float:
	_rive = {}
	var eau := _eau_profonde()
	if eau.is_empty():
		if _region_eau.is_valid():  # la nage vient d'être éteinte
			_eau_a_confier = _maillage.duplicate()
			_eau_a_confier.clear()
		return -INF
	var debut := Time.get_ticks_msec()
	var parts := EauDesChemins.separer(_maillage, eau["niveau"], eau["mouille"])
	_maillage = parts["terre"]
	_rive = parts["rive"]
	_eau_a_confier = parts["eau"]
	if not _region_eau.is_valid():
		_region_eau = NavigationServer3D.region_create()
		# Petite : mise en place d'un coup, sans la tâche de fond qui oublie (voir _confier()).
		NavigationServer3D.region_set_use_async_iterations(_region_eau, false)
		NavigationServer3D.region_set_map(_region_eau, _carte)
	NavigationServer3D.region_set_travel_cost(_region_eau, eau["cout"])
	if is_inside_tree():
		get_node("/root/Debug").noter("chemins", "%s : eau profonde à part, %d polygones sur %d, un mètre y compte pour %.1f, en %d ms" % [
			name, _eau_a_confier.get_polygon_count(), nombre_polygones, eau["cout"], Time.get_ticks_msec() - debut])
	return eau["niveau"]


# {} : l'eau ne compte pas. La carte d'un gros l'évite déjà (_ecarter_l_eau()).
func _eau_profonde() -> Dictionary:
	return EauDesChemins.de_la_carte(_racine) if _gabarit.is_empty() else {}


## Un obstacle à peu près rond (un tronc) vient de disparaître : on comble le
## trou qu'il avait laissé, sans recalculer la carte. [param centre] est son
## pied, [param rayon] le sien. Sa collision doit déjà être désactivée.
func ouvrir(cle: Variant, centre: Vector3, rayon: float) -> void:
	ouvrir_ensemble({cle: {"centre": centre, "rayon": rayon}})


## Pareil pour plusieurs à la fois : la carte n'est parcourue qu'une fois.
func ouvrir_ensemble(trous: Dictionary) -> void:
	_trous.merge(trous, true)
	if _posee and not trous.is_empty():
		_combler(trous.keys())
		_appliquer()


## L'obstacle est revenu : le trou se rouvre.
func refermer(cle: Variant) -> void:
	_trous.erase(cle)
	if _rustines.erase(cle):
		_appliquer()


## Un mur vient de se percer : on passe de [param a] à [param b], pris sur ses deux
## faces, sans recalculer la carte. [param couche] : COUCHE_FERMEE pour une porte à enfoncer.
func relier(cle: Variant, a: Vector3, b: Vector3, couche := COUCHE_OUVERTE) -> void:
	delier(cle)
	var recul := ((a - b) * Vector3(1, 0, 1)).normalized() * (_maillage.agent_radius + _maillage.cell_size)
	var lien := NavigationServer3D.link_create()
	NavigationServer3D.link_set_map(lien, _carte)
	NavigationServer3D.link_set_bidirectional(lien, true)
	NavigationServer3D.link_set_start_position(lien, a + recul)
	NavigationServer3D.link_set_end_position(lien, b - recul)
	NavigationServer3D.link_set_navigation_layers(lien, couche)
	_liens[cle] = lien


## Le mur est réparé.
func delier(cle: Variant) -> void:
	if _liens.has(cle):
		NavigationServer3D.free_rid(_liens[cle])
		_liens.erase(cle)


## Les ennemis entrent dans [param batiment] : son intérieur a sa propre carte, plus
## fine, que la porte relie à la grande. [param zone] : ce qu'elle couvre ; [param dehors]
## et [param dedans] : les deux côtés de l'entrée ; tout est dans le repère du bâtiment.
## Les bâtiments de même [param sorte] partagent un seul calcul : ce qui n'est posé que
## dans l'un d'eux n'est vu que s'il est ouvert le premier.
func ouvrir_batiment(batiment: Node3D, sorte: String, zone: AABB, dehors: Vector3, dedans: Vector3) -> void:
	var region := NavigationServer3D.region_create()
	# Par défaut, Godot met une région en place en tâche de fond, et oublie la carte
	# qu'on lui donne pendant ce temps : l'intérieur manquait. Celui-ci est petit.
	NavigationServer3D.region_set_use_async_iterations(region, false)
	NavigationServer3D.region_set_map(region, _carte)
	NavigationServer3D.region_set_transform(region, batiment.global_transform)
	relier(batiment, batiment.to_global(dehors), batiment.to_global(dedans))
	if _dedans.has(sorte):
		_dedans[sorte]["regions"].append(region)
		if _dedans[sorte]["pret"]:
			_poser_dedans(sorte)
		return
	var maillage := _maillage.duplicate() as NavigationMesh
	maillage.clear()
	maillage.cell_size = CASE_DEDANS
	maillage.cell_height = CASE_DEDANS
	maillage.agent_height = HAUTEUR_DEDANS
	# Un escalier en colimaçon passe au-dessus de lui-même : le découpage habituel mêle
	# ses étages. Et le relief fin ajoute, d'un seul côté d'une arête, des points que le
	# polygone voisin n'a pas : ils ne se touchent plus, et la route s'arrête là.
	maillage.sample_partition_type = NavigationMesh.SAMPLE_PARTITION_LAYERS
	maillage.detail_sample_max_error = 32.0
	maillage.filter_baking_aabb = zone
	_dedans[sorte] = {"maillage": maillage, "regions": [region], "pret": false}
	var geometrie := NavigationMeshSourceGeometryData3D.new()
	var debut := Time.get_ticks_msec()
	maillage.geometry_source_geometry_mode = NavigationMesh.SOURCE_GEOMETRY_GROUPS_WITH_CHILDREN
	maillage.geometry_source_group_name = LUS_DEDANS
	var lus := _poses_dedans(batiment, zone)
	lus.append(batiment)
	for noeud in lus:
		noeud.add_to_group(LUS_DEDANS)
	NavigationServer3D.parse_source_geometry_data(maillage, geometrie, batiment)
	for noeud in lus:
		noeud.remove_from_group(LUS_DEDANS)
	duree_dedans_ms += Time.get_ticks_msec() - debut
	# Rendu peut-être hors du fil principal : on repasse par lui.
	debut = Time.get_ticks_msec()
	NavigationServer3D.bake_from_source_geometry_data_async(maillage, geometrie, func() -> void:
		duree_calcul_dedans_ms = maxi(duree_calcul_dedans_ms, Time.get_ticks_msec() - debut)
		_poser_dedans.call_deferred(sorte))


# Ce que la carte pose dans le bâtiment sans le ranger dessous : le canon au sommet de la
# tour de guet, un coffre. Sans eux, la route les traverse et l'ennemi reste contre.
func _poses_dedans(batiment: Node3D, zone: AABB) -> Array[Node]:
	return _racine.find_children("*", "StaticBody3D", true, false).filter(func(corps: StaticBody3D) -> bool:
		return zone.has_point(batiment.to_local(corps.global_position)) and not batiment.is_ancestor_of(corps))


## La carte d'un pays collé à celle-ci (monde/pays_voisin.gd), calculée d'avance par
## outils/mondes/cuire_chemins.gd. Rien ne la relie au reste : un ennemi reste dans son pays.
func ajouter_un_pays(nom: String, maillage: NavigationMesh, decalage: Vector3) -> void:
	if not _gabarit.is_empty() or _pays.has(nom) or not _carte.is_valid():
		return  # un gros reste sur la carte d'essai
	var region := NavigationServer3D.region_create()
	NavigationServer3D.region_set_map(region, _carte)
	NavigationServer3D.region_set_transform(region, Transform3D(Basis.IDENTITY, decalage))
	NavigationServer3D.region_set_navigation_mesh(region, maillage)
	_pays[nom] = region


func retirer_un_pays(nom: String) -> void:
	if _pays.has(nom):
		NavigationServer3D.free_rid(_pays[nom])
		_pays.erase(nom)


## Vrai quand les cartes de tous les bâtiments ouverts sont calculées.
func batiments_prets() -> bool:
	return est_prete() and _dedans.values().all(func(b: Dictionary) -> bool: return b["pret"])


## Les cartes des intérieurs, une par bâtiment ouvert.
func regions_dedans() -> Array[RID]:
	var regions: Array[RID] = []
	for sorte in _dedans:
		regions.append_array(_dedans[sorte]["regions"])
	return regions


func _poser_dedans(sorte: String) -> void:
	if not is_inside_tree():
		return  # la carte s'est fermée pendant le calcul
	var maillage: NavigationMesh = _dedans[sorte]["maillage"]
	_dedans[sorte]["pret"] = true
	# Toutes les régions d'une carte doivent annoncer les mêmes cases qu'elle.
	maillage.cell_size = _maillage.cell_size
	maillage.cell_height = _maillage.cell_height
	for region: RID in _dedans[sorte]["regions"]:
		NavigationServer3D.region_set_navigation_mesh(region, maillage)


## Une large ouverture dans un mur (brèche, grande porte) : trois liens, et tout ennemi
## engagé dedans continue. [param milieu] est au sol, dans l'épaisseur du mur ;
## [param travers] va de là à une face, [param cote] de là à un bord. [param detour] :
## fermée, il prend un autre chemin s'il est plus long de moins de tant de mètres.
## [param barre] : où ses battants la ferment, en mètres de [param milieu], vers
## [param travers]. Trop étroite pour ce gabarit : rien.
func ouvrir_passage(cle: String, milieu: Vector3, travers: Vector3, cote: Vector3, detour := 0.0, barre := 0.0) -> void:
	fermer_passage(cle)
	if cote.length() < _maillage.agent_radius + _maillage.cell_size / 2.0:
		return
	_passages[cle] = {"milieu": milieu, "travers": travers, "cote": cote, "detour": detour, "barre": barre}
	for part: float in PARTS:
		relier("%s %.1f" % [cle, part], milieu + cote * part - travers, milieu + cote * part + travers,
			COUCHE_FERMEE if detour > 0.0 else COUCHE_OUVERTE)


## Cette ouverture-là est un mur qu'il faudrait casser : une porte fermée passe avant.
func murer(cle: String) -> void:
	if not _passages.has(cle):
		return  # trop étroite pour ce gabarit
	_passages[cle]["mur"] = true
	for part: float in PARTS:
		NavigationServer3D.link_set_navigation_layers(_liens["%s %.1f" % [cle, part]], COUCHE_MUR)


func fermer_passage(cle: String) -> void:
	if _passages.erase(cle):
		for part: float in PARTS:
			delier("%s %.1f" % [cle, part])


# Le bord du trou (arêtes d'un seul polygone, près du tronc) est relié au centre
# par des triangles. Une arête qu'un autre obstacle sépare du centre reste telle.
func _combler(cles: Array) -> void:
	if cles.is_empty():
		return
	if _base.is_empty():
		for i in _maillage.get_polygon_count():
			_base.append(_maillage.get_polygon(i))
	var aretes := {}  # [petit, grand] -> [de, vers], seulement celles d'un bord
	for i in _maillage.get_polygon_count():
		_compter_les_aretes(_maillage.get_polygon(i), aretes)
	for cle in cles:
		_combler_un_trou(cle, aretes)


# Une arête vue deux fois est entre deux polygones : elle n'est au bord de rien.
static func _compter_les_aretes(polygone: PackedInt32Array, aretes: Dictionary) -> void:
	for j in polygone.size():
		var a := polygone[j]
		var b := polygone[(j + 1) % polygone.size()]
		var paire := Vector2i(mini(a, b), maxi(a, b))
		if not aretes.erase(paire):
			aretes[paire] = [a, b]


func _combler_un_trou(cle: Variant, aretes: Dictionary) -> void:
	var centre: Vector3 = _trous[cle]["centre"]
	var portee: float = _trous[cle]["rayon"] + _maillage.agent_radius + 2.0 * CASE
	var sommets := _maillage.get_vertices()
	var bord: Array = []
	var hauteur := 0.0
	var espace := (_racine as Node3D).get_world_3d().direct_space_state
	for arete in aretes.values():
		if _rive.has(arete[0]) and _rive.has(arete[1]):
			continue  # au bord de l'eau profonde, la région voisine continue
		if not (_proche(sommets[arete[0]], centre, portee) and _proche(sommets[arete[1]], centre, portee)):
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
		_compter_les_aretes(triangle, aretes)


func _proche(sommet: Vector3, centre: Vector3, portee: float) -> bool:
	return Vector2(sommet.x - centre.x, sommet.z - centre.z).length() <= portee \
		and absf(sommet.y - centre.y) < 1.5


func _appliquer() -> void:
	if not _base.is_empty():
		_maillage.clear_polygons()
		for polygone in _base:
			_maillage.add_polygon(polygone)
		for cle in _rustines:
			for triangle in _rustines[cle]:
				_maillage.add_polygon(triangle)
	_confier()


# Godot met une carte en service en tâche de fond, sur plusieurs images, et oublie celle
# qu'on lui donne pendant ce temps (nav_region_3d.cpp, 4.8) : les ennemis gardaient
# l'ancienne et poussaient contre un mur neuf. La plus récente attend donc son tour.
func _confier() -> void:
	if not is_inside_tree():
		return  # la carte s'est fermée pendant le calcul
	if _confiee >= 0:
		if not _a_confier:
			get_node("/root/Debug").noter("chemins", "%s : nouvelle carte pendant la mise en service de l'ancienne, elle attend" % name)
		_a_confier = true
		return
	_confiee = NavigationServer3D.region_get_iteration_id(_region)
	_a_verifier = _eau_a_confier != null
	if _a_verifier:
		NavigationServer3D.region_set_navigation_mesh(_region_eau, _eau_a_confier)
		_eau_a_confier = null
	NavigationServer3D.region_set_navigation_mesh(_region, _maillage)


func _mise_en_service(carte: RID) -> void:
	# Un lien ajouté prévient aussi : seul le numéro de la région dit si la nôtre est arrivée.
	if carte != _carte or _confiee < 0 or NavigationServer3D.region_get_iteration_id(_region) == _confiee:
		return
	if _a_verifier:
		# L'eau est prête la première : ce que Godot vient de mettre en service a pu être
		# commencé avec elle et l'ancienne terre. Il recommence dès qu'un réglage de la carte
		# change ; celui-ci ne sert pas (pas de raccord par les bords).
		_a_verifier = false
		var marge := NavigationServer3D.map_get_edge_connection_margin(_carte)
		NavigationServer3D.map_set_edge_connection_margin(_carte, 0.5 if marge < 0.4 else 0.25)
		return
	_confiee = -1
	if _a_confier:
		_a_confier = false
		_confier()


## Vrai quand les chemins tiennent compte de tout ce qui a été demandé : ni calcul, ni
## mise en service en cours.
func est_a_jour() -> bool:
	return _posee and _futur == null and _confiee < 0


## Vrai quand la carte est calculée et interrogeable.
func est_prete() -> bool:
	if not _prete and _posee:
		# Les intérieurs des bâtiments arrivent souvent avant la grande carte : c'est elle
		# qu'on attend. La recherche parcourt tout : on s'arrête au premier succès.
		_prete = NavigationServer3D.map_get_iteration_id(_carte) > 0 \
			and NavigationServer3D.map_get_closest_point_owner(_carte, _temoin) == _region
	return _prete


func chemin(depart: Vector3, arrivee: Vector3) -> PackedVector3Array:
	if not est_prete():
		return PackedVector3Array()
	var route := _route(depart, arrivee)
	# Dans une brèche, la carte est vide : engagé dedans, il ressortirait par
	# l'entrée à chaque calcul. Il continue vers l'autre bout.
	for passage: Dictionary in _passages.values():
		if _engage(passage, depart):
			var directe := _par_le_bon_bout(passage, depart, arrivee)
			if not directe.is_empty():
				return directe
			for i in mini(route.size() - 1, 4):
				if _traverse(passage, route[i], route[i + 1]):
					route = route.slice(i)
					route[0] = depart
					return route
	if not _liens.is_empty():
		for i in range(1, mini(route.size() - 1, 4)):
			if _entre(depart, route[i], route[i + 1]):
				route = route.slice(i)
				route[0] = depart
				break
	return route


# Le chemin le plus court, portes fermées comprises. S'il en traverse une, celui qui les évite
# toutes passe avant, tant qu'il ne rallonge pas de plus que son "detour". Le coût d'entrée
# d'un lien, prévu par Godot pour cela, ne suffit pas : une porte y passait avant une brèche
# plus proche.
# Par un mur, pareil : une porte fermée passe avant lui.
func _route(depart: Vector3, arrivee: Vector3) -> PackedVector3Array:
	var route := _la_plus_courte(depart, arrivee, COUCHE_OUVERTE | COUCHE_FERMEE | COUCHE_MUR)
	if _passages.values().any(func(p: Dictionary) -> bool: return p.get("mur", false) and _passe_par(p, route)):
		route = _sans(COUCHE_MUR, route, depart, arrivee)
	return _sans(COUCHE_MUR | COUCHE_FERMEE, route, depart, arrivee)


func _la_plus_courte(depart: Vector3, arrivee: Vector3, couches: int) -> PackedVector3Array:
	return NavigationServer3D.map_get_path(_carte, depart, arrivee, true, couches)


# La route sans ces [param couches], ou [param route] si elle évite un trop long détour.
func _sans(couches: int, route: PackedVector3Array, depart: Vector3, arrivee: Vector3) -> PackedVector3Array:
	var detour := 0.0
	for passage: Dictionary in _passages.values():
		if passage["detour"] > detour and _passe_par(passage, route):
			detour = passage["detour"]
	if detour <= 0.0:
		return route
	var autre := _la_plus_courte(depart, arrivee, (COUCHE_OUVERTE | COUCHE_FERMEE | COUCHE_MUR) & ~couches)
	if autre.is_empty() or autre[-1].distance_to(arrivee) > route[-1].distance_to(arrivee) + _maillage.cell_size \
			or _longueur(autre) > _longueur(route) + detour:
		return route
	return autre


static func _longueur(route: PackedVector3Array) -> float:
	var longueur := 0.0
	for i in range(1, route.size()):
		longueur += route[i - 1].distance_to(route[i])
	return longueur


# Engagé dans une ouverture, il n'a que deux sorties : celle du chemin le plus court.
# Partir de lui ne suffit pas : Godot part du bord le plus proche, souvent celui de derrière,
# ou d'un bout de sol perdu dans la pierre. Fermée, il est d'un côté des battants : la sortie
# d'en face compte son "detour" en plus, comme pour qui vient de dehors.
func _par_le_bon_bout(passage: Dictionary, depart: Vector3, arrivee: Vector3) -> PackedVector3Array:
	var cote: Vector3 = passage["cote"].normalized()
	var marge := maxf(passage["cote"].length() - _maillage.agent_radius, 0.0)
	var de_travers := clampf((depart - passage["milieu"]).dot(cote), -marge, marge)
	var choisie := PackedVector3Array()
	var la_plus_courte := INF
	var ferme: bool = passage["detour"] > 0.0
	var de_son_cote := 1.0 if (depart - passage["milieu"]).dot(passage["travers"].normalized()) > passage["barre"] else -1.0
	for sens: float in [-1.0, 1.0]:
		# Là où la carte reprend, derrière la face du mur.
		var vers: Vector3 = passage["travers"] * sens
		vers += vers.normalized() * _maillage.agent_radius
		var route := _route(passage["milieu"] + cote * de_travers + vers, arrivee)
		if route.is_empty():
			continue
		var sorti := (depart - route[0]).dot(vers) >= 0.0
		if sorti:  # la carte est là : sa route part de lui
			route = _route(depart, arrivee)
			route[0] = depart
		else:
			route.insert(0, depart)
		# De cette sortie, la route revient dans l'ouverture : c'est l'autre qu'il lui faut.
		if _passe_par(passage, route.slice(0 if sorti else 1)):
			continue
		var longueur := _longueur(route)
		if ferme and sens != de_son_cote:
			longueur += passage["detour"]
		if longueur < la_plus_courte:
			la_plus_courte = longueur
			choisie = route
	return choisie


## Comme chemin(), d'un bout à l'autre d'une grande carte. Godot arrête d'ordinaire sa
## recherche après 4096 polygones : assez pour un ennemi, pas pour un voyage. Plus lent.
func chemin_complet(depart: Vector3, arrivee: Vector3) -> PackedVector3Array:
	if not est_prete():
		return PackedVector3Array()
	var demande := NavigationPathQueryParameters3D.new()
	demande.map = _carte
	demande.start_position = depart
	demande.target_position = arrivee
	demande.navigation_layers = COUCHE_OUVERTE | COUCHE_FERMEE
	demande.path_search_max_polygons = 0
	var reponse := NavigationPathQueryResult3D.new()
	NavigationServer3D.query_path(demande, reponse)
	return reponse.path


# Vrai si [param point] est déjà en route de [param a] vers [param b], à une case près :
# sous un étage ou un escalier, non.
func _entre(point: Vector3, a: Vector3, b: Vector3) -> bool:
	var sur := Geometry3D.get_closest_point_to_segment(point, a, b)
	var ecart := point - sur
	return sur != a and sur != b and Vector2(ecart.x, ecart.z).length() <= _maillage.cell_size \
		and absf(ecart.y) <= PRISE_LIEN


## Vrai si ce chemin passe par une ouverture faite depuis le calcul de la carte.
func par_un_passage(route: PackedVector3Array) -> bool:
	return _passages.values().any(_passe_par.bind(route))


## Les clés de ces ouvertures : le nom d'une porte (porte_du_chateau.gd) ou d'une brèche.
func passages_sur(route: PackedVector3Array) -> Array:
	return _passages.keys().filter(func(cle: String) -> bool: return _passe_par(_passages[cle], route))


func _passe_par(passage: Dictionary, route: PackedVector3Array) -> bool:
	return range(route.size() - 1).any(func(i: int) -> bool: return _traverse(passage, route[i], route[i + 1]))


# Vrai si [param point] est dans l'ouverture ou juste devant, là où la carte est vide.
# Devant, il doit être assez au milieu pour ne pas accrocher le bord.
func _engage(passage: Dictionary, point: Vector3) -> bool:
	var ici: Vector3 = point - passage["milieu"]
	var epaisseur: float = passage["travers"].length()
	var largeur: float = passage["cote"].length()
	var le_long := absf(ici.dot(passage["travers"] / epaisseur))
	if le_long > epaisseur:
		largeur -= _maillage.agent_radius - _maillage.cell_size / 2.0
	# Le bord de la carte est simplifié : il recule encore, par endroits, d'une case.
	var vide := _maillage.agent_radius + (1.0 + _maillage.edge_max_error) * _maillage.cell_size
	return absf(ici.y) < _maillage.agent_height and le_long < epaisseur + vide \
		and absf(ici.dot(passage["cote"].normalized())) <= largeur


# Vrai si aller de [param a] à [param b] traverse l'ouverture.
func _traverse(passage: Dictionary, a: Vector3, b: Vector3) -> bool:
	var travers: Vector3 = passage["travers"].normalized()
	var avant: float = (a - passage["milieu"]).dot(travers)
	var apres: float = (b - passage["milieu"]).dot(travers)
	if avant * apres >= 0.0:
		return false
	var au_milieu := a.lerp(b, avant / (avant - apres)) - (passage["milieu"] as Vector3)
	return absf(au_milieu.y) < _maillage.agent_height \
		and absf(au_milieu.dot(passage["cote"].normalized())) < passage["cote"].length()


## Le point du sol praticable le plus proche ; [param point] lui-même tant que la
## carte n'est pas prête.
func point_praticable(point: Vector3) -> Vector3:
	return NavigationServer3D.map_get_closest_point(_carte, point) if est_prete() else point


## Le point praticable le plus proche de [param point].
func au_plus_pres(point: Vector3) -> Vector3:
	return NavigationServer3D.map_get_closest_point(_carte, point) if est_prete() else point


## Vrai si un chemin va jusqu'à ce point, à un pas près (sinon il s'arrête avant).
func mene_a(depart: Vector3, arrivee: Vector3) -> bool:
	var route := chemin(depart, arrivee)
	return not route.is_empty() and route[-1].distance_to(arrivee) <= 1.5


func _exit_tree() -> void:
	for cle in _liens.keys():
		delier(cle)
	for region in regions_dedans():
		NavigationServer3D.free_rid(region)
	if _region_eau.is_valid():
		NavigationServer3D.free_rid(_region_eau)
	for nom: String in _pays.keys():
		retirer_un_pays(nom)
	if _region.is_valid():
		NavigationServer3D.free_rid(_region)
	if _carte.is_valid():
		NavigationServer3D.free_rid(_carte)
