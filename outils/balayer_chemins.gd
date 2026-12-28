extends SceneTree
## =============================================================================
## balayer_chemins.gd — Où les ennemis se coincent, sur toute la carte d'essai
## =============================================================================
## Envoie des ennemis vers des points répartis partout, sans joueur, et classe
## les endroits où ils se coincent. À relancer après chaque changement de décor :
##   godot --headless --fixed-fps 60 --path . -s res://outils/balayer_chemins.gd
## Options, après « -- » :
##   --pas=10            écart entre deux buts, en mètres
##   --zone=x1,z1,x2,z2  une partie de la carte seulement
##   --sans=systeme      éteint un système (pour comparer)
##   --rapport=balayage.log  les mêmes lignes que le fichier de partie, à lire
##                       avec python3 outils/lire_partie.py blocages balayage.log
## Toute la carte prend plusieurs minutes : ce n'est pas un test de verifier.sh.

const Calques := preload("res://scripts/calques.gd")
const Cartes := preload("res://scripts/cartes.gd")
const Navigation := preload("res://scripts/navigation_ennemis.gd")
const Suivi := preload("res://outils/suivi_chemins.gd")
const A_LA_FOIS := 40
const DISTANCE := 25.0
const TRAJETS_PAR_BUT := 2
const CASE := 3.0  # un endroit = une case, comme dans lire_partie.py
const BORD := 210.0
const ENTREE := 1.5  # une route qui finit à moins de ça y mène

var _scene: Node3D
var _navigation: Node
var _trajets: Array = []         # {depart, but, longueur}
var _finis: Array[Dictionary] = []
var _sans_chemin: Array[Vector3] = []


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	var options := _options()
	_scene = load(Cartes.CARTES["essai"]["scene"]).instantiate()
	for nom in ["EvenementManche", "DragonVolant", "BossDragon", "Ennemis", "BulleEnnemis"]:
		var noeud := _scene.find_child(nom, true, false)
		if noeud != null:
			noeud.free()
	root.add_child(_scene)
	current_scene = _scene
	if options.has("sans"):  # après l'entrée dans la carte, qui relit les données
		Catalogue.forcer_systeme(options["sans"], false)
	# Le joueur arrête les ennemis : loin, il ne gêne personne.
	var joueur: Node3D = _scene.get_node("Player")
	joueur.process_mode = Node.PROCESS_MODE_DISABLED
	joueur.global_position = Vector3(0.0, 400.0, 0.0)
	_navigation = Navigation.pour(_scene)
	while not _navigation.est_prete():
		await physics_frame
	# L'escalier des îles sort du lac en cours de partie.
	var iles := _scene.get_node("Essais/IlesVolantes")
	if not iles.presentes:
		iles.faire_surgir()
	while not iles.presentes:
		await physics_frame
	_preparer(float(options.get("pas", "10")), options.get("zone", ""))
	print("=== %d trajets, et %d buts où aucun chemin ne mène ===" % [_trajets.size(), _sans_chemin.size()])
	var debut := Time.get_ticks_msec()
	await _courir()
	_rendre_compte(options.get("rapport", ""), (Time.get_ticks_msec() - debut) / 1000.0)
	quit(0)


func _options() -> Dictionary:
	var lues := {}
	for argument in OS.get_cmdline_user_args():
		var paire := argument.trim_prefix("--").split("=", true, 1)
		lues[paire[0]] = paire[1] if paire.size() > 1 else ""
	return lues


func _preparer(pas: float, zone: String) -> void:
	var z := zone.split_floats(",") if zone != "" else PackedFloat64Array([-BORD, -BORD, BORD, BORD])
	var n := 0
	for i in floori((z[2] - z[0]) / pas) + 1:
		for j in floori((z[3] - z[1]) / pas) + 1:
			var but: Variant = _sol(Vector3(z[0] + i * pas, 0.0, z[1] + j * pas))
			if but == null:
				continue
			for k in TRAJETS_PAR_BUT:
				n += 1
				# L'angle d'or : des départs bien répartis, toujours les mêmes.
				var angle := n * 2.399963
				var depart: Variant = _sol(but + Vector3(sin(angle), 0.0, cos(angle)) * DISTANCE)
				if depart == null:
					continue
				var retour: PackedVector3Array = _navigation.chemin(but, depart)
				if _a_plat(retour[-1], depart) > ENTREE:
					continue  # parti d'un endroit fermé
				var route: PackedVector3Array = _navigation.chemin(depart, but)
				if _a_plat(route[-1], but) > ENTREE:
					_sans_chemin.append(but)
				_trajets.append({"depart": depart, "but": but, "longueur": _longueur(route)})
	# Mélangés, toujours pareil : ceux qui courent ensemble sont loin les uns des autres.
	seed(1)
	_trajets.shuffle()


## Le sol sous un point, si quelqu'un peut s'y tenir debout ; null sinon.
func _sol(point: Vector3) -> Variant:
	var espace := _scene.get_world_3d().direct_space_state
	var rayon := PhysicsRayQueryParameters3D.create(
		Vector3(point.x, 120.0, point.z), Vector3(point.x, -30.0, point.z), Calques.OBSTACLES)
	var sol := Vector3.INF
	var exclus: Array[RID] = []
	for essai in 20:
		rayon.exclude = exclus
		var touche := espace.intersect_ray(rayon)
		if touche.is_empty():
			return null
		if _scene.get_node("Terrain").is_ancestor_of(touche["collider"]):
			sol = touche["position"]
			break
		exclus.append(touche["rid"])
	if sol == Vector3.INF:
		return null
	var corps := PhysicsShapeQueryParameters3D.new()
	corps.shape = CapsuleShape3D.new()
	corps.shape.radius = 0.4
	corps.shape.height = 1.7
	corps.transform.origin = sol + Vector3.UP * 1.15  # la pente passe dessous
	corps.collision_mask = Calques.OBSTACLES
	return sol if espace.intersect_shape(corps, 1).is_empty() else null


