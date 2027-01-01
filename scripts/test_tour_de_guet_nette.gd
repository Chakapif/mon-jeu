extends SceneTree
## =============================================================================
## test_tour_de_guet_nette.gd — Tour de guet : rien dans l'escalier, et un canon qui reste
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_tour_de_guet_nette.gd
## Carte d'essai. Le toit du porche s'arrête au mur de la tour : ni son dessin ni sa collision
## ne dépassent dans l'escalier, où le corps du héros passe partout. Au sommet, la caméra
## tourne autour du héros puis du canon occupé : le canon ne s'efface jamais. Code 1 si échec.

const Cartes := preload("res://scripts/cartes.gd")
const AXE := Vector2(0.0, -4.03)     # l'axe du fût, dans le repère de la tour
const DEDANS_M := 4.0                # en deçà : l'escalier (le mur commence à 4,25 m)
const TOIT_Y := Vector2(4.4, 6.6)    # les hauteurs du toit du porche
const CAPS := [0.0, 0.8, 1.6, 2.4, 3.2, 4.0, 4.8, 5.6]
const PENTES := [-20.0, 10.0, -50.0]

var _echecs := 0
var _heros: CharacterBody3D
var _tour: Node3D
var _canon: Node3D
var _fondu: Node
var _rig: Node3D
var _lignes: Array[String] = []


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _images(combien: int) -> void:
	for i in combien:
		await physics_frame


func _lancer() -> void:
	print("=== La tour de guet ===")
	root.get_node("Sauvegarde").actif = false
	root.get_node("Debug").ligne_notee.connect(func(ligne: String) -> void: _lignes.append(ligne))
	Catalogue.choisir_reglages(Cartes.CARTES["essai"]["reglages"])
	Catalogue.forcer_systeme("meteorites", false)
	var chemin: String = Cartes.CARTES["essai"]["scene"]
	change_scene_to_file(chemin)
	while current_scene == null or current_scene.scene_file_path != chemin or not current_scene.is_node_ready():
		await process_frame
	await _images(60)
	_heros = current_scene.get_node("Player")
	_rig = _heros.camera_rig
	_fondu = _heros.get_node("FonduArbres")
	_tour = current_scene.get_node("Chateau/Tour_Guet")
	_canon = current_scene.get_node("Essais/Canon")
	root.get_node("Joueur").personnage.immortel = true
	for groupe in ["postes_ennemis", "vagues"]:
		for noeud in get_nodes_in_group(groupe):
			noeud.set_physics_process(false)
	_le_toit_dessine()
	_le_toit_qui_arrete()
	await _le_canon()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _dans_l_escalier(p: Vector3) -> bool:
	return Vector2(p.x, p.z).distance_to(AXE) < DEDANS_M and p.y > TOIT_Y.x and p.y < TOIT_Y.y


# --- Le toit du porche -----------------------------------------------------------------

func _le_toit_dessine() -> void:
	print("-- Le dessin de la tour")
	var dedans := 0
	var devant := 0
	for dessin: MeshInstance3D in _tour.get_node("Mesh").find_children("*", "MeshInstance3D", true, false):
		var vers_la_tour := _tour.global_transform.affine_inverse() * dessin.global_transform
		var coins := dessin.mesh.get_faces()
		for i in range(0, coins.size(), 3):
			var triangle := [vers_la_tour * coins[i], vers_la_tour * coins[i + 1], vers_la_tour * coins[i + 2]]
			if triangle.any(_dans_l_escalier):
				dedans += 1
			if triangle.all(func(p: Vector3) -> bool: return p.z > 1.0 and p.y > TOIT_Y.x and p.y < TOIT_Y.y and absf(p.x) < 2.6):
				devant += 1
	_verifier(dedans == 0, "rien de la tour n'est dessiné dans l'escalier à la hauteur du toit du porche (%d triangle(s))" % dedans)
	_verifier(devant > 20, "le toit du porche est toujours là, devant la tour (%d triangles)" % devant)


# Le nom de la forme de la tour qui tient ce point, "" si aucune.
func _forme_en(point: Vector3) -> String:
	var demande := PhysicsPointQueryParameters3D.new()
	demande.position = _tour.global_transform * point
	demande.collision_mask = _heros.collision_mask
	for touche: Dictionary in _heros.get_world_3d().direct_space_state.intersect_point(demande, 16):
		var corps := touche["collider"] as CollisionObject3D
		if corps == _tour:
			return String(corps.shape_owner_get_owner(corps.shape_find_owner(touche["shape"])).name)
	return ""


