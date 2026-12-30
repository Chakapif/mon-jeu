extends SceneTree
## =============================================================================
## test_nature.gd — La haute lande froide, et les deux autres cartes intactes
## =============================================================================
##   godot --headless --path . -s res://scripts/test_nature.gd
## Sans écran, on ne juge pas l'image : on vérifie que chaque arbre et chaque
## rocher garde sa taille de collision et son bois, qu'aucun ne reste sur une route, que rien ne
## disparaît au loin, et que la carte de jeu et Jeanzantest ne changent pas.
## La coupe, la mine et la longue-vue ont leurs propres tests.

const Cartes := preload("res://scripts/cartes.gd")
const Arbres := preload("res://scripts/arbres.gd")
const Nature := preload("res://scripts/nature.gd")
const FonduArbres := preload("res://scripts/fondu_arbres.gd")
const PAYSAGE := "TreePaysage"  # les arbres de paysage.gd, plantés par la lande seule

var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _ouvrir(carte: String, nature := true) -> Node:
	var avant := current_scene
	Catalogue.choisir_reglages(Cartes.CARTES[carte]["reglages"])
	if carte == "essai":
		Catalogue.forcer_systeme(Nature.SYSTEME, nature)
	change_scene_to_file(Cartes.CARTES[carte]["scene"])
	for i in 900:
		await process_frame
		if current_scene != null and current_scene != avant \
				and current_scene.scene_file_path == Cartes.CARTES[carte]["scene"]:
			break
	for i in 10:
		await physics_frame
	return current_scene


func _corps(carte: Node, debut: String) -> Array:
	return carte.find_children(debut + "*", "StaticBody3D", true, false)


# Ce que le jeu lit d'un arbre ou d'un rocher : place, blocage, hauteur, rayon.
func _etat(carte: Node) -> Dictionary:
	var etat := {}
	for debut: String in [Arbres.ARBRE, Arbres.ROCHER]:
		for c: StaticBody3D in _corps(carte, debut):
			if String(c.name).begins_with(PAYSAGE):
				continue  # plantés par la lande seule : la carte sans elle ne les a pas
			var forme: CollisionShape3D = c.get_node("Collision")
			etat[carte.get_path_to(c)] = [c.global_transform, c.collision_layer, forme.global_transform,
				forme.disabled, forme.shape.get_class(), snappedf(Arbres.hauteur(c), 0.001),
				snappedf(Arbres.rayon_tronc(c), 0.001)]
	return etat


func _affiches(nature: Node, modele: String) -> int:
	var total := 0
	for paquet: MultiMeshInstance3D in nature.groupes[modele].niveaux:
		total += paquet.multimesh.visible_instance_count
	return total