static func _a_plat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


static func _longueur(route: PackedVector3Array) -> float:
	var total := 0.0
	for i in range(1, route.size()):
		total += route[i - 1].distance_to(route[i])
	return total


func _courir() -> void:
	var en_cours: Array[Dictionary] = []
	var suivant := 0
	while suivant < _trajets.size() or not en_cours.is_empty():
		while en_cours.size() < A_LA_FOIS and suivant < _trajets.size():
			en_cours.append(_partir(suivant))
			suivant += 1
		await physics_frame
		for course: Dictionary in en_cours.duplicate():
			var suivi: Suivi = course["suivi"]
			suivi.image()
			if suivi.arrive or suivi.temps > course["trajet"]["longueur"] / course["vitesse"] * 2.0 + 4.0:
				course["fin"] = suivi.ennemi.global_position
				suivi.ennemi.queue_free()
				suivi.but.queue_free()
				en_cours.erase(course)
				_finis.append(course)


func _partir(numero: int) -> Dictionary:
	var trajet: Dictionary = _trajets[numero]
	var but := Node3D.new()
	but.position = trajet["but"]
	_scene.add_child(but)
	var ennemi: CharacterBody3D = load("res://scenes/ennemi.tscn").instantiate()
	ennemi.position = trajet["depart"] + Vector3.UP * 0.05
	_scene.add_child(ennemi)
	ennemi.reapparition = 0.0
	ennemi.distance_abandon = 0.0
	ennemi._joueur = but
	ennemi._changer_etat(ennemi.Etat.POURSUITE)
	return {"trajet": trajet, "vitesse": ennemi.vitesse, "parti": float(Engine.get_physics_frames()) / Suivi.PAR_SECONDE,
		"suivi": Suivi.new(ennemi, but, "%s#%d" % [ennemi.id_pnj, numero + 1])}


func _rendre_compte(fichier: String, secondes: float) -> void:
	var blocages: Array[Dictionary] = []
	var rates: Array[Dictionary] = []
	var demi_tours := 0
	var retard := 0.0
	var lignes := PackedStringArray(["[PARTIE] [00:00.000] [INFO] [carte] ouverte : essai, balayage"])
	for course in _finis:
		var suivi: Suivi = course["suivi"]
		blocages.append_array(suivi.blocages)
		demi_tours += suivi.demi_tours
		if suivi.arrive:
			retard += suivi.temps - course["trajet"]["longueur"] / course["vitesse"]
		else:
			rates.append(course)
		for b in suivi.blocages:
			lignes.append_array(_comme_en_partie(suivi, b, course["parti"]))
	var endroits := _regrouper(blocages)
	for course in rates:
		print("  pas arrivé : de %s vers %s, resté en %s" % [_lieu(course["trajet"]["depart"]),
			_lieu(course["trajet"]["but"]), _lieu(course["fin"])])
	for but in _sans_chemin:
		print("  aucun chemin ne mène en %s" % _lieu(but))
	print("%d trajets en %.0f s : %d pas arrivés, %d blocages (%.0f s) à %d endroits, %d demi-tours, retard moyen %.2f s" % [
		_finis.size(), secondes, rates.size(), blocages.size(),
		blocages.reduce(func(t: float, b: Dictionary) -> float: return t + b["duree"], 0.0),
		endroits.size(), demi_tours, retard / maxi(_finis.size() - rates.size(), 1)])
	for i in mini(endroits.size(), 40):
		var e: Dictionary = endroits[i]
		print("%3d. %s : %d blocages, %.1f s, contre %s" % [i + 1, _lieu(e["ou"]), e["fois"], e["duree"],
			" / ".join(e["contre"].keys())])
	if fichier != "":
		FileAccess.open(fichier, FileAccess.WRITE).store_string("\n".join(lignes) + "\n")


static func _comme_en_partie(suivi: Suivi, b: Dictionary, parti: float) -> PackedStringArray:
	return PackedStringArray([
		"[PARTIE] [%s] [INFO] [ennemi] coincé : %s en %s, voulait aller en %s, joueur en %s, contre %s" % [
			_horloge(parti + b["debut"] + 1.0), suivi.nom, _lieu(b["ou"]), _lieu(b["but"]), _lieu(b["but"]), b["contre"]],
		"[PARTIE] [%s] [INFO] [ennemi] dégagé : %s en %s, après %.1f s, tout seul" % [
			_horloge(parti + b["debut"] + b["duree"]), suivi.nom, _lieu(b["fin"]), b["duree"]]])


static func _horloge(secondes: float) -> String:
	return "%02d:%06.3f" % [int(secondes) / 60, fmod(secondes, 60.0)]


static func _lieu(point: Vector3) -> String:
	var p := point.snappedf(0.1) + Vector3.ZERO  # jamais « -0.0 »
	return "(%.1f, %.1f, %.1f)" % [p.x, p.y, p.z]


## Les blocages d'une même case ensemble, le pire endroit d'abord.
static func _regrouper(blocages: Array[Dictionary]) -> Array:
	var cases := {}
	for b in blocages:
		var case := Vector2i(floori(b["ou"].x / CASE), floori(b["ou"].z / CASE))
		var e: Dictionary = cases.get_or_add(case, {"ou": b["ou"], "fois": 0, "duree": 0.0, "contre": {}})
		e["fois"] += 1
		e["duree"] += b["duree"]
		e["contre"][b["contre"]] = true
	var endroits := cases.values()
	endroits.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["duree"] > b["duree"])
	return endroits