func _le_toit_qui_arrete() -> void:
	print("-- Les collisions de la tour")
	var pris := []
	for point: Vector3 in [Vector3(0, 5.2, -0.5), Vector3(1.0, 4.8, -0.3), Vector3(-1.0, 4.8, -0.3), Vector3(0, 6.2, -0.8), Vector3(0, 4.6, -0.2)]:
		if _forme_en(point) != "":
			pris.append("%s en %s" % [_forme_en(point), point])
	_verifier(pris.is_empty(), "aucune collision de la tour dans l'escalier à la hauteur du toit%s" % ("" if pris.is_empty() else " : " + ", ".join(pris)))
	_verifier(_forme_en(Vector3(0, 5.0, 1.8)) == "CollisionToit", "dehors, le toit du porche arrête toujours (« %s »)" % _forme_en(Vector3(0, 5.0, 1.8)))
	# Le corps du héros, posé sur chaque marche, du bord de l'axe au bord du mur.
	var escalier: Node3D = _tour.get_node("TourOuverte/Salle/Escalier")
	var forme: Shape3D = (_heros.get_node("Collision") as CollisionShape3D).shape
	var demande := PhysicsShapeQueryParameters3D.new()
	demande.shape = forme
	demande.collision_mask = _heros.collision_mask
	demande.exclude = [_heros.get_rid()]
	var genes := {}
	var places := 0
	for angle in range(10, int(escalier.angle_total), 5):
		for rayon: float in [1.6, 2.4, 3.0, 3.4]:
			var pieds: Vector3 = escalier.global_transform * escalier.point(angle, rayon)
			demande.transform = Transform3D(Basis.IDENTITY, pieds + Vector3.UP * (_heros.get_node("Collision").position.y + 0.1))
			places += 1
			for touche: Dictionary in _heros.get_world_3d().direct_space_state.intersect_shape(demande, 16):
				var corps := touche["collider"] as CollisionObject3D
				if corps == _tour:
					var nom := String(corps.shape_owner_get_owner(corps.shape_find_owner(touche["shape"])).name)
					if nom == "CollisionToit":
						genes["%d° à %.1f m" % [angle, rayon]] = true
	_verifier(genes.is_empty(), "le héros tient sur chaque marche sans toucher le toit (%d places essayées%s)" % [
		places, "" if genes.is_empty() else ", gêné à : " + ", ".join(genes.keys())])


# --- Le canon --------------------------------------------------------------------------

# Les dessins du canon que l'effacement du décor tient en ce moment.
func _canon_efface() -> Array:
	return _fondu.genants.keys().filter(func(dessin: Variant) -> bool:
		return is_instance_valid(dessin) and _canon.is_ancestor_of(dessin)).map(func(dessin: Node) -> String: return String(dessin.name))


func _tourner_autour(quoi: String) -> void:
	var effaces := {}
	for pente: float in PENTES:
		for cap: float in CAPS:
			_rig.rotation.y = cap
			_rig.pitch_pivot.rotation.x = deg_to_rad(pente)
			await _images(24)
			for nom: String in _canon_efface():
				effaces[nom] = true
	_verifier(effaces.is_empty(), "%s : le canon ne s'efface jamais, la caméra tout autour%s" % [quoi, "" if effaces.is_empty() else " (effacés : %s)" % ", ".join(effaces.keys())])


func _le_canon() -> void:
	print("-- Le canon, au sommet")
	_verifier(Catalogue.reglage("decor_efface_s") > 0.0, "sur cette carte, le décor qui gêne s'efface")
	for cote: Vector3 in [Vector3(1.6, 0, 0), Vector3(0, 0, 1.6), Vector3(-1.2, 0, -1.2)]:
		_heros.velocity = Vector3.ZERO
		_heros.global_position = _canon.global_position + cote + Vector3.UP * 0.1
		_heros.reset_physics_interpolation()
		await _images(20)
		await _tourner_autour("le héros à côté, en %s" % cote)
	_canon._joueur = _heros
	_heros.global_position = _canon._place_libre()
	_heros.velocity = Vector3.ZERO
	_heros.reset_physics_interpolation()
	await _images(10)
	_canon.entrer()
	await _images(30)
	_verifier(_canon.occupe, "le héros entre dans le canon")
	var vu := _canon_efface()
	_verifier(vu.is_empty(), "dedans, la caméra derrière lui : le canon se voit%s" % ("" if vu.is_empty() else " (effacés : %s)" % ", ".join(vu)))
	for i in 8:
		var geste := InputEventMouseMotion.new()
		geste.relative = Vector2(160, -20 if i % 2 == 0 else 20)
		root.push_input(geste)
		await _images(20)
		for nom: String in _canon_efface():
			if not nom in vu:
				vu.append(nom)
	_verifier(vu.is_empty(), "en visant de tous les côtés, il se voit toujours%s" % ("" if vu.is_empty() else " (effacés : %s)" % ", ".join(vu)))
	_canon.sortir("essai")
	await _images(10)
	_verifier(_lignes.any(func(ligne: String) -> bool: return ligne.begins_with("[camera] reste : ") and "ne s'efface jamais" in ligne),
		"au journal : « [camera] reste : …, ne s'efface jamais »")
