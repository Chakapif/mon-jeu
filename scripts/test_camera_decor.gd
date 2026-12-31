extends SceneTree
## =============================================================================
## test_camera_decor.gd — Rien du décor ne cache le héros (fondu_arbres.gd)
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_camera_decor.gd [-- --seulement=eglise]
## La caméra tourne autour du héros, à plusieurs places de chaque lieu : sa silhouette reste
## visible à 90 % au moins. On le mesure par des rayons, de la caméra vers des points de son
## corps, contre une copie en collisions du décor du lieu (calque à part, que rien d'autre ne
## voit) : ce que la trame a effacé à cette distance ne compte pas. Avant (effacement coupé)
## et après, pour comparer. Les collisions du lieu ne changent pas. Code 1 si échec.

const Cartes := preload("res://scripts/cartes.gd")
const Calques := preload("res://scripts/calques.gd")
const Lieu := preload("res://scripts/lieux/lieu_vivant.gd")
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
var _corps := {}  # corps d'essai -> le dessin qu'il copie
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
	root.get_node("Sauvegarde").actif = false
	root.get_node("Debug").ligne_notee.connect(func(texte: String) -> void: _lignes.append(texte))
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
	await _eglise()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


# --- La mesure -------------------------------------------------------------------------

## Le décor de [param lieu] en collisions d'essai, dessin par dessin.
func _copier_le_decor(lieu: Node3D) -> void:
	for maillage: MeshInstance3D in lieu.find_children("*", "MeshInstance3D", true, false):
		if maillage.mesh == null or not maillage.is_visible_in_tree():
			continue
		var forme := maillage.mesh.create_trimesh_shape()
		if forme == null:
			continue
		var corps := StaticBody3D.new()
		corps.collision_layer = CALQUE_ESSAI
		corps.collision_mask = 0
		var piece := CollisionShape3D.new()
		piece.shape = forme
		corps.add_child(piece)
		current_scene.add_child(corps)
		corps.global_transform = maillage.global_transform
		_corps[corps] = maillage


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
				passe *= 1.0 - _opacite(_corps.get(touche["collider"]), oeil.distance_to(touche["position"]))
				exclus.append(touche["rid"])
			total += passe
			points += 1
	return total / points


## Ce qui reste d'un dessin à cette distance de la caméra : 1 entier, 0 effacé (la trame).
func _opacite(maillage: Variant, distance: float) -> float:
	if maillage == null or not is_instance_valid(maillage) or not _fondu.genants.has(maillage):
		return 1.0
	var b: Vector2 = Fondu.bornes(_fondu.genants[maillage]["surfaces"][0][2])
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
	var avant_calques := _calques(lieu)
	_copier_le_decor(lieu)
	var f: Dictionary = lieu.fiche["nef"]
	var long: float = f["longueur_m"]
	var large: float = f["largeur_m"]
	var places := {"au milieu de la nef": Vector3(0.0, 0.1, 0.0),
		"dos au mur du fond, dans un coin": Vector3(-long / 2.0 + 1.0, 0.1, -large / 2.0 + 0.8),
		"près de la porte, entre les poteaux": Vector3(0.0, 0.1, large / 2.0 - 1.5),
		"au bout de droite, sous les poutres": Vector3(long / 2.0 - 1.5, 0.1, 1.0)}
	for nom: String in places:
		var ou: Vector3 = lieu.nef.to_global(places[nom])
		_couper(true)
		var sans: Vector2 = await _faire_le_tour(ou)
		_couper(false)
		var avec: Vector2 = await _faire_le_tour(ou)
		_verifier(avec.x >= VU, "église, %s : silhouette vue à %d %% au moins, %d %% en moyenne (avant : %d %% au pire, %d %% en moyenne)" % [
			nom, roundi(avec.x * 100.0), roundi(avec.y * 100.0), roundi(sans.x * 100.0), roundi(sans.y * 100.0)])
	_verifier(_calques(lieu) == avant_calques, "aucune collision de l'église n'a changé")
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


func _calques(lieu: Node3D) -> Array:
	return lieu.find_children("*", "CollisionObject3D", true, false).map(
		func(c: CollisionObject3D) -> Array: return [c.name, c.collision_layer, c.collision_mask])
