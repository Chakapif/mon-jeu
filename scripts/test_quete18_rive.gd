extends SceneTree
## =============================================================================
## test_quete18_rive.gd — Quête 18, sur la vraie carte : elle est au sol, sur la rive
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_quete18_rive.gd
## Les îles rentrées, puis sorties avec leur escalier : les pieds sur le terrain, rien dans son
## corps ni au-dessus, visible de là où l'on arrive, à portée d'arme d'un héros au sol, et le
## repère de l'objectif sur elle. Code 1 si échec.

const Cartes := preload("res://scripts/cartes.gd")
const PlaceDeCombat := preload("res://scripts/place_de_combat.gd")
## D'où l'on arrive au lac, à pied, de la forteresse et de la route.
const ARRIVEES := [Vector2(66.0, -84.0), Vector2(56.0, -92.0), Vector2(52.0, -101.0)]
const ESCALIER := Vector2(67.0, -104.0)  # ses marches y sont à 3 m du sol
const YEUX_M := 1.7
const POITRINE_M := 1.2

var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print("[OK]    " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _jusqu_a(quoi: Callable, secondes: float) -> bool:
	for i in roundi(secondes * 60.0):
		if quoi.call():
			return true
		await physics_frame
	return quoi.call()


func _lancer() -> void:
	print("=== Quête 18 : la rive ===")
	root.get_node("Sauvegarde").actif = false
	Catalogue.choisir_reglages(Cartes.CARTES["essai"]["reglages"])
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	await _jusqu_a(func() -> bool: return current_scene != null and root.get_node_or_null("Histoire") != null, 20.0)
	for i in 120:
		await physics_frame
	for nom in ["EvenementManche", "Essais/EvenementManche", "Essais/DragonVolant", "Essais/BossDragon", "Ennemis", "BulleEnnemis"]:
		var noeud := current_scene.get_node_or_null(nom)
		if noeud != null:
			noeud.process_mode = Node.PROCESS_MODE_DISABLED
	root.get_node("Joueur").personnage.immortel = true
	var iles: Node3D = current_scene.get_node("Essais/IlesVolantes")
	root.get_node("Histoire")._commande({"numero": "18"})
	await _regarder("les îles rentrées")
	iles.faire_surgir()
	_verifier(await _jusqu_a(func() -> bool: return iles.presentes, 30.0), "les îles et leur escalier sont là")
	current_scene.get_node("Essais/EvenementManche")._presenter("iles", true)
	for i in 30:
		await physics_frame
	var marche: Dictionary = (current_scene as Node3D).get_world_3d().direct_space_state.intersect_ray(
		PhysicsRayQueryParameters3D.create(Vector3(ESCALIER.x, 30.0, ESCALIER.y), Vector3(ESCALIER.x, 1.0, ESCALIER.y), 1))
	_verifier(not marche.is_empty() and iles.is_ancestor_of(marche["collider"]), "l'escalier passe bien au-dessus de la rive, en %s : %s" % [ESCALIER,
		marche["position"].snappedf(0.1) if not marche.is_empty() else "rien"])
	_fin()._maelle = null  # comme à une carte rouverte : elle est posée de nouveau
	_fin()._chercher_dans = 0.0
	await _regarder("les îles sorties")
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _fin() -> Node:
	for noeud: Node in current_scene.get_children():
		if noeud.get_script() != null and (noeud.get_script() as Script).resource_path.ends_with("le_nord_s_endort.gd"):
			return noeud
	return null


func _regarder(quand: String) -> void:
	print("\n-- %s --" % quand)
	if not await _jusqu_a(func() -> bool: return _fin() != null and is_instance_valid(_fin()._maelle), 15.0):
		_verifier(false, "elle est posée au bord du lac")
		return
	for i in 10:
		await physics_frame
	var elle: Node3D = _fin()._maelle
	var ici := elle.global_position
	var y: Variant = PlaceDeCombat.terrain(current_scene, Vector3(ici.x, ici.y + 40.0, ici.z))
	_verifier(y != null and absf(ici.y - float(y)) < 0.3 and float(y) > PlaceDeCombat.NIVEAU_EAU, "les pieds sur la rive : %s, le sol à %s" % [ici.snappedf(0.1), y])
	_verifier(_genes(elle).is_empty(), "rien dans son corps, ni juste au-dessus %s" % [_genes(elle)])
	for d: Vector2 in ARRIVEES:
		var sol: Variant = PlaceDeCombat.terrain(current_scene, Vector3(d.x, 60.0, d.y))
		var cache := _ce_qui_cache(Vector3(d.x, (0.0 if sol == null else float(sol)) + YEUX_M, d.y), elle)
		_verifier(cache == "", "on la voit en arrivant de (%.0f, %.0f)%s" % [d.x, d.y, "" if cache == "" else ", cachée par " + cache])
	var heros := get_first_node_in_group("joueur") as CharacterBody3D
	heros.velocity = Vector3.ZERO
	heros.global_position = ici + Vector3(-1.2, 0.0, 1.6)
	heros.global_position.y = float(PlaceDeCombat.terrain(current_scene, heros.global_position + Vector3.UP * 1.5)) + 0.1
	heros.reset_physics_interpolation()
	for i in 60:
		await physics_frame
	var ecart := elle.global_position - heros.global_position
	_verifier(heros.is_on_floor() and absf(ecart.y) < 0.6 and ecart.length() < 2.6, "un héros au sol est à portée d'elle : %s" % ecart.snappedf(0.1))
	for etape: Dictionary in root.get_node("Histoire").deroulement.quete_en_cours()["etapes"]:
		var la := Vector2(float(etape["lieu"][0]), float(etape["lieu"][2]))
		_verifier(la.distance_to(Vector2(ici.x, ici.z)) < 1.0, "l'objectif de « %s » mène à elle : %s" % [etape["id"], la])


func _demande(elle: Node3D) -> Array[RID]:
	var exclus: Array[RID] = []
	for corps: Node in elle.find_children("*", "CollisionObject3D", true, false) + [elle]:
		if corps is CollisionObject3D:
			exclus.append((corps as CollisionObject3D).get_rid())
	for heros: Node in get_nodes_in_group("joueur"):
		exclus.append((heros as CollisionObject3D).get_rid())
	return exclus


# Ce qui touche son corps, de 40 cm au-dessus du sol à 2,4 m.
func _genes(elle: Node3D) -> Array:
	var forme := CapsuleShape3D.new()
	forme.radius = 0.4
	forme.height = 2.0
	var demande := PhysicsShapeQueryParameters3D.new()
	demande.shape = forme
	demande.transform = Transform3D(Basis.IDENTITY, elle.global_position + Vector3.UP * 1.4)
	demande.collision_mask = 1
	demande.exclude = _demande(elle)
	return current_scene.get_world_3d().direct_space_state.intersect_shape(demande, 8).map(
		func(t: Dictionary) -> String: return str(current_scene.get_path_to(t["collider"])))


func _ce_qui_cache(yeux: Vector3, elle: Node3D) -> String:
	var rayon := PhysicsRayQueryParameters3D.create(yeux, elle.global_position + Vector3.UP * POITRINE_M, 1, _demande(elle))
	var touche := (current_scene as Node3D).get_world_3d().direct_space_state.intersect_ray(rayon)
	return "" if touche.is_empty() else str(current_scene.get_path_to(touche["collider"]))
