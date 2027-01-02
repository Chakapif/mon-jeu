extends Node3D
## =============================================================================
## pays_voisin.gd — Un second pays, collé à la carte, sans écran de chargement
## =============================================================================
## Système « pays_du_nord » (data/systemes.json), réglages dans data/pays_voisin.json. Posé par
## main.gd. Le pays est un monde de scripts/bdd/data/mondes/ : son terrain, son décor, ses lieux
## et ses ennemis. Rien d'autre : forteresse, boss et vagues restent ceux de la carte.
##
##   LOIN      seul son horizon se voit, un maillage très léger ;
##   PREPARE   le héros approche de la porte : tout se calcule dans un autre fil ;
##   POSE      les morceaux arrivent, quelques millisecondes par image ;
##   LA        on y marche : la porte de guerre s'ouvre quand le héros arrive (est_la()). Avant,
##             elle est fermée, et un mur invisible la double ;
##   RETIRE    le héros est reparti loin de l'autre côté : tout s'en va, de même.
##
## Le pays garde ses places à lui : ce nœud est décalé, ses enfants ne le savent pas.

const Monde := preload("res://scripts/monde/monde.gd")
const TerrainMonde := preload("res://scripts/monde/terrain_monde.gd")
const DecorMonde := preload("res://scripts/monde/decor_monde.gd")
const PoserLieux := preload("res://scripts/monde/poser_lieux.gd")
const Nature := preload("res://scripts/nature.gd")
const SolLande := preload("res://scripts/sol_lande.gd")
const Navigation := preload("res://scripts/navigation_ennemis.gd")
const Coulisses := preload("res://scripts/coulisses.gd")
const CHEMINS := "res://assets/mondes/%s/chemins_ennemis.res"
const CHEMIN_REGLAGES := "res://scripts/bdd/data/pays_voisin.json"
const SYSTEME := "pays_du_nord"
const GROUPE := &"pays_voisins"
const TOUTES_LES := 0.25   # s entre deux regards sur la distance
const PAS_HORIZON := 8     # un point du relief sur huit
const ECLAT_MAX := 4.0     # une couleur de sommet s'arrête à 1 : la matière multiplie
const SOUS_LE_SOL := 3.0   # m : l'horizon passe sous le vrai terrain
const LONG_MS := 25.0
const MORCEAUX_RETIRES := 40  # nœuds rendus d'un coup
const DERRIERE_LA_HERSE := 0.8  # m : la porte fermée arrête le héros avant ce mur-là, qu'il ne voit pas

enum Etat { LOIN, PREPARE, POSE, LA, RETIRE }

var reglages: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN_REGLAGES))
var etat := Etat.LOIN
var nom := ""

var _porte := Vector2()
var _tache := -1
var _relief: Monde.Relief
var _terrain: Node3D
var _decor: Node3D
var _lieux: Node3D
var _nature: Node3D  # les arbres réalistes, à la place de ceux du décor
var _sol: Node3D     # le sol et l'herbe de la lande
var _fichiers := PackedStringArray()
var _gardes: Array[Resource] = []  # les modèles des lieux, le temps de les poser
var _a_faire: Array[Callable] = []
var _horizon: MeshInstance3D
var _tableaux_horizon: Array = []
var _barriere: StaticBody3D
var _ennemis_ajoutes := false
var _attente := 0.0
var _debut := 0
var longs := PackedStringArray()  # les morceaux trop longs de la dernière pose
var _pire_ms := 0.0
var _y_est := false        # le héros est de l'autre côté de la porte
var _caches: Array[Node3D] = []  # ce qu'on a caché de la carte
var _pans_eteints: Array = []    # du dôme, le temps du voyage
var _feuille: ImageTexture  # sa carte, lue au premier passage


func _ready() -> void:
	name = "PaysDuNord"
	if Monde.ouvert != "":  # la carte ouverte est déjà un monde à elle seule
		queue_free()
		return
	add_to_group(GROUPE)
	add_to_group(Navigation.CONSTRUCTIONS)  # pour cacher_aux_chemins()
	nom = reglages["monde"]
	position = Vector3(reglages["decalage"][0], reglages["decalage"][1], reglages["decalage"][2])
	_porte = Vector2(reglages["porte"][0], reglages["porte"][1])
	Monde.reglages(nom)  # lus ici : l'autre fil les trouve déjà là
	Monde.lieux(nom)
	_fermer_la_porte()
	_tache = WorkerThreadPool.add_task(_preparer_l_horizon)


