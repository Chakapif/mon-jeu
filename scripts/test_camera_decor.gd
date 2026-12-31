extends SceneTree
## =============================================================================
## test_camera_decor.gd — Rien du décor ne cache le héros (fondu_arbres.gd)
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_camera_decor.gd [-- --seulement=eglise,tour]
## Lieux : la maison (bâtie à part), puis sur la carte d'essai l'église, la tour et son escalier,
## l'escalier du phare, la crypte du tumulus, le marché, la forêt.
## La caméra tourne autour du héros, à plusieurs places de chaque lieu : sa silhouette reste
## visible à 90 % au moins. On le mesure par des rayons, de la caméra vers des points de son
## corps, contre une copie en collisions du décor du lieu (calque à part, que rien d'autre ne
## voit) : ce que la trame a effacé à cette distance ne compte pas. Avant (effacement coupé)
## et après, pour comparer. Les collisions du lieu ne changent pas. Code 1 si échec.

const Cartes := preload("res://scripts/cartes.gd")
const Calques := preload("res://scripts/calques.gd")
const Lieu := preload("res://scripts/lieux/lieu_vivant.gd")
const Maison := preload("res://scripts/maison.gd")
const Plan := preload("res://scripts/plan_maison.gd")
const Arbres := preload("res://scripts/arbres.gd")
const LIEUX := ["maison", "eglise", "tour", "phare", "crypte", "marche", "foret"]
const Fondu := preload("res://scripts/fondu_arbres.gd")
const VU := 0.9
const CALQUE_ESSAI := 1 << 19
const CAPS := [0.0, 0.8, 1.6, 2.4, 3.2, 4.0, 4.8, 5.6]
const PENTES := [-20.0, 10.0, -50.0]

