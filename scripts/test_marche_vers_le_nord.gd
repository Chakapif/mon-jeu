extends SceneTree
## Tests headless du nouveau départ de la carte d'essai (marche_vers_le_nord.gd) :
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_marche_vers_le_nord.gd

const MarcheVersLeNord := preload("res://scripts/marche_vers_le_nord.gd")
const RetourSur := preload("res://scripts/retour_sur.gd")
const Navigation := preload("res://scripts/navigation_ennemis.gd")
const PlaceDeCombat := preload("res://scripts/place_de_combat.gd")
const LIBRE_M := 25.0  # aucun ennemi plus près du départ
const ENCEINTE := Rect2(59, -31, 62, 62)  # la cour et le haut de ses murs : s'y poser compte
const SORCIER := Vector2(-8, 118)
const PORTE := Vector3(54, 0, -10)  # juste devant la porte ouest du château
const AXE := Vector3(68, 0, -10)    # dans la cour, en face d'elle
const RECOIN := Vector3(107.9, 7.0, -7.0)  # entre une poutre du donjon et le mur : un vol y a fini
## Des façons de voler vers la cour : [jauge de vitesse où l'on redresse, regard ensuite, distance de
## la cour où l'on commence à piquer, vrai si l'on doit arriver dans la cour]. Piquer franchement coûte
## trop de hauteur, et c'est voulu : on finit devant le château, vivant.
const VOLS := {"sans piquer": [0.0, -20.0, 0.0, true], "en piquant un peu": [0.3, 8.7, 1000.0, true],
	"droit sur le donjon": [0.0, -20.0, 0.0, true],
	"en piquant franchement": [0.6, 8.7, 80.0, false]}

const PARTIE := "user://test_marche_vers_le_nord.json"  # une fausse partie, jamais la vraie
## Où l'on avait quitté le jeu, sur la carte d'avant.
const QUITTE_ICI := {"la cour du château": Vector2(90, 10), "l'ancien départ": Vector2(0, 0)}

const LIMITE_S := 420  # secondes de vraie horloge

var _etape := "l'ouverture"
var _nb := 0
var _echecs := 0
var _carte: Node
var _joueur: CharacterBody3D


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	await process_frame
	Catalogue.choisir_reglages("essai")  # avant de forcer : ouvrir la carte relit ses réglages
	Catalogue.forcer_systeme(MarcheVersLeNord.SYSTEME, false)
	await _ouvrir("res://scenes/essai.tscn")
	_verifier(_plat(_joueur.global_position).length() < 1.0 and _lieu("depart").length() < 0.1, "éteint : le départ d'avant, au milieu")
	Catalogue.forcer_systeme(MarcheVersLeNord.SYSTEME, true)
	await _ouvrir("res://scenes/essai.tscn")
	_tester_le_depart()
	await _tester_les_routes()
	_tester_les_reperes()
	await _tester_la_mort()
	await _tester_le_tremplin()
	await _tester_une_partie_commencee()
	print("\nBilan : %d / %d tests réussis" % [_nb - _echecs, _nb])
	quit(1 if _echecs > 0 else 0)


# Bloqué, il s'arrête tout seul et dit où il en était.
func _process(_delta: float) -> bool:
	if Time.get_ticks_msec() > LIMITE_S * 1000:
		print("[ECHEC] bloqué plus de %d s, pendant : %s" % [LIMITE_S, _etape])
		quit(1)
		return true
	return false


func _titre(texte: String) -> void:
	_etape = texte
	print("\n-- %s --" % texte)


func _verifier(condition: bool, intitule: String) -> void:
	_nb += 1
	if not condition:
		_echecs += 1
	print(("[OK]    " if condition else "[ECHEC] ") + intitule)


func _images(n: int) -> void:
	for i in n:
		await physics_frame


func _ouvrir(chemin: String) -> void:
	if _carte != null:
		_carte.free()
		await process_frame
	_carte = load(chemin).instantiate()
	root.add_child(_carte)
	current_scene = _carte
	_joueur = _carte.get_node("Player")
	await _images(60)


func _plat(point: Vector3) -> Vector2:
	return Vector2(point.x, point.z)