func _exit_tree() -> void:
	_finir_la_tache()
	for noeud: Node in [_terrain, _decor, _lieux]:
		if noeud != null and not noeud.is_inside_tree():
			noeud.free()


func _process(delta: float) -> void:
	if etat == Etat.POSE or etat == Etat.RETIRE:
		_travailler(float(reglages["par_image_ms"]))
		return
	_attente -= delta
	if _attente > 0.0:
		return
	_attente = TOUTES_LES
	var joueur := get_tree().get_first_node_in_group("joueur") as Node3D
	if joueur != null:
		avancer(joueur.global_position)


## Une étape de plus, pour un héros en [param ici].
func avancer(ici: Vector3) -> void:
	match etat:
		Etat.LOIN:
			_montrer_l_horizon()
			if _tache < 0 and approche(ici):
				_commencer()
		Etat.PREPARE:
			if (_tache < 0 or WorkerThreadPool.is_task_completed(_tache)) and _fichiers_lus():
				_poser()
		Etat.LA:
			if chez_lui(ici) != _y_est:
				_passer_la_porte(not _y_est)
			_dessiner_le_necessaire(ici)
			if not _y_est and _de_la_porte(ici) > float(reglages["retire_m"]):
				_retirer()


# La carte graphique est déjà à sa limite : jamais les deux pays en entier dans la même image.
func _dessiner_le_necessaire(ici: Vector3) -> void:
	var loin := _de_la_porte(ici)
	var limites: Dictionary = reglages["decor_visible_m"]
	var pays := _y_est or loin < float(limites["avant_la_porte"])
	for noeud: Node3D in [_terrain, _decor, _lieux, _nature]:
		if noeud != null:
			noeud.visible = pays
	_horizon.visible = not pays
	_cacher_la_carte(_y_est and loin > float(limites["apres_la_porte"]))


func _cacher_la_carte(cachee: bool) -> void:
	if cachee == not _caches.is_empty():
		return
	if not cachee:
		for noeud in _caches:
			# Cachées avec la carte avant que l'évènement des dragons les range sous terre : les îles y restent.
			if is_instance_valid(noeud) and not noeud.is_in_group(Coulisses.GROUPE):
				noeud.visible = true
		_caches.clear()
		return
	for chemin: String in reglages["carte_cachee"]:
		var noeud := get_parent().get_node_or_null(chemin) as Node3D
		if noeud != null and noeud.visible:  # ce qui l'était déjà le reste
			noeud.visible = false
			_caches.append(noeud)


# La minimap et la grande carte montrent le pays où l'on est.
func _passer_la_porte(entre: bool) -> void:
	_y_est = entre
	_partager_l_herbe()
	_ouvrir_le_dome(entre)
	_noter("le héros entre" if entre else "le héros repart")
	if not entre:
		get_tree().call_group("vues_carte", "revenir_au_pays")
		return
	if _feuille == null:
		var image := Monde.image(nom, "carte.webp")
		if image == null:
			return
		image.generate_mipmaps()
		_feuille = ImageTexture.create_from_image(image)
	var zone := Rect2(_relief.coin + Vector2(position.x, position.z), Vector2.ONE * _relief.largeur())
	get_tree().call_group("vues_carte", "changer_de_pays", zone, _feuille)


# Le dôme est tendu au-dessus de la carte d'essai : de dehors, son voile couvrirait tout le pays.
# On ne rallume que les pans éteints ici, pas ceux qu'un combat a éteints.
func _ouvrir_le_dome(ouvert: bool) -> void:
	var dome := get_tree().get_first_node_in_group("dome_magique")
	if dome == null:
		return
	if ouvert:
		_pans_eteints = dome.COTES.filter(dome.pan_allume)
	for pan: String in _pans_eteints:
		if ouvert:
			dome.eteindre_pan(pan)
		else:
			dome.rallumer_pan(pan)
	if not ouvert:
		_pans_eteints = []


## Vrai si l'on peut y marcher : la porte peut s'ouvrir (porte_de_guerre.gd).
func est_la() -> bool:
	return etat == Etat.LA


