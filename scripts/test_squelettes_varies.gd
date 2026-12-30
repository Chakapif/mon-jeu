extends SceneTree
## =============================================================================
## test_squelettes_varies.gd — Variantes armées, tirs, placement et bulle
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_squelettes_varies.gd

const Bulle := preload("res://scripts/bulle_monde.gd")
const Calques := preload("res://scripts/calques.gd")
## Terrain plat et dégagé : le passage entre le départ et la porte.
const ICI := Vector3(24.0, 0.05, -4.0)
const AXE := Vector3(0.986, 0.0, -0.164)  # du départ vers la porte
const CHATEAU := Rect2(51.0, -39.0, 78.0, 78.0)

var _scene: Node3D
var _joueur: CharacterBody3D
var _combat: Node
var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Tests des squelettes variés ===")
	var variantes := Catalogue.filtrer_pnjs(func(p): return p["famille"] == "squelette" and not p["essai"])
	_verifier(variantes.size() >= 5, "%d variantes de la famille « squelette »" % variantes.size())
	await _charger(false)
	for v in variantes:
		await _tester_variante(v["id"])
	await _tester_tirs()
	await _tester_dos_tourne()
	await _charger(true)
	_tester_placement()
	await _tester_bulle()
	await _tester_grande_carte()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _verifier(ok: bool, texte: String) -> void:
	print("[OK] " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _images(nombre: int) -> void:
	for i in nombre:
		await physics_frame


## Sans « avec_ennemis », la scène est vidée : chaque test pose les siens.
func _charger(avec_ennemis: bool) -> void:
	if _scene != null:
		_scene.free()
	root.get_node("Joueur").personnage.restaurer_tout()
	_scene = load("res://scenes/main.tscn").instantiate()
	if not avec_ennemis:
		_scene.get_node("BulleEnnemis").free()
		for e in _scene.get_node("Ennemis").get_children():
			e.free()
	root.add_child(_scene)
	_joueur = _scene.get_node("Player")
	_combat = _joueur.get_node("CombatJoueur")
	await _images(10)


func _poser(id: String, position: Vector3) -> Node3D:
	var e: Node3D = load("res://scenes/ennemi.tscn").instantiate()
	e.id_pnj = id
	e.position = position
	_scene.get_node("Ennemis").add_child(e)
	e.reapparition = 0.0
	return e


func _placer_joueur(position: Vector3) -> void:
	get_root().get_tree().call_group("projectiles_ennemis", "queue_free")
	_joueur.global_position = position
	_joueur.velocity = Vector3.ZERO
	_combat.stats.personnage.restaurer_tout() if "personnage" in _combat.stats \
		else root.get_node("Joueur").personnage.restaurer_tout()


## Images avant le premier dégât reçu (-1 : aucun en 8 s), et ce dégât.
func _premier_degat() -> Array:
	var avant: int = _combat.stats.pv_courants
	for i in 480:
		await physics_frame
		if _combat.stats.pv_courants < avant:
			return [i, avant - _combat.stats.pv_courants]
	return [-1, 0]


func _tester_variante(id: String) -> void:
	var donnees := Catalogue.obtenir_pnj(id)
	var tireur: bool = not donnees["attaque"].is_empty()
	_placer_joueur(ICI)
	var e := _poser(id, ICI + AXE * (8.0 if tireur else 3.0))
	await _images(2)

	var poses := {}
	for attache: BoneAttachment3D in e.modele_racine.find_children("*", "BoneAttachment3D", true, false):
		if attache.get_child_count() > 0:
			var chemin: String = attache.get_child(0).scene_file_path
			if chemin != "":
				poses[chemin] = attache.bone_name
	_verifier(donnees["equipement"].all(func(o): return poses.get(o["modele"], "") == o["os"]),
		"%s : %d objet(s) sur les bons os" % [id, donnees["equipement"].size()])
	_verifier(e.lecteur.has_animation("ennemi/" + donnees["animations"]["attaque"]),
		"%s : geste %s présent" % [id, donnees["animations"]["attaque"]])

	var recu := await _premier_degat()
	_verifier(recu[1] == donnees["degats"], "%s : blesse le joueur de %d PV (attendu %d)" % [
		id, recu[1], donnees["degats"]])

	var personnage: Personnage = root.get_node("Joueur").personnage
	var niveau := personnage.obtenir_niveau()
	e.subir_degats(e.pv_max)
	await _images(2)
	# Multipliés par « niveaux_par_ennemi » : 0 sur la carte d'essai, plus aucun niveau par squelette.
	var donnes := roundi(donnees["niveaux_donnes"] * Catalogue.reglage("niveaux_par_ennemi"))
	_verifier(not e.est_vivant() and personnage.obtenir_niveau() == niveau + donnes,
		"%s : meurt et donne %d niveau(x)" % [id, donnes])
	e.free()


func _tester_tirs() -> void:
	_placer_joueur(ICI)
	var e := _poser("squelette_arbaletrier", ICI + AXE * 9.0)
	e.process_mode = Node.PROCESS_MODE_DISABLED
	var voisin := _poser("squelette_guerrier", ICI + AXE * 5.0)
	voisin.process_mode = Node.PROCESS_MODE_DISABLED
	await _images(5)
	e._joueur = _joueur

	e._tirer()
	var recu := await _premier_degat()
	_verifier(recu[1] == e.degats and voisin.personnage.obtenir_pv() == voisin.pv_max,
		"carreau : traverse l'autre squelette (%d PV intacts) et touche le joueur" % voisin.pv_max)

	_placer_joueur(ICI)
	await _images(2)
	var pv: int = _combat.stats.pv_courants
	e._tirer()
	# Le joueur s'écarte en marchant (5 m/s), sans saut de position.
	var cote := AXE.cross(Vector3.UP)
	for i in 30:
		_joueur.global_position += cote * 5.0 / 60.0
		await physics_frame
	await _images(60)
	_verifier(_combat.stats.pv_courants == pv, "un joueur qui s'écarte évite le carreau")

	_placer_joueur(ICI)
	var mur := StaticBody3D.new()
	var forme := CollisionShape3D.new()
	var boite := BoxShape3D.new()
	boite.size = Vector3(1.0, 6.0, 8.0)
	forme.shape = boite
	mur.add_child(forme)
	mur.position = ICI + AXE * 3.0 + Vector3(0.0, 2.0, 0.0)
	mur.rotation.y = atan2(-AXE.z, AXE.x)
	_scene.add_child(mur)
	await _images(3)
	_verifier(not e._voit_joueur(), "derrière un mur, le tireur ne voit pas le joueur")
	pv = _combat.stats.pv_courants
	e._tirer()
	await _images(90)
	_verifier(_combat.stats.pv_courants == pv and get_nodes_in_group("projectiles_ennemis").is_empty(),
		"le carreau s'arrête au mur")
	mur.free()

	# Trop près : il recule entre deux tirs.
	e.free()
	voisin.free()
	_placer_joueur(ICI)
	e = _poser("squelette_mage_feu", ICI + AXE * 4.0)
	await _images(120)
	var distance := Bulle.distance_a_plat(e.global_position, _joueur.global_position)
	_verifier(distance > 4.8, "un tireur serré de près recule : 4.0 m -> %.1f m" % distance)
	e.free()


## La distance seule compte : de dos, un squelette hors champ agit pareil.
func _tester_dos_tourne() -> void:
	for id in ["squelette_guerrier", "squelette_mage_feu"]:
		var resultats := []
		var hors_champ := false
		for dos in [false, true]:
			await _charger(false)
			seed(1)
			_placer_joueur(ICI)
			# La caméra suit le joueur : le tourner, c'est regarder ailleurs.
			var vers := atan2(-AXE.x, -AXE.z)
			_joueur.rotation.y = vers + (PI if dos else 0.0)
			await _images(30)
			var e := _poser(id, ICI + AXE * 10.0)
			await _images(1)
			if dos:
				var camera := root.get_camera_3d()
				hors_champ = not camera.is_position_in_frustum(e.global_position + Vector3.UP)
			resultats.append(await _premier_degat())
			e.free()
		_verifier(hors_champ, "%s : hors du champ de la caméra quand le joueur tourne le dos" % id)
		_verifier(resultats[0][0] >= 0 and resultats[1][1] == resultats[0][1]
			and absi(resultats[1][0] - resultats[0][0]) <= 6,
			"%s : de face %d PV à l'image %d, de dos %d PV à l'image %d" % [
			id, resultats[0][1], resultats[0][0], resultats[1][1], resultats[1][0]])


func _sous_eau(p: Vector3) -> bool:
	var eau: MeshInstance3D = _scene.get_node("Terrain/Eau")
	var faces := eau.mesh.get_faces()
	for t in range(0, faces.size(), 3):
		var a: Vector3 = eau.global_transform * faces[t]
		var b: Vector3 = eau.global_transform * faces[t + 1]
		var c: Vector3 = eau.global_transform * faces[t + 2]
		if p.y < maxf(a.y, maxf(b.y, c.y)) - 0.05 and Geometry2D.is_point_in_polygon(
				Vector2(p.x, p.z), PackedVector2Array([Vector2(a.x, a.z), Vector2(b.x, b.z), Vector2(c.x, c.z)])):
			return true
	return false


func _tester_placement() -> void:
	var postes: Array = _scene.get_node("BulleEnnemis").obtenir_postes()
	var fautes := {"château": 0, "eau": 0, "décor": 0, "en l'air": 0, "près du départ": 0}
	var espace := root.world_3d.direct_space_state
	var sol: Node = _scene.get_node("Terrain/Sol")
	var familles := {}
	for poste in postes:
		var p: Vector3 = poste["position"]
		familles[poste["id_pnj"]] = true
		if CHATEAU.has_point(Vector2(p.x, p.z)):
			fautes["château"] += 1
		if Vector2(p.x, p.z).length() < 25.0:
			fautes["près du départ"] += 1
		if _sous_eau(p):
			fautes["eau"] += 1
		var requete := PhysicsRayQueryParameters3D.create(
			Vector3(p.x, 100.0, p.z), Vector3(p.x, -50.0, p.z), Calques.OBSTACLES)
		var touche := espace.intersect_ray(requete)
		if touche.is_empty() or touche.collider != sol:
			fautes["décor"] += 1
		elif absf(p.y - touche.position.y) > 0.2:
			fautes["en l'air"] += 1
	_verifier(postes.size() > 30 and fautes.values().all(func(n): return n == 0),
		"%d postes, fautes : %s" % [postes.size(), fautes])
	_verifier(familles.size() >= 4, "variantes présentes dans le monde : %d" % familles.size())
	_verifier(["squelette_arbaletrier", "squelette_mage_feu", "squelette_mage_foudre"].all(
		func(id): return familles.has(id)), "archer et mages présents dans le monde")


## Rang des postes actuellement dans la scène.
func _noms_charges() -> Array:
	var postes: Array = _scene.get_node("BulleEnnemis").obtenir_postes()
	return range(postes.size()).filter(func(i): return postes[i]["charge"])


func _tester_bulle() -> void:
	var bulle: Node = _scene.get_node("BulleEnnemis")
	_joueur.set_physics_process(false)
	var lointain: RefCounted = bulle._postes[4]
	for poste in bulle._postes.slice(4):
		if poste.transforme.origin.length() > lointain.transforme.origin.length():
			lointain = poste
	var chez_lui: Vector3 = lointain.transforme.origin
	var pres := chez_lui + Vector3(0.0, 2.0, 30.0)
	var loin := chez_lui + Vector3(0.0, 2.0, 140.0) * (-1.0 if chez_lui.z > 0.0 else 1.0)

	_joueur.global_position = loin
	await _images(60)
	_verifier(not is_instance_valid(lointain.noeud), "à 140 m, le squelette n'existe pas dans la scène")

	_joueur.global_position = pres
	var avant := _noms_charges()
	await physics_frame
	await physics_frame
	var nouveaux := _noms_charges().filter(func(n): return not n in avant).size()
	_verifier(nouveaux <= 2, "création étalée : %d au plus en deux images" % nouveaux)
	await _images(90)
	_verifier(is_instance_valid(lointain.noeud), "à 30 m, il est chargé")

	lointain.noeud.personnage.modifier_pv(-20)
	var blesse: int = lointain.noeud.personnage.obtenir_pv()
	_joueur.global_position = loin
	await _images(10)
	_joueur.global_position = pres
	await _images(90)
	_verifier(lointain.noeud.personnage.obtenir_pv() == blesse,
		"blessé, il retrouve ses %d PV au retour" % blesse)

	lointain.noeud._changer_etat(lointain.noeud.Etat.RETOUR)
	lointain.noeud.set_physics_process(false)
	_joueur.global_position = loin
	await _images(10)
	_joueur.global_position = pres
	await _images(90)
	_verifier(lointain.noeud.personnage.obtenir_pv() == lointain.noeud.pv_max,
		"parti en rentrant à son poste, il revient guéri")

	lointain.noeud.reapparition = 3.0
	lointain.noeud.subir_degats(lointain.noeud.pv_max)
	_joueur.global_position = loin
	await _images(30)
	_joueur.global_position = pres
	await _images(30)
	_verifier(not lointain.vivant and not is_instance_valid(lointain.noeud),
		"mort, il ne ressuscite pas parce qu'on s'est éloigné")
	_joueur.global_position = loin
	await _images(200)
	_verifier(lointain.vivant, "il revit après son délai, même joueur loin")
	await _tester_engage(lointain, pres, loin)
	_joueur.set_physics_process(true)


## Bulle active : qui est ciblé, poursuit ou est suivi par un tir reste en
## scène au-delà du rayon de sortie, puis repart une fois lâché. Le ciblage
## lâche de lui-même à 40 m : son suivi est figé pour ce test.
func _tester_engage(poste: RefCounted, pres: Vector3, loin: Vector3) -> void:
	var ciblage: Node = _joueur.get_node("Ciblage")
	ciblage.set_process(false)
	for cas in ["ciblé", "en poursuite", "visé par un tir"]:
		_joueur.global_position = pres
		await _images(90)
		var noeud: Node3D = poste.noeud
		noeud.set_physics_process(false)
		var tir: Node3D = null
		match cas:
			"ciblé":
				ciblage.choisir(noeud)
			"en poursuite":
				noeud._changer_etat(noeud.Etat.POURSUITE)
			"visé par un tir":
				tir = load("res://scripts/projectile.gd").new()
				tir.cible = noeud
				tir.add_to_group("projectiles_joueur")
				_scene.add_child(tir)
				tir.set_physics_process(false)
		_joueur.global_position = loin
		await _images(10)
		_verifier(is_instance_valid(poste.noeud), "à 140 m, %s : il reste en scène" % cas)
		match cas:
			"ciblé":
				ciblage.perdre()
			"en poursuite":
				noeud._changer_etat(noeud.Etat.REPOS)
			"visé par un tir":
				tir.free()
		await _images(10)
		_verifier(not is_instance_valid(poste.noeud), "à 140 m, plus %s : il est retiré" % cas)
	ciblage.set_process(true)


## Raccord avec la grande carte (vue_carte.gd), si elle est là.
func _tester_grande_carte() -> void:
	var gestionnaire := get_first_node_in_group("postes_ennemis")
	_verifier(gestionnaire != null and gestionnaire.obtenir_postes().all(
		func(p): return p.has("position") and p.has("vivant") and p.has("charge")),
		"groupe « postes_ennemis » : position, vivant, charge")
	if not ResourceLoader.exists("res://scripts/vue_carte.gd"):
		print("[--] vue_carte.gd absent : raccord avec la carte non vérifié ici")
		return
	var script := load("res://scripts/vue_carte.gd") as GDScript
	if script == null or not script.can_instantiate():
		_verifier(false, "vue_carte.gd ne se charge pas")
		return
	var carte: Control = script.new()
	carte.montrer_postes = true
	carte.size = Vector2(600, 600)
	_scene.add_child(carte)
	await _images(2)
	var bulle: Node = _scene.get_node("BulleEnnemis")
	var poste: RefCounted = bulle._postes.filter(
		func(p): return p.vivant and not is_instance_valid(p.noeud))[0]
	var point := Vector2(poste.transforme.origin.x, poste.transforme.origin.z)
	var present := func(): return carte.reperes().any(
		func(r): return r["genre"] == "ennemi" and r["monde"].distance_to(point) < 0.5)
	_verifier(present.call(), "carte : un squelette lointain non chargé apparaît")
	poste.vivant = false
	_verifier(not present.call(), "carte : un mort disparaît")
	carte.free()