func _lieu(id: String) -> Vector2:
	for lieu: Dictionary in MarcheVersLeNord.lieux():
		if lieu["id"] == id:
			return Vector2(lieu["x"], lieu["z"])
	return Vector2.INF


func _tester_le_depart() -> void:
	_titre("Le départ")
	var ici := _joueur.global_position
	var voulu := Vector2(-20, 184)
	_verifier(_plat(ici).distance_to(voulu) < 1.0 and _joueur.is_on_floor(), "le héros est au sud, sur le sol (%s)" % ici)
	_verifier(_lieu("depart").distance_to(voulu) < 0.1 and _lieu("lac").distance_to(Vector2(58, -104)) < 0.1, "« Départ » mène là, les autres lieux n'ont pas bougé")
	var abri: Node = RetourSur.de(_carte)
	_verifier(_ennemis_pres(ici).is_empty(), "aucun ennemi à moins de %.0f m %s" % [LIBRE_M, _ennemis_pres(ici)])
	var saut: Vector3 = _carte.get_node("Essais/Tremplin").global_position
	_verifier(_ennemis_pres(saut).is_empty(), "aucun non plus autour du tremplin %s" % [_ennemis_pres(saut)])
	_verifier(abri.pourquoi_pas_sur(_joueur, ici) == "", "la place est sûre")
	for chemin: String in ["Pnjs/Maelle", "Essais/Mannequins/Mannequin1", "Essais/Mannequins/Mannequin3"]:
		var noeud: Node3D = _carte.get_node(chemin)
		var sol := _sol(noeud.global_position, noeud)
		_verifier(_plat(noeud.global_position).distance_to(voulu) < 20.0 and absf(noeud.global_position.y - sol) < 0.12,
			"%s l'accompagne, posé sur le sol (à %.2f m de lui)" % [chemin, noeud.global_position.y - sol])
	var construction := _carte.get_node("Construction")
	var refus := func(point: Vector3) -> String: return construction._refus_du_lieu(construction.Plan.sol(construction.Plan.case_de(point)))
	_verifier("départ" in refus.call(ici) and not "départ" in refus.call(Vector3.ZERO), "on ne bâtit pas sur le nouveau départ, l'ancien est libéré")


func _sol(point: Vector3, noeud: Node3D) -> float:
	var ignores: Array[RID] = [_joueur.get_rid()]
	for corps in [noeud] + noeud.find_children("*", "CollisionObject3D", true, false):
		if corps is CollisionObject3D:
			ignores.append(corps.get_rid())
	var touche := _joueur.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(
		point + Vector3.UP * 3.0, point + Vector3.DOWN * 20.0, 1, ignores))
	return touche["position"].y if not touche.is_empty() else INF


# Peintes au sol, au sec, sans arbre ni rocher, et l'on y marche d'un bout à l'autre.
func _tester_les_routes() -> void:
	_titre("Les routes")
	var nature: Node = _carte.get_node("Essais/Nature")
	var nav := Navigation.pour(_carte)
	for i in 600:
		if nav.est_prete():
			break
		await _images(10)
	var noms: Array = MarcheVersLeNord.reglages()["routes"].map(func(r: Dictionary) -> String: return r["nom"])
	var routes := MarcheVersLeNord.routes()
	for i in routes.size():
		var effacees := []
		var noyees := []
		var heurts := []
		var points := _pas_a_pas(routes[i])
		for p in points:
			if not nature.routes.deborde(p, 1.2):
				effacees.append(p)
			var sol := _sol(Vector3(p.x, 12.0, p.y), _joueur)
			if sol < PlaceDeCombat.NIVEAU_EAU + 0.1:
				noyees.append(p)
			var gene := _heurte(Vector3(p.x, sol, p.y))
			if gene != "":
				heurts.append("%s en %s" % [gene, p.round()])
		_verifier(effacees.is_empty(), "%s : peint au sol sans coupure %s" % [noms[i], effacees.slice(0, 4)])
		_verifier(noyees.is_empty(), "%s : au sec %s" % [noms[i], noyees.slice(0, 4)])
		_verifier(heurts.is_empty(), "%s : rien dessus %s" % [noms[i], heurts.slice(0, 6)])
		var de := points[0]
		var a := points[-1]
		_verifier(nav.mene_a(Vector3(de.x, _sol(Vector3(de.x, 12, de.y), _joueur), de.y), Vector3(a.x, _sol(Vector3(a.x, 12, a.y), _joueur), a.y)), "%s : on y va à pied d'un bout à l'autre" % noms[i])