var _joueur: CharacterBody3D
var _rig: Node3D
var _fondu: Node
var _camera: Camera3D
var _echecs := 0
var _corps := {}  # corps d'essai -> [le dessin qu'il copie, ou null ; sa matière]
var _lignes: Array[String] = []


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print("[OK]    " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _images(nombre: int) -> void:
	for i in nombre:
		await physics_frame


func _lancer() -> void:
	var lieux: Array = LIEUX
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--seulement="):
			lieux = Array(argument.get_slice("=", 1).split(","))
	root.get_node("Sauvegarde").actif = false
	root.get_node("Debug").ligne_notee.connect(func(texte: String) -> void: _lignes.append(texte))
	if "maison" in lieux:
		await _maison()
	Catalogue.choisir_reglages(Cartes.CARTES["essai"]["reglages"])
	Catalogue.forcer_systeme("meteorites", false)
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	await _images(60)
	_joueur = current_scene.get_node("Player")
	_rig = _joueur.camera_rig
	_fondu = _joueur.get_node("FonduArbres")
	_camera = _rig.get_node("PitchPivot/SpringArm3D/Camera3D")
	root.get_node("Joueur").personnage.immortel = true
	for groupe in ["postes_ennemis", "vagues"]:
		for noeud in get_nodes_in_group(groupe):
			noeud.set_physics_process(false)
	for lieu: String in lieux:
		if lieu != "maison":
			await call("_" + lieu)
	_bilan()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


# --- La mesure -------------------------------------------------------------------------

## Le décor de [param lieu] en collisions d'essai, dessin par dessin.
func _copier_le_decor(lieu: Node3D) -> void:
	for maillage: MeshInstance3D in lieu.find_children("*", "MeshInstance3D", true, false):
		if maillage.mesh == null or not maillage.is_visible_in_tree() or _d_un_personnage(maillage):
			continue
		var forme := maillage.mesh.create_trimesh_shape()
		if forme == null:
			continue
		var corps := StaticBody3D.new()
		corps.collision_layer = CALQUE_ESSAI
		corps.collision_mask = 0
		var piece := CollisionShape3D.new()
		piece.shape = forme
		piece.set_meta(&"une_face", true)
		corps.add_child(piece)
		current_scene.add_child(corps)
		corps.global_transform = maillage.global_transform
		_corps[corps] = [maillage, null]


## Les arbres d'un paquet, ceux à moins de [param rayon] m de [param centre].
func _copier_les_arbres(centre: Vector3, rayon: float) -> void:
	for paquet: MultiMeshInstance3D in current_scene.find_children("*", "MultiMeshInstance3D", true, false):
		var lot := paquet.multimesh
		# Les ombres seules ne se voient pas ; un niveau de détail, seulement dans sa distance.
		# L'herbe : chaque touffe a sa vraie place dans son shader, et la vue passe au travers.
		if lot == null or lot.mesh == null or not paquet.is_visible_in_tree() or lot.buffer.is_empty() \
				or paquet.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY \
				or paquet.is_in_group(&"pas_un_obstacle"):
			continue
		var forme := lot.mesh.create_trimesh_shape()
		var matiere: Material = paquet.material_override if paquet.material_override != null else lot.mesh.surface_get_material(0)
		for surface in lot.mesh.get_surface_count():  # celle qui s'efface, s'il y en a une
			if lot.mesh.surface_get_material(surface) in _fondu.materiaux:
				matiere = lot.mesh.surface_get_material(surface)
		var tampon := lot.buffer
		# Seuls les premiers se dessinent : nature.gd range les arbres d'un paquet à l'autre.
		var nombre := lot.instance_count if lot.visible_instance_count < 0 else mini(lot.visible_instance_count, lot.instance_count)
		for i in nombre:
			# Par le tampon : en --headless, get_instance_transform() ne rend rien (arbres.gd).
			var place := paquet.global_transform * Arbres.lire_dans(tampon, lot.instance_count, i)
			if place.origin.distance_to(centre) > rayon:
				continue
			var loin := place.origin.distance_to(centre)
			if paquet.visibility_range_end > 0.0 and (loin > paquet.visibility_range_end or loin < paquet.visibility_range_begin):
				continue
			var corps := StaticBody3D.new()
			corps.collision_layer = CALQUE_ESSAI
			corps.collision_mask = 0
			var piece := CollisionShape3D.new()
			piece.shape = forme
			piece.set_meta(&"une_face", true)  # une mesure, pas un mur : maillages_pleins.gd la laisse
			corps.add_child(piece)
			current_scene.add_child(corps)
			corps.global_transform = place
			_corps[corps] = [paquet, matiere, paquet.name]


# Les personnages (les Veillés assis, un marchand) ne sont pas du décor : ils restent.
func _d_un_personnage(noeud: Node) -> bool:
	while noeud != null:
		if noeud is CharacterBody3D or noeud is RigidBody3D:
			return true
		noeud = noeud.get_parent()
	return false


func _oublier_les_copies() -> void:
	for corps: Node in _corps:
		corps.queue_free()
	_corps.clear()


## Part de la silhouette qu'on voit, de 0 à 1 : des rayons vers 18 points de son corps.
func _silhouette() -> float:
	var boite := AABB()
	var premier := true
	for piece: MeshInstance3D in _joueur.get_node("Knight").find_children("*", "MeshInstance3D", true, false):
		if piece.is_visible_in_tree():
			var sienne := piece.global_transform * piece.get_aabb()
			boite = sienne if premier else boite.merge(sienne)
			premier = false
	var oeil := _camera.global_position
	var droite := _camera.global_basis.x
	var espace := _joueur.get_world_3d().direct_space_state
	var total := 0.0
	var points := 0
	for cote: float in [-0.25, 0.0, 0.25]:
		for i in 6:
			var point := boite.get_center() + droite * cote * boite.size.x + Vector3.UP * boite.size.y * (i / 5.0 - 0.5) * 0.8
			var passe := 1.0
			var exclus: Array[RID] = []
			for coup in 8:
				var rayon := PhysicsRayQueryParameters3D.create(oeil, point, CALQUE_ESSAI, exclus)
				var touche := espace.intersect_ray(rayon)
				if touche.is_empty():
					break
				var copie: Array = _corps.get(touche["collider"], [null, null])
				var opaque := _opacite(copie, oeil.distance_to(touche["position"]))
				if opaque > 0.5:
					var qui: String = copie[0].name if copie[0] != null and is_instance_valid(copie[0]) else str(copie[2]) if copie.size() > 2 else "?"
					_cachent[qui] = _cachent.get(qui, 0) + 1
				passe *= 1.0 - opaque
				exclus.append(touche["rid"])
			total += passe
			points += 1
	return total / points


## Ce qui reste d'un dessin à cette distance de la caméra : 1 entier, 0 effacé (la trame).
## Un dessin qui gêne : la copie qu'il a prise ; un arbre : sa matière, qui s'efface déjà.
func _opacite(copie: Array, distance: float) -> float:
	var matiere: Material = copie[1]
	var maillage: Variant = copie[0]
	if maillage != null and is_instance_valid(maillage):
		if _fondu.genants.has(maillage):
			matiere = _fondu.genants[maillage]["surfaces"][0][2]
		elif maillage is MeshInstance3D and maillage.get_active_material(0) in _fondu.materiaux:
			matiere = maillage.get_active_material(0)
	if matiere == null or not (matiere in _fondu.materiaux or _fondu.genants.values().any(
			func(lui: Dictionary) -> bool: return lui["surfaces"].any(func(s: Array) -> bool: return s[2] == matiere))):
		return 1.0
	var b: Vector2 = Fondu.bornes(matiere)
	if b.y <= b.x:
		return 1.0 if distance >= b.x else 0.0
	return clampf((distance - b.x) / (b.y - b.x), 0.0, 1.0)


## La caméra fait le tour du héros posé là : la pire et la moyenne des silhouettes.
func _faire_le_tour(ou: Vector3) -> Vector2:
	_joueur.velocity = Vector3.ZERO
	_joueur.global_position = ou
	_joueur.reset_physics_interpolation()
	await _images(20)
	var pire := 1.0
	var somme := 0.0
	var fois := 0
	for pente: float in PENTES:
		for cap: float in CAPS:
			_rig.rotation.y = cap
			_rig.pitch_pivot.rotation.x = deg_to_rad(pente)
			await _images(24)  # le bras se pose, l'effacement se fait (un quart de seconde)
			var vu := _silhouette()
			pire = minf(pire, vu)
			somme += vu
			fois += 1
	return Vector2(pire, somme / fois)


func _couper(coupe: bool) -> void:
	_fondu.set_process(not coupe)
	if coupe:
		for maillage in _fondu.genants.keys():
			_fondu._rendre(maillage)


# --- Les lieux --------------------------------------------------------------------------

var _bilans: Array[String] = []
var _cachent := {}  # ce qui a caché un point de sa silhouette -> combien de fois


## Le tour de la caméra à chaque place, avant et après ; les copies en collisions de [param decor].
func _essayer(nom: String, decor: Array, places: Dictionary) -> void:
	var avant_calques := []
	for racine: Node3D in decor:
		avant_calques.append(_calques(racine))
		_copier_le_decor(racine)
	for place: String in places:
		var ou: Vector3 = places[place]
		if not root.get_node("Sauvegarde").position_valide(_joueur, ou + Vector3.UP * 0.05):
			_verifier(false, "%s, %s : le héros n'y tient pas debout, %s" % [nom, place, ou])
			continue
		# nature.gd range chaque arbre dans le paquet de sa distance à la caméra : d'abord y aller.
		_joueur.velocity = Vector3.ZERO
		_joueur.global_position = ou
		_joueur.reset_physics_interpolation()
		await _images(60)
		_copier_les_arbres(ou, 14.0)
		_couper(true)
		var sans: Vector2 = await _faire_le_tour(ou)
		_couper(false)
		_cachent.clear()
		var avec: Vector2 = await _faire_le_tour(ou)
		_verifier(avec.x >= VU, "%s, %s : silhouette vue à %d %% au moins, %d %% en moyenne (avant : %d %% au pire, %d %% en moyenne)%s" % [
			nom, place, roundi(avec.x * 100.0), roundi(avec.y * 100.0), roundi(sans.x * 100.0), roundi(sans.y * 100.0),
			"" if _cachent.is_empty() else " ; la cachent encore : %s" % [_cachent]])
		_bilans.append("%s, %s : %d %% -> %d %%" % [nom, place, roundi(sans.x * 100.0), roundi(avec.x * 100.0)])
	var apres := decor.map(_calques)
	_verifier(_memes_calques(avant_calques, apres), "%s : aucune collision n'a changé" % nom)
	_oublier_les_copies()


## Posé sur ce qu'il y a sous [param ou] (le terrain, un plancher), 0,1 m au-dessus.
func _au_sol(ou: Vector3) -> Vector3:
	var rayon := PhysicsRayQueryParameters3D.create(ou + Vector3.UP * 0.8, ou + Vector3.DOWN * 30.0, 1, [_joueur.get_rid()])
	return _joueur.get_world_3d().direct_space_state.intersect_ray(rayon).get("position", ou) + Vector3.UP * 0.1


## Une place où il tient debout, à [param loin] m de [param centre], de quatre côtés au choix.
func _debout_pres_de(centre: Vector3, loin: float) -> Vector3:
	for d in 8:
		var ou := _au_sol(centre + Vector3(sin(d * TAU / 8.0), 0.0, cos(d * TAU / 8.0)) * loin)
		if root.get_node("Sauvegarde").position_valide(_joueur, ou + Vector3.UP * 0.05):
			return ou
	return _au_sol(centre + Vector3(loin, 0.0, 0.0))


func _maison() -> void:
	print("-- la maison --")
	var monde := Node3D.new()
	root.add_child(monde)
	current_scene = monde
	var sol := StaticBody3D.new()
	var forme := CollisionShape3D.new()
	forme.shape = BoxShape3D.new()
	forme.shape.size = Vector3(200.0, 1.0, 200.0)
	sol.add_child(forme)
	sol.position.y = -0.5
	monde.add_child(sol)
	_joueur = load("res://scenes/player.tscn").instantiate()
	monde.add_child(_joueur)
	_rig = _joueur.camera_rig
	_fondu = _joueur.get_node("FonduArbres")
	_camera = _rig.get_node("PitchPivot/SpringArm3D/Camera3D")
	await _images(30)
	var maison: Node3D = Maison.new()
	var o := Vector2i(10, 10)
	for case: Vector2i in [o, o + Vector2i.RIGHT, o + Vector2i.DOWN, o + Vector2i.ONE]:
		maison.plan.pieces[Plan.sol(case)] = {"piece": "sol", "tour": 0, "y": 0.4, "bas": 0.0}
		maison.plan.pieces[Plan.toit(case)] = {"piece": "toit", "tour": 0}
	for case: Vector2i in [o, o + Vector2i.RIGHT, o + Vector2i.DOWN, o + Vector2i.ONE]:
		for cote: Vector2i in Plan.VOISINES:
			if not maison.plan.a_un_sol(case + cote):
				var bord := Plan.bord(case, cote)
				maison.plan.pieces[bord] = {"piece": "mur", "tour": maison.plan.dehors(bord)}
	monde.add_child(maison)
	maison.set_process(false)
	await _images(10)
	var milieu := (Plan.centre(Plan.sol(o)) + Plan.centre(Plan.sol(o + Vector2i.ONE))) / 2.0 + Vector3.UP * 0.42
	await _essayer("la maison", [maison], {"au milieu": milieu, "dans un coin": milieu + Vector3(-1.9, 0.0, -1.9),
		"contre un mur": milieu + Vector3(1.9, 0.0, 0.0)})
	monde.free()


func _eglise() -> void:
	print("-- l'église noire --")
	var lieu: Node3D = Lieu.trouver(self, "eglise_noire")
	_verifier(lieu != null, "l'église est sur la carte d'essai")
	if lieu == null:
		return
	for i in 300:
		if lieu._pret:
			break
		await physics_frame
	var f: Dictionary = lieu.fiche["nef"]
	var long: float = f["longueur_m"]
	var large: float = f["largeur_m"]
	var places := {"au milieu de la nef": Vector3(0.0, 0.1, 0.0),
		"dos au mur du fond, dans un coin": Vector3(-long / 2.0 + 1.0, 0.1, -large / 2.0 + 0.8),
		"près de la porte, entre les poteaux": Vector3(0.0, 0.1, large / 2.0 - 1.5),
		"au bout de droite, sous les poutres": Vector3(long / 2.0 - 1.5, 0.1, 1.0)}
	for nom: String in places:
		places[nom] = lieu.nef.to_global(places[nom])
	await _essayer("église", [lieu], places)
	var notees := _lignes.filter(func(l: String) -> bool: return "s'efface, entre elle et le héros" in l)
	_verifier(not notees.is_empty() and notees.size() < 200, "au journal : %d lignes, la première : %s" % [
		notees.size(), notees[0] if not notees.is_empty() else "aucune"])
	var debut := Time.get_ticks_usec()
	for i in 200:
		_fondu._effacer_le_decor(1.0 / 60.0)
	print("        coût de la recherche : %.0f µs par image" % ((Time.get_ticks_usec() - debut) / 200.0))
	_couper(true)
	_verifier(_fondu.genants.is_empty(), "coupé, tout est revenu comme avant")
	_couper(false)


func _tour() -> void:
	print("-- la tour de guet --")
	var tour: Node3D = current_scene.get_node_or_null("Chateau/Tour_Guet")
	_verifier(tour != null, "la tour est sur la carte d'essai")
	if tour == null:
		return
	var escalier: Node3D = tour.get_node("TourOuverte/Salle/Escalier")
	var axe := Vector2(0, -4.03)
	var places := {}
	for angle: float in [30.0, 210.0]:
		places["salle ronde, à %d°" % angle] = tour.global_transform * Vector3(sin(deg_to_rad(angle)) * 2.4 + axe.x, 0.95, cos(deg_to_rad(angle)) * 2.4 + axe.y)
	for angle in range(60, int(escalier.angle_total) - 40, 220):
		places["escalier, à %d°" % angle] = escalier.global_transform * escalier.point(angle, 2.4) + Vector3.UP * 0.1
	await _essayer("la tour", [tour], places)


func _phare() -> void:
	print("-- le phare --")
	var acte: Node = current_scene.get_node_or_null("LieuxActe1b")
	var phare: Node3D = acte.phare if acte != null else null
	_verifier(phare != null, "le phare est sur la carte d'essai")
	if phare == null:
		return
	var r := float(phare.reglages["tour"]["rayon_m"])
	var a := -0.4
	await _essayer("le phare", [phare], {"au milieu": phare.to_global(Vector3(0.0, 0.2, 0.0)),
		"au pied de l'escalier": phare.to_global(Vector3(cos(a) * (r - 1.9), 0.2, sin(a) * (r - 1.9)))})


func _crypte() -> void:
	print("-- la crypte du tumulus --")
	var lieu: Node3D = Lieu.trouver(self, "tumulus")
	_verifier(lieu != null, "le tumulus est sur la carte d'essai")
	if lieu == null:
		return
	for i in 300:
		if lieu._pret:
			break
		await physics_frame
	var salle := float(lieu.fiche["butte"]["salle_m"])
	await _essayer("la crypte", [lieu], {"au milieu": lieu.to_global(Vector3(0.0, 0.1, 1.0)),
		"contre la paroi": lieu.to_global(Vector3(salle - 1.2, 0.1, 0.0))})


func _marche() -> void:
	print("-- le marché --")
	var marche: Node3D = current_scene.get_node_or_null("Essais/Marche")
	_verifier(marche != null, "le marché est sur la carte d'essai")
	if marche == null:
		return
	var places := {}
	for etal: Node3D in marche.get_children().filter(func(n: Node) -> bool: return n.name.begins_with("Etal")):
		places["à côté de %s" % etal.name] = _debout_pres_de(etal.global_position, 2.4)
	await _essayer("le marché", [marche], places)


func _foret() -> void:
	print("-- la forêt --")
	var places := {}
	for paquet: MultiMeshInstance3D in current_scene.find_children("Arbres_*", "MultiMeshInstance3D", true, false):
		var lot := paquet.multimesh
		var vus := -1 if lot == null else lot.instance_count if lot.visible_instance_count < 0 else lot.visible_instance_count
		if vus > 40 and places.size() < 3:
			@warning_ignore("integer_division")
			var arbre := paquet.global_transform * Arbres.lire_dans(lot.buffer, lot.instance_count, vus / 2)
			places["entre les arbres de %s" % paquet.name] = _debout_pres_de(arbre.origin, 2.5)
	var rochers: Node3D = current_scene.get_node_or_null("Essais/Rochers")
	if rochers != null:
		places["contre les rochers"] = _debout_pres_de(rochers.global_position + Vector3(0.0, 0.0, 6.0), 2.5)
	_verifier(not places.is_empty(), "des arbres sur la carte d'essai")
	await _essayer("la forêt", [rochers] if rochers != null else [], places)


func _bilan() -> void:
	print("        le plus long passage de l'effacement, sur toute la partie : %d µs ; copies prêtes d'avance : %d matières" % [
		_fondu.pire_us, _fondu._pretes.size()])
	print("        avant -> après, au pire : ")
	for ligne: String in _bilans:
		print("          ", ligne)


# Les calques de chaque corps du lieu ; un lieu vivant en ajoute ou en retire de lui-même :
# seuls ceux qui sont là avant et après comptent (_memes_calques).
func _calques(lieu: Variant) -> Dictionary:
	var lus := {}
	for c: CollisionObject3D in lieu.find_children("*", "CollisionObject3D", true, false):
		lus[c] = [c.collision_layer, c.collision_mask]
	return lus


static func _memes_calques(avant: Array, apres: Array) -> bool:
	for i in avant.size():
		for c: Variant in avant[i]:
			if is_instance_valid(c) and apres[i].has(c) and apres[i][c] != avant[i][c]:
				return false
	return true
