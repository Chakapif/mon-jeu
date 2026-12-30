extends SceneTree
## =============================================================================
## test_lieu_tombe_du_geant.gd — La tombe du géant : sa place, ses pierres, ses feux
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_lieu_tombe_du_geant.gd
## Sur la vraie carte d'essai. Code 1 si échec.

const Cartes := preload("res://scripts/cartes.gd")
const Lieu := preload("res://scripts/lieux/lieu_vivant.gd")
const SYSTEME := "lieu_tombe_du_geant"
const LARGE := 1.0     # m : le passage qu'il faut au héros, au milieu de l'allée

var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print("[OK]    " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _lancer() -> void:
	root.get_node("Sauvegarde").actif = false
	for carte: String in ["", "essai+jeanzantest"]:
		Catalogue.choisir_reglages(carte)
		_verifier(not Catalogue.systeme_actif(SYSTEME), "réglages « %s » : éteint" % carte)
	Catalogue.choisir_reglages("essai")
	for nom: String in ["vagues", "horloge_du_monde"]:
		Catalogue.forcer_systeme(nom, false)
	var carte: Node = load(Cartes.CARTES["essai"]["scene"]).instantiate()
	root.add_child(carte)
	current_scene = carte
	for i in 90:
		await physics_frame
	var lieu: Node3D = Lieu.trouver(self, "tombe_du_geant")
	_verifier(lieu != null, "le lieu est sur la carte d'essai")
	if lieu != null:
		await _la_place(lieu)
		await _l_allee(lieu)
		await _les_feux(lieu)
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _la_place(lieu: Node3D) -> void:
	var pieces: Array = lieu.decor.pieces
	_verifier(pieces.size() == lieu.fiche["pieces"].size(), "%d pièces posées" % pieces.size())
	var ailleurs: Array = get_nodes_in_group("lieux_vivants").filter(func(l: Node3D) -> bool:
		return l != lieu and l.fiche["rayon_m"] < 200.0 and l.global_position.distance_to(lieu.global_position) < l.fiche["rayon_m"] + lieu.fiche["rayon_m"])
	_verifier(ailleurs.is_empty(), "aucun autre lieu dessus")
	var arene: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://scripts/bdd/data/galerie.json"))["arene"]
	_verifier(Vector2(arene["x"] - lieu.global_position.x, arene["z"] - lieu.global_position.z).length() > arene["rayon_m"] + lieu.fiche["rayon_m"], "loin de l'arène du montreur")
	_verifier(pieces.all(func(p: Node3D) -> bool: return absf(p.global_position.x) < 195.0 and absf(p.global_position.z) < 195.0), "tout est sur la carte")
	var os: Array = lieu.decor.find_children("geant*", "MeshInstance3D", true, false)
	_verifier(os.size() == 3, "le géant, sa version de loin et son ombre (%d)" % os.size())
	_verifier(lieu.find_children("*", "Label3D", true, false).is_empty(), "aucun nom flottant")


# Le héros va de l'entrée jusqu'à ses pieds sans rien contourner.
func _l_allee(lieu: Node3D) -> void:
	var espace := lieu.get_world_3d().direct_space_state
	var forme := PhysicsShapeQueryParameters3D.new()
	forme.shape = BoxShape3D.new()
	forme.shape.size = Vector3(LARGE, 1.6, LARGE)
	forme.collision_mask = 1 | 4
	var bouches := []
	var z := 7.0
	while z < 50.0:
		forme.transform = Transform3D(lieu.global_basis, lieu.to_global(Vector3(0.0, lieu.decor.sol_ici(0.0, z) + 1.5, z)))
		var touche := espace.intersect_shape(forme, 4).filter(func(t: Dictionary) -> bool: return t["collider"] is StaticBody3D)
		if not touche.is_empty():
			bouches.append("%.0f m : %s" % [z, touche[0]["collider"].name])
		z += 1.0
	_verifier(bouches.is_empty(), "l'allée est libre %s" % ", ".join(bouches))
	await physics_frame


func _les_feux(lieu: Node3D) -> void:
	var heros: CharacterBody3D = get_first_node_in_group("joueur")
	heros.get_node("CombatJoueur").intouchable = true
	var allumes := func(liste: Array) -> int: return liste.filter(func(f: Node3D) -> bool: return f.allumee).size()
	lieu.amener_le_heros()
	await _images(30)
	_verifier(lieu.etape == "veille" and allumes.call(lieu.allee) == lieu.allee.size() and lieu.allee.size() >= 5, "à l'entrée, %d feux brûlent" % lieu.allee.size())
	var entree := lieu.allee[0].global_position.distance_to(lieu.global_position) as float
	_verifier(lieu.allee.all(func(f: Node3D) -> bool: return f.global_position.distance_to(lieu.global_position) <= entree + 0.1), "le premier à s'éteindre est celui de l'entrée")
	heros.global_position = lieu.to_global(Vector3(0.0, lieu.decor.sol_ici(0.0, 7.5) + 0.2, 7.5))
	await _images(30)
	var au_debut: int = allumes.call(lieu.allee)
	_verifier(lieu.etape == "silence" and au_debut < lieu.allee.size() and au_debut > 0, "à ses pieds, l'allée s'éteint un feu après l'autre (%d encore)" % au_debut)
	await _images(60 * 8)
	_verifier(allumes.call(lieu.allee) == 0 and allumes.call(lieu.veilleurs) == 2, "il ne reste que les deux feux du géant")
	heros.global_position = lieu.to_global(Vector3(0.0, 1.0, 75.0))
	await _images(60)
	_verifier(lieu.etape == "veille" and allumes.call(lieu.allee) == lieu.allee.size(), "le héros reparti, tout est rallumé")


func _images(nombre: int) -> void:
	for i in nombre:
		await physics_frame