## Vrai si ce point est de l'autre côté de la porte.
func chez_lui(point: Vector3) -> bool:
	return point.z < _porte.y


func approche(point: Vector3) -> bool:
	return chez_lui(point) or _de_la_porte(point) < float(reglages["prepare_m"])


## Pour une partie enregistrée là-bas (sauvegarde.gd) : tout, tout de suite. Le jeu s'arrête
## quelques secondes, au lancement seulement.
func etre_pret(point: Vector3) -> void:
	if not chez_lui(point):
		return
	while etat != Etat.LA:
		_finir_la_tache()
		match etat:
			Etat.LOIN:
				_montrer_l_horizon()
				_commencer()
			Etat.PREPARE: _poser()
			_: _travailler(INF)
	avancer(point)


func _finir_la_tache() -> void:
	if _tache >= 0:
		WorkerThreadPool.wait_for_task_completion(_tache)
		_tache = -1


func _de_la_porte(point: Vector3) -> float:
	return Vector2(point.x, point.z).distance_to(_porte)


# --- Préparer, dans un autre fil ----------------------------------------------------

func _commencer() -> void:
	etat = Etat.PREPARE
	_debut = Time.get_ticks_msec()
	_terrain = TerrainMonde.neuf(nom)
	_terrain.passage_sud = [_porte.x - position.x, float(reglages["largeur_m"])]
	_decor = DecorMonde.neuf()
	_lieux = PoserLieux.neuf(nom)
	_fichiers = _lieux.fichiers()
	for chemin: String in [CHEMINS % nom, DecorMonde.FORMES]:
		if ResourceLoader.exists(chemin):
			_fichiers.append(chemin)
	for fichier in _fichiers:
		ResourceLoader.load_threaded_request(fichier)
	_tache = WorkerThreadPool.add_task(func() -> void:
		_terrain.preparer(_relief, true)
		_decor.preparer(nom, _relief))
	_noter("le héros approche : préparation")


# Au bord, dans le passage, son sol part de la hauteur de la porte (0) : une marche, même de
# 15 cm, arrête un héros qui court. Le point suivant du relief garde la sienne.
func _adoucir_le_seuil() -> void:
	var milieu := _porte.x - float(reglages["decalage"][0])  # hors du fil du jeu, « position » ne se lit pas
	var demi := float(reglages["largeur_m"]) / 2.0 + _relief.pas
	var bord := (_relief.cote - 1) * _relief.cote
	for i in _relief.cote:
		if absf(_relief.coin.x + i * _relief.pas - milieu) <= demi:
			_relief.hauteurs[bord + i] = 0.0


func _fichiers_lus() -> bool:
	for fichier in _fichiers:
		if ResourceLoader.load_threaded_get_status(fichier) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			return false
	return true


# Le relief se lit une fois, au lancement ; il sert aussi à l'horizon.
func _preparer_l_horizon() -> void:
	_relief = Monde.lire_le_relief(nom)
	_adoucir_le_seuil()
	@warning_ignore("integer_division")
	var n := (_relief.cote - 1) / PAS_HORIZON + 1
	var points := PackedVector3Array()
	var teintes := PackedColorArray()
	var triangles := PackedInt32Array()
	for z in n:
		for x in n:
			var h := _relief.hauteurs[z * PAS_HORIZON * _relief.cote + x * PAS_HORIZON]
			points.append(Vector3(_relief.coin.x + x * PAS_HORIZON * _relief.pas, h - SOUS_LE_SOL,
				_relief.coin.y + z * PAS_HORIZON * _relief.pas))
			teintes.append(_teinte(h, _relief.pente(points[-1].x, points[-1].z)))
	for z in n - 1:
		for x in n - 1:
			var a := z * n + x
			triangles.append_array(PackedInt32Array([a, a + 1, a + n, a + 1, a + n + 1, a + n]))
	var tableaux := []
	tableaux.resize(Mesh.ARRAY_MAX)
	tableaux[Mesh.ARRAY_VERTEX] = points
	tableaux[Mesh.ARRAY_COLOR] = teintes
	tableaux[Mesh.ARRAY_INDEX] = triangles
	var outil := SurfaceTool.new()
	outil.create_from_arrays(tableaux)
	outil.generate_normals()
	_tableaux_horizon = outil.commit_to_arrays()