func _lancer() -> void:
	root.get_node("Sauvegarde").actif = false
	print("\n-- Carte d'essai, sans la lande --")
	var carte := await _ouvrir("essai", false)
	var avant := _etat(carte)
	_verifier(avant.size() > 500, "%d arbres et rochers relevés" % avant.size())
	_verifier(carte.get_node("Essais/Nature").groupes.is_empty() and carte.get_node("ForestFar/Arbres_Tree1").visible,
		"système éteint : l'ancien décor est là")

	print("\n-- Carte d'essai, avec la lande --")
	carte = await _ouvrir("essai")
	var nature := carte.get_node("Essais/Nature")
	_verifier(carte.scene_file_path == Cartes.CARTES["essai"]["scene"] and not nature.groupes.is_empty(), "le nœud Nature de la carte d'essai dessine")
	var bouges := {}  # ce que les routes ont écarté : le reste ne bouge pas
	for e: Dictionary in nature.ecartes.filter(func(x: Dictionary) -> bool: return x["corps"] != null):
		bouges[carte.get_path_to(e["corps"])] = e
	var apres := _etat(carte)
	_verifier(apres.size() == avant.size() and avant.keys().all(func(c: NodePath) -> bool:
		return apres.has(c) and (apres[c] == avant[c] or bouges.has(c) and apres[c][1] == avant[c][1]
			and apres[c].slice(3) == avant[c].slice(3))), "même blocage, même bois et même pierre qu'avant ; même place, sauf %d ôtés des routes" % bouges.size())
	_tester_les_routes(carte, nature, bouges)
	var arbres := _corps(carte, Arbres.ARBRE)
	var rochers := _corps(carte, Arbres.ROCHER)
	_verifier((arbres + rochers).all(func(c: Node) -> bool: return c.has_meta(Arbres.DESSIN)),
		"%d arbres et %d rochers redessinés, aucun oublié" % [arbres.size(), rochers.size()])
	var restants := (arbres + rochers).filter(func(c: Node) -> bool:
		return c.has_node("Mesh") and c.get_node("Mesh").visible)
	_verifier(restants.is_empty() and not carte.get_node("ForestFar/Arbres_Tree1").visible,
		"l'ancien dessin ne se voit plus")
	_verifier(arbres.all(func(c: Node3D) -> bool:
		var fiche: Dictionary = c.get_meta(Arbres.DESSIN)
		return nature.repere(fiche["modele"], fiche["rang"]).origin.distance_to(c.global_position) < 0.3),
		"chaque arbre est dessiné sur son tronc")

	print("\n-- Distances --")
	await _aller(carte, Vector3(0.0, 1.0, 0.0))
	_verifier(_rien_ne_manque(nature), "au départ : tous les arbres et rochers sont dessinés, près ou loin %s" % [_manquants(nature)])
	var ombres := 0
	var a_l_ombre := 0
	for m: String in nature.groupes.keys().filter(func(nom: String) -> bool: return nature.groupes[nom].ombre != null):
		var groupe: Nature.Groupe = nature.groupes[m]
		ombres += groupe.ombre.multimesh.visible_instance_count
		for lieu in groupe.lieux:
			a_l_ombre += int(lieu.distance_to(Vector2(nature._oeil.x, nature._oeil.z)) < float(nature.reglages["distances"]["ombres"]))
	_verifier(ombres > 10 and absi(ombres - a_l_ombre) <= 2, "%d arbres et rochers proches font de l'ombre, pas les autres" % ombres)
	var bloc: Nature.Groupe = nature.groupes["bloc_a"]
	_verifier(bloc.niveaux.size() == 2 and bloc.niveaux.all(func(p: MultiMeshInstance3D) -> bool:
		return p.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
		and bloc.niveaux[1].multimesh.visible_instance_count > bloc.niveaux[0].multimesh.visible_instance_count,
		"les gros rochers lointains prennent leur version légère")
	var pres := _pres(nature)
	await _aller(carte, Vector3(150.0, 1.0, 110.0))
	_verifier(_rien_ne_manque(nature), "à l'autre bout : tous dessinés aussi, l'horizon ne se vide pas %s" % [_manquants(nature)])
	_verifier(_pres(nature) < pres, "arbres complets : %d dans la forêt, %d dans la plaine" % [pres, _pres(nature)])

	print("\n-- Un arbre en main --")
	var arbre: StaticBody3D = carte.get_node("ForestFar/TreeFar_001")
	var modele: String = arbre.get_meta(Arbres.DESSIN)["modele"]
	var total := _affiches(nature, modele)
	var pivot := Arbres.detacher(arbre, carte)
	_verifier(pivot.get_child_count() == 1 and _affiches(nature, modele) == total - 1,
		"détaché : une copie à abattre, l'original caché")
	Arbres.remettre(pivot.get_meta("caches"))
	pivot.free()
	_verifier(_affiches(nature, modele) == total, "repoussé : l'original est revenu")
	_verifier(Arbres.restes(arbre).size() == 1 and Arbres.restes(rochers[0]).size() == 2,
		"il laisse une vieille souche ; un rocher, des cailloux gris")

	print("\n-- La vue --")
	var fondu: Node = carte.get_node("Player/FonduArbres")
	var matiere: Material = nature.maillage("pin_vieux").surface_get_material(0)
	_verifier(matiere in fondu.materiaux and FonduArbres.bornes(matiere).y > 0.1,
		"l'arbre devant la caméra s'efface (jusqu'à %.1f m)" % FonduArbres.bornes(matiere).y)
	_verifier(not nature.maillage("bloc_a").surface_get_material(0) in fondu.materiaux, "un rocher ne s'efface pas")
	_verifier(float(matiere.get_shader_parameter("vent")) > 0.0, "le vent bouge les branches")
	for modele_seme: String in ["souche", "tronc_fin"]:
		var haut := 0.0
		for t: Transform3D in nature.groupes[modele_seme].reperes:
			var boite: AABB = t * nature.maillage(modele_seme).get_aabb()
			haut = maxf(haut, boite.end.y - nature.hauteur_du_sol(t.origin.x, t.origin.z))
		_verifier(haut < 0.6, "%s : %.2f m au plus, on l'enjambe" % [modele_seme, haut])

	for autre: String in ["jeu", "jeanzantest"]:
		print("\n-- Carte « %s » --" % autre)
		carte = await _ouvrir(autre)
		var absente := carte.get_node_or_null("Essais/Nature")  # Jeanzantest hérite de la scène d'essai
		_verifier(not Catalogue.systeme_actif(Nature.SYSTEME) and (absente == null or absente.groupes.is_empty()),
			"pas de lande")
		var tous := _corps(carte, Arbres.ARBRE)
		var d_avant := arbres.filter(func(c: Node) -> bool: return not String(c.name).begins_with(PAYSAGE))
		_verifier(tous.size() == d_avant.size() and tous.all(func(c: Node) -> bool: return not c.has_meta(Arbres.DESSIN)),
			"les %d arbres d'avant (%d sur la carte d'essai, %d dessinés ici)" % [tous.size(), d_avant.size(),
				tous.filter(func(c: Node) -> bool: return c.has_meta(Arbres.DESSIN)).size()])
		_verifier(carte.get_node("ForestFar/Arbres_Tree1").visible and carte.get_node("DecorsForest/Tree_01/Mesh").visible,
			"dessinés comme avant")
		fondu = carte.get_node("Player/FonduArbres")
		_verifier(fondu.materiaux.size() >= 6 and fondu.materiaux.all(func(m: Material) -> bool: return m is BaseMaterial3D),
			"effacés comme avant devant la caméra")

	print("\nRESUME : %d échec(s)" % _echecs)
	quit(1 if _echecs > 0 else 0)


# Aucun arbre, aucun rocher ne mord sur une route, et ce qui a bougé n'est entré dans rien.
func _tester_les_routes(carte: Node, nature: Node, bouges: Dictionary) -> void:
	print("\n-- Les routes --")
	var dessus := []
	for modele: String in nature.groupes:
		for rang in nature.groupes[modele].reperes.size():
			var lieu: Vector2 = nature.groupes[modele].lieux[rang]
			if nature.routes.deborde(lieu, nature.rayon_au_sol(modele, rang)):
				dessus.append("%s en %s" % [modele, lieu])
	_verifier(dessus.is_empty(), "rien sur une route : %s" % [dessus.slice(0, 5)])
	_verifier(nature.routes.deborde(Vector2(72.0, -58.0), 0.5) and not nature.routes.deborde(Vector2(-150.0, 0.0), 0.5),
		"les routes sont bien lues : l'une va du château au lac, la plaine de l'ouest n'en a pas")
	for c: NodePath in bouges:
		var corps: StaticBody3D = carte.get_node(c)
		var forme: CollisionShape3D = corps.get_node("Collision")
		var place := PhysicsShapeQueryParameters3D.new()
		place.shape = forme.shape
		place.transform = forme.global_transform
		place.exclude = [corps.get_rid()]
		var dedans: Array = corps.get_world_3d().direct_space_state.intersect_shape(place, 8).map(
			func(t: Dictionary) -> String: return str(carte.get_path_to(t["collider"]))).filter(
			func(n: String) -> bool: return not n.begins_with("Terrain"))
		if not dedans.is_empty():
			_verifier(false, "%s est entré dans %s" % [c, dedans])
		var fiche: Dictionary = corps.get_meta(Arbres.DESSIN)
		var ecart: Vector3 = nature.repere(fiche["modele"], fiche["rang"]).origin - corps.global_position
		_verifier(Vector2(ecart.x, ecart.z).length() < 0.3, "%s : son dessin l'a suivi" % c)
		if Arbres.est_un_arbre(corps, Arbres.ROCHER):
			# Un souffle vient de haut : rien ne passe, et c'est surtout le rocher qui l'arrête (un
			# tronc ou un talus voisin peut le faire avant lui).
			var par_lui := 0
			var pied := corps.global_position + Vector3.UP * 0.8
			var arrete: bool = bouges[c]["vers"] != Vector2.INF
			for i in 8:
				var de := pied + Vector3.BACK.rotated(Vector3.UP, TAU * i / 8.0) * 6.0 + Vector3.UP * 2.0
				var touche := corps.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(de, pied))
				arrete = arrete and not touche.is_empty()
				par_lui += int(touche.get("collider") == corps)
			_verifier(arrete and par_lui >= 4, "%s abrite toujours, de tous les côtés (%d sur 8 par lui)" % [c, par_lui])
	for poste: Vector3 in _postes():
		for c: NodePath in bouges:
			var pied: Vector3 = carte.get_node(c).global_position
			if Vector2(poste.x - pied.x, poste.z - pied.z).length() < 1.5:
				_verifier(false, "%s est sur le poste d'un ennemi, en %s" % [c, poste])