func _pas_a_pas(route: PackedVector2Array) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in route.size() - 1:
		for j in ceili(route[i].distance_to(route[i + 1]) / 2.0):
			points.append(route[i].move_toward(route[i + 1], j * 2.0))
	points.append(route[-1])
	return points


# Le décor qui barre le pas à cet endroit ; "" si l'on passe.
func _heurte(pied: Vector3) -> String:
	var corps := CapsuleShape3D.new()
	corps.radius = 0.5
	corps.height = 1.6
	var demande := PhysicsShapeQueryParameters3D.new()
	demande.shape = corps
	demande.transform.origin = pied + Vector3.UP * 1.6
	demande.collision_mask = 1
	for touche in _joueur.get_world_3d().direct_space_state.intersect_shape(demande):
		if touche["collider"] is StaticBody3D and not "Terrain" in str(touche["collider"].get_path()):
			return str(_carte.get_path_to(touche["collider"]))
	return ""


func _tester_les_reperes() -> void:
	_titre("Les repères")
	var r := MarcheVersLeNord.reglages()
	var nature: Node = _carte.get_node("Essais/Nature")
	var tous := _carte.get_node("Reperes").get_children().filter(func(n: Node) -> bool: return not n is MultiMeshInstance3D)
	_verifier(tous.size() == r["reperes"].size(), "%d repères posés" % tous.size())
	var mal := []
	for repere: Node3D in tous:
		var sol := _sol_nu(repere)
		if repere.position.y > sol + 0.1 or repere.position.y < sol - 1.2 or nature.routes.deborde(_plat(repere.position), 1.5):
			mal.append("%s : %.2f m du sol" % [repere.position, repere.position.y - sol])
	_verifier(mal.is_empty(), "tous au sol, aucun sur une route %s" % [mal])
	var croises: Array = r["lieux_croises"].map(func(p: Array) -> Vector2: return Vector2(p[0], p[1])) \
		+ tous.map(func(n: Node3D) -> Vector2: return _plat(n.position))
	for i in 2:
		var vide := 0.0
		var pire := 0.0
		for p in _pas_a_pas(MarcheVersLeNord.routes()[i]):
			vide = 0.0 if croises.any(func(l: Vector2) -> bool: return l.distance_to(p) < 40.0) else vide + 2.0
			pire = maxf(pire, vide)
		_verifier(pire <= float(r["vide_max_m"]), "%s : jamais plus de %.0f m sans rien croiser" % [r["routes"][i]["nom"], pire])


# Le terrain sous un repère, sans son propre corps.
func _sol_nu(repere: Node3D) -> float:
	var ignores: Array[RID] = []
	for corps in [repere] + repere.find_children("*", "CollisionObject3D", true, false):
		if corps is CollisionObject3D:
			ignores.append(corps.get_rid())
	var touche := _joueur.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(
		repere.position + Vector3.UP * 30.0, repere.position + Vector3.DOWN * 5.0, 1, ignores))
	return touche["position"].y if not touche.is_empty() else INF


func _tester_la_mort() -> void:
	_titre("Mourir")
	_joueur.global_position = Vector3(-60, 1, 120)
	await _images(10)
	var retour := _joueur.get_node("RetourAuSpawn")
	_verifier(_plat(retour._point_de_depart()).distance_to(Vector2(-20, 184)) < 1.0, "après une mort, on repart du sud")