# Ce qui multiplie l'image de roche : lande brune en bas, roche, puis neige en haut, qui ne
# tient pas sur les pentes raides.
func _teinte(h: float, pente_deg: float) -> Color:
	var bas := Color(0.85, 0.8, 0.6).lerp(Color(1.0, 1.02, 1.1), smoothstep(8.0, 26.0, h))
	var neige := smoothstep(34.0, 70.0, h) * (1.0 - smoothstep(34.0, 50.0, pente_deg))
	return bas.lerp(Color(3.4, 3.6, 4.0), neige) / ECLAT_MAX


func _montrer_l_horizon() -> void:
	if _horizon != null or (_tache >= 0 and not WorkerThreadPool.is_task_completed(_tache)):
		return
	_finir_la_tache()
	Monde.garder_le_relief(nom, _relief)
	_horizon = MeshInstance3D.new()
	_horizon.name = "Horizon"
	var maillage := ArrayMesh.new()
	maillage.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _tableaux_horizon)
	_tableaux_horizon = []
	_horizon.mesh = maillage
	var matiere := StandardMaterial3D.new()
	matiere.vertex_color_use_as_albedo = true
	matiere.albedo_color = Color(ECLAT_MAX, ECLAT_MAX, ECLAT_MAX)
	matiere.albedo_texture = load(reglages["horizon"]["image"])
	matiere.normal_enabled = true
	matiere.normal_texture = load(reglages["horizon"]["relief"])
	matiere.uv1_triplanar = true  # sur trois faces : vue du dessus seulement, elle s'étirerait
	matiere.uv1_world_triplanar = true
	matiere.uv1_scale = Vector3.ONE / float(reglages["horizon"]["taille_m"])
	matiere.roughness = 1.0
	matiere.metallic_specular = 0.0
	_horizon.material_override = matiere
	_horizon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_horizon)


# --- Poser et retirer, par petits morceaux ------------------------------------------

func _poser() -> void:
	longs.clear()
	etat = Etat.POSE  # d'abord : une erreur plus bas ne doit pas recommencer à chaque regard
	_pire_ms = 0.0
	_finir_la_tache()
	for fichier in _fichiers:
		_gardes.append(ResourceLoader.load_threaded_get(fichier))
	_noter("prêt en %d ms, on pose" % (Time.get_ticks_msec() - _debut))
	for noeud: Node3D in [_terrain, _decor, _lieux]:
		add_child(noeud)
	_a_faire.clear()
	_a_faire.append_array(_terrain.etapes())
	_a_faire.append_array(_decor.etapes())
	_a_faire.append(_habiller)
	_a_faire.append_array(_lieux.etapes())


# La même lande que sur la carte. Ces deux-là parlent en places de la carte, d'où « top_level ».
func _habiller() -> Array[Callable]:
	_sol = SolLande.new()
	_nature = Nature.new()
	_nature.par_etapes = true
	for noeud: Node3D in [_sol, _nature]:
		noeud.top_level = true
		noeud.carte = ^".."
	var liste: Array[Callable] = [func() -> void:
		add_child(_sol)
		_partager_l_herbe()]
	if Catalogue.systeme_actif(Nature.SYSTEME):
		add_child(_nature)
		liste.append_array(_nature.etapes())
	else:
		_nature.free()
		_nature = null
	return liste


# Un seul tapis d'herbe à la fois : celui du pays où l'on est.
func _partager_l_herbe() -> void:
	for sol: Node in get_tree().get_nodes_in_group(SolLande.GROUPE):
		sol.herbe.visible = (sol == _sol) == _y_est