func _postes() -> Array:
	var tous := []
	for bulle in get_nodes_in_group("postes_ennemis"):
		tous.append_array(bulle.obtenir_postes().map(func(p: Dictionary) -> Vector3: return p["position"]))
	return tous


func _aller(carte: Node, ou: Vector3) -> void:
	var joueur: CharacterBody3D = carte.get_node("Player")
	joueur.set_physics_process(false)
	joueur.global_position = ou
	for i in 20:
		await physics_frame
		await process_frame


func _rien_ne_manque(nature: Node) -> bool:
	return _manquants(nature).is_empty()


# Les modèles dont un dessin manque : « modèle affichés/places (absents) ».
func _manquants(nature: Node) -> Array:
	return nature.groupes.keys().filter(func(m: String) -> bool:
		return not nature.groupes[m].petit and _affiches(nature, m) != nature.groupes[m].reperes.size()).map(
		func(m: String) -> String:
			return "%s %d/%d (absents : %s)" % [m, _affiches(nature, m), nature.groupes[m].reperes.size(),
				nature.groupes[m].absents.keys().map(func(rang: int) -> String:
					return "%d en %s" % [rang, nature.repere(m, rang).origin.snappedf(0.1)])])


func _pres(nature: Node) -> int:
	return nature.groupes.keys().filter(nature._est_un_arbre).reduce(func(somme: int, m: String) -> int:
		return somme + nature.groupes[m].niveaux[0].multimesh.visible_instance_count, 0)
