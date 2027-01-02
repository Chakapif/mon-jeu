extends SceneTree
## =============================================================================
## toits_sans_abri.gd — Les endroits couverts de la carte d'essai où il pleut encore sur le héros
## =============================================================================
##   godot --headless --path . -s res://outils/toits_sans_abri.gd
## Un quadrillage de toute la carte, par des rayons vers le bas : un sol, de la place pour un homme, et
## quelque chose au-dessus. Chaque endroit est demandé au groupe « abris » (pluie.gd). À la sortie, une
## ligne par toit : combien de m² de sol, combien à l'abri, où. Un petit toit ouvert (étal, arche, pont)
## n'est pas un oubli : la pluie se cache tout autour du héros, pas seulement sur lui.

const Cartes := preload("res://scripts/cartes.gd")
const PAS := 1.5
const DEMI := 260.0
const HOMME_M := 1.9
const PLAFOND_M := 25.0
const ENDROIT_M := 12.0  # deux sols plus proches, sous le même corps, sont le même endroit


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	root.get_node("Sauvegarde").actif = false
	Catalogue.choisir_reglages("essai")
	var carte: Node = load(Cartes.CARTES["essai"]["scene"]).instantiate()
	root.add_child(carte)
	current_scene = carte
	for i in 240:
		await physics_frame
	var heros := get_first_node_in_group("joueur") as CharacterBody3D
	root.get_node("Joueur").personnage.immortel = true
	for lieu: Node3D in get_nodes_in_group("lieux_vivants"):  # certains ne se posent que de près
		heros.global_position = lieu.global_position + Vector3(8.0, 3.0, 8.0)
		for i in 60:
			await physics_frame
	var espace := heros.get_world_3d().direct_space_state
	var abris := get_nodes_in_group(&"abris")
	print("ABRIS : ", abris.map(func(n: Node) -> String: return String(n.get_path()).trim_prefix("/root/")))
	var endroits: Array[Dictionary] = []
	var n := int(DEMI / PAS)
	for a in range(-n, n + 1):
		for b in range(-n, n + 1):
			_colonne(espace, abris, Vector2(a, b) * PAS, endroits)
	endroits.sort_custom(func(p: Dictionary, q: Dictionary) -> bool: return p["sols"] - p["abrites"] > q["sols"] - q["abrites"])
	for e: Dictionary in endroits:
		if e["sols"] >= 3:
			print("TOIT %4d m2 de sol, %4d a l'abri, vers %s, plafond a %.1f m : %s" % [e["sols"] * PAS * PAS, e["abrites"] * PAS * PAS,
				(e["somme"] / e["sols"]).snappedf(0.1), e["hauteur"] / e["sols"], e["toit"]])
	quit(0)


func _colonne(espace: PhysicsDirectSpaceState3D, abris: Array, ou: Vector2, endroits: Array[Dictionary]) -> void:
	var haut := 90.0
	var dessus := INF
	var toit: Object = null
	for k in 24:
		var rayon := PhysicsRayQueryParameters3D.create(Vector3(ou.x, haut, ou.y), Vector3(ou.x, -40.0, ou.y), 1)
		rayon.hit_from_inside = false
		var touche := espace.intersect_ray(rayon)
		if touche.is_empty():
			return
		var ici: Vector3 = touche["position"]
		var place := dessus - ici.y
		if touche["normal"].y > 0.7 and place > HOMME_M and place < PLAFOND_M and is_instance_valid(toit):
			_compter(endroits, toit as Node, ici, place, abris.any(func(a: Node) -> bool: return a.abrite(ici + Vector3.UP * 0.1)))
		dessus = ici.y
		toit = touche["collider"]
		haut = ici.y - 0.05


func _compter(endroits: Array[Dictionary], toit: Node, ici: Vector3, place: float, abrite: bool) -> void:
	var nom := String(toit.get_path()).trim_prefix("/root/")
	for e: Dictionary in endroits:
		if e["toit"] == nom and (e["dernier"] as Vector3).distance_to(ici) < ENDROIT_M:
			e["sols"] += 1
			e["abrites"] += int(abrite)
			e["somme"] += ici
			e["hauteur"] += place
			e["dernier"] = ici
			return
	endroits.append({"toit": nom, "sols": 1, "abrites": int(abrite), "somme": ici, "hauteur": place, "dernier": ici})