# Enregistrée sur la carte d'avant, rouverte sur celle-ci : le héros est là où on l'a quitté,
# pas au nouveau départ, avec ce qu'il portait.
func _tester_une_partie_commencee() -> void:
	_titre("Une partie déjà commencée")
	var auto := root.get_node("Sauvegarde")
	var donnees: Joueur = root.get_node("Joueur")
	auto.chemin = PARTIE
	for nom: String in QUITTE_ICI:
		_jeter_la_partie()
		Catalogue.forcer_systeme(MarcheVersLeNord.SYSTEME, false)
		auto._corps = null
		await _ouvrir("res://scenes/essai.tscn")
		var ici := Vector3(QUITTE_ICI[nom].x, 0.0, QUITTE_ICI[nom].y)
		ici.y = _sol(ici, _joueur) + 0.05
		donnees.inventaire.vider()
		donnees.inventaire.ajouter("buche", 7)
		_verifier(auto.sauvegarder(ici, donnees), "%s : partie enregistrée sur la carte d'avant" % nom)
		donnees.inventaire.vider()
		auto._corps = null  # la carte qui se ferme n'écrit pas par-dessus
		Catalogue.forcer_systeme(MarcheVersLeNord.SYSTEME, true)
		_carte.free()
		_carte = null
		await process_frame
		auto.demarrer()
		await _ouvrir("res://scenes/essai.tscn")
		var ecart := _plat(_joueur.global_position).distance_to(_plat(ici))
		_verifier(_lieu("depart").distance_to(Vector2(-20, 184)) < 0.1 and ecart < 1.0 and _joueur.is_on_floor(),
			"%s : rouverte au même endroit, à %.1f m, sur le sol" % [nom, ecart])
		_verifier(donnees.inventaire.compter("buche") == 7, "%s : son sac est entier" % nom)
	auto.actif = false
	_jeter_la_partie()


func _jeter_la_partie() -> void:
	for fichier in DirAccess.get_files_at("user://"):
		if fichier.begins_with(PARTIE.get_file()):
			DirAccess.remove_absolute("user://" + fichier)


func _tester_le_tremplin() -> void:
	_titre("Le tremplin")
	var tremplin: Node3D = _carte.get_node("Essais/Tremplin")
	var ici := tremplin.global_position
	var sol := _sol(ici, tremplin)
	_verifier(absf(ici.y - sol) < 0.12, "il est posé sur le sol (à %.2f m de lui)" % (ici.y - sol))
	var lieu: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://scripts/bdd/data/lieux_vivants/sorcier.json"))
	_verifier(_plat(ici).distance_to(SORCIER) > float(lieu["rayon_m"]) + 8.0,
		"il est hors du lieu du sorcier (à %.0f m, son lieu fait %.0f m)" % [_plat(ici).distance_to(SORCIER), lieu["rayon_m"]])
	for nom in ["Ennemis", "BulleEnnemis"]:
		var noeud := _carte.get_node_or_null(nom)
		if noeud != null:
			noeud.process_mode = Node.PROCESS_MODE_DISABLED
	var heros: Personnage = root.get_node("Joueur").personnage
	var nav := Navigation.pour(_carte)
	for i in 600:
		if nav.est_prete():
			break
		await _images(10)
	for nom: String in VOLS:
		heros.restaurer_tout()
		var haut := await _planer(tremplin, Vector3(108, 0, -7) if "donjon" in nom else Vector3(90, 0, -2), VOLS[nom])
		await _images(60)
		var pose := _joueur.global_position
		_verifier(heros.est_vivant() and _joueur.is_on_floor() and _sol(pose, _joueur) > PlaceDeCombat.NIVEAU_EAU,
			"%s : se pose vivant, sur la terre ferme (monté à %.0f m, posé en %s, %d de vie)" % [nom, haut, pose.snappedf(0.1), heros.obtenir_pv()])
		if VOLS[nom][3]:
			var bloque := await _sortir_a_pied(nav)
			_verifier(bloque == "", "%s : de là, on marche jusqu'à la porte du château %s" % [nom, bloque])
			_verifier(haut > 30.0 and ENCEINTE.has_point(_plat(pose)), "%s : arrive dans l'enceinte du château, murs compris (%s)" % [nom, pose.snappedf(0.1)])
	await _tester_le_recoin(nav)