func _travailler(budget_ms: float) -> void:
	var fin := Time.get_ticks_usec() + budget_ms * 1000.0
	while not _a_faire.is_empty():
		var avant := Time.get_ticks_usec()
		var etape: Callable = _a_faire.pop_front()
		var suite: Variant = etape.call()
		if suite is Array:
			for i in suite.size():
				_a_faire.insert(i, suite[i])
		var duree := (Time.get_ticks_usec() - avant) / 1000.0
		_pire_ms = maxf(_pire_ms, duree)
		if duree > LONG_MS:  # une image de trop se voit : dire laquelle
			longs.append("%s %s %.0f ms" % [etape.get_method(), etape.get_bound_arguments().map(func(a: Variant) -> String:
				return a.get("id", "") if a is Dictionary else str(a)), duree])
			_noter("morceau long, %s" % longs[-1])
		if Time.get_ticks_usec() >= fin:
			break
	if not _a_faire.is_empty():
		return
	if etat == Etat.POSE:
		if not _terrain.has_node("Sol/Collision"):  # une erreur en route : la porte reste fermée
			set_process(false)
			push_error("pays_voisin.gd : « %s » n'a pas pu se poser" % nom)
			return
		_arrive()
	else:
		etat = Etat.LOIN
		_noter("retiré, plus long morceau %.1f ms" % _pire_ms)


func _arrive() -> void:
	etat = Etat.LA
	if ResourceLoader.exists(CHEMINS % nom):
		# Différé : le premier ennemi n'a peut-être pas encore créé la carte des chemins.
		Navigation.pour(self).ajouter_un_pays.call_deferred(nom, load(CHEMINS % nom), position)
	_gardes.clear()
	_barriere.process_mode = Node.PROCESS_MODE_DISABLED
	if not _ennemis_ajoutes:
		_ennemis_ajoutes = true
		var postes: Array = Monde.lire(nom, "postes_ennemis.json", [])
		get_tree().call_group("postes_ennemis", "ajouter_un_pays", nom, postes, position)
	_noter("posé en %d ms en tout, plus long morceau %.1f ms ; la porte est ouverte" % [
		Time.get_ticks_msec() - _debut, _pire_ms])


func _retirer() -> void:
	etat = Etat.RETIRE
	_cacher_la_carte(false)
	Navigation.pour(self).retirer_un_pays(nom)
	_pire_ms = 0.0
	_barriere.process_mode = Node.PROCESS_MODE_INHERIT
	if _horizon != null:
		_horizon.visible = true
	_a_faire = []
	var racines: Array[Node3D] = [_lieux, _decor, _terrain]
	for noeud: Node3D in [_nature, _sol]:
		if noeud != null:  # avant le terrain, dont ils se servent
			_a_faire.append(noeud.queue_free)
	for noeud: Node3D in [_lieux, _decor, _terrain.get_node("Sol"), _terrain]:
		var enfants := noeud.get_children()
		for debut in range(0, enfants.size(), MORCEAUX_RETIRES):
			_a_faire.append(func() -> void:
				for enfant in enfants.slice(debut, debut + MORCEAUX_RETIRES):
					enfant.queue_free())
	_a_faire.append(func() -> void:
		for noeud in racines:
			noeud.queue_free())
	_terrain = null
	_decor = null
	_lieux = null
	_nature = null
	_sol = null


# Tant que le pays n'est pas là, personne ne passe : derrière la porte, il n'y a pas de sol.
func _fermer_la_porte() -> void:
	_barriere = StaticBody3D.new()
	_barriere.name = "PorteFermee"
	_barriere.disable_mode = CollisionObject3D.DISABLE_MODE_REMOVE
	var forme := BoxShape3D.new()
	forme.size = Vector3(float(reglages["largeur_m"]) + 2.0, 60.0, 1.0)
	var mur := CollisionShape3D.new()
	mur.shape = forme
	_barriere.add_child(mur)
	add_child(_barriere)
	_barriere.position = Vector3(_porte.x, 25.0, _porte.y - DERRIERE_LA_HERSE) - position


## La carte des chemins de la carte d'essai se calcule sans le pays : il apporte la sienne.
func cacher_aux_chemins(caches: bool) -> void:
	for corps: StaticBody3D in find_children("*", "StaticBody3D", true, false):
		if corps == _barriere:
			continue
		if caches:
			corps.set_meta(&"calque", corps.collision_layer)
			corps.collision_layer = 0
		elif corps.has_meta(&"calque"):
			corps.collision_layer = corps.get_meta(&"calque")


func ajouter_aux_chemins(_geometrie: NavigationMeshSourceGeometryData3D) -> void:
	pass


func _noter(message: String) -> void:
	get_node("/root/Debug").noter("pays", "%s : %s" % [nom, message])