# Les ennemis trop près, debout ou à leur poste : qui, et à combien de mètres.
func _ennemis_pres(point: Vector3) -> Array:
	var tous := []
	for ennemi: Node in get_nodes_in_group("ennemis"):
		if ennemi is Node3D and ennemi.has_method("est_vivant") and ennemi.est_vivant() and not "Mannequin" in String(ennemi.name) \
				and not (ennemi.has_method("est_neutre") and ennemi.est_neutre()) and ennemi.global_position.distance_to(point) < LIBRE_M:
			tous.append("%s à %.0f m" % [ennemi.name, ennemi.global_position.distance_to(point)])
	for postes: Node in get_nodes_in_group("postes_ennemis"):
		for poste: Dictionary in postes.obtenir_postes():
			if poste["position"].distance_to(point) < LIBRE_M:
				tous.append("un poste à %.0f m" % poste["position"].distance_to(point))
	return tous


# Perché là où un vol a fini, il doit pouvoir repartir à pied.
func _tester_le_recoin(nav: Node) -> void:
	_joueur.get_node("VolPlane").arreter()
	_joueur.velocity = Vector3.ZERO
	_joueur.global_position = RECOIN
	await _images(40)
	var ici := _joueur.global_position
	var bloque := await _sortir_a_pied(nav)
	_verifier(bloque == "", "posé dans le recoin du donjon, en %s : on en repart à pied %s" % [ici.snappedf(0.1), bloque])


# Descend dans la cour s'il s'est posé en hauteur, puis sort par la porte ouest, à pied, sans
# planer ni sauter. "" s'il y arrive, sinon où il est resté.
func _sortir_a_pied(nav: Node) -> String:
	var perche := _joueur.global_position
	for i in 16:
		if _joueur.global_position.y < 1.0:
			break
		_joueur.global_position = perche
		_joueur.velocity = Vector3.ZERO
		await _marcher(perche + Vector3.BACK.rotated(Vector3.UP, TAU * i / 16.0) * 30.0, 180)
	if _joueur.global_position.y > 1.0:
		return "(resté perché en %s)" % perche.snappedf(0.1)
	for i in 6:  # le chemin est refait d'où il est, comme un joueur qui se corrige
		for point: Vector3 in nav.chemin(_joueur.global_position, AXE):
			await _marcher(point, 240)
		await _marcher(PORTE, 240)
		if _plat(_joueur.global_position).distance_to(_plat(PORTE)) < 3.0:
			return ""
	return "(arrêté en %s, posé en %s)" % [_joueur.global_position.snappedf(0.1), perche.snappedf(0.1)]


# Marche droit vers un point, au plus [param images] images de physique.
func _marcher(vers: Vector3, images: int) -> void:
	Input.action_press("avancer")
	for i in images:
		var reste := vers - _joueur.global_position
		if _plat(reste).length() < 0.6:
			break
		_joueur.cap = atan2(reste.x, reste.z)
		await physics_frame
	Input.action_release("avancer")
	await _images(5)


# Saute du tremplin et plane vers le but jusqu'à se poser. Renvoie la hauteur gagnée.
func _planer(tremplin: Node3D, but: Vector3, facon: Array) -> float:
	var vol := _joueur.get_node("VolPlane")
	vol.arreter()
	_joueur.velocity = Vector3.ZERO
	_joueur.global_position = tremplin.global_position + Vector3(0, 0.2, 6)
	await _images(5)
	_joueur.global_position = tremplin.global_position + Vector3.UP * 0.2
	for i in 30:
		await physics_frame
		if vol.actif():
			break
	var haut := _joueur.global_position.y
	var bas := haut
	var releve := false
	# Sans « avancer » : depuis le pilotage au regard, aller plus vite coûte de la hauteur (vol.json, vif).
	for i in 1500:
		if not vol.actif():
			break
		var vers := but - _joueur.global_position
		if _plat(vers).length() > 3.0:
			_joueur.cap = atan2(vers.x, vers.z)
		releve = vol.jauge() > 0.0 if releve else vol.jauge() >= facon[0]
		_joueur.camera_rig.pitch_pivot.rotation.x = deg_to_rad(facon[1] if releve else (-55.0 if _plat(vers).length() < facon[2] else -20.0))
		haut = maxf(haut, _joueur.global_position.y)
		await physics_frame
	return haut - bas
