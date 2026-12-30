extends SceneTree
## =============================================================================
## test_habits_maison.gd — La maison et le canon réalistes : la carte d'essai seule
## =============================================================================
## Les autres cartes gardent leurs modèles ; sur la carte d'essai, seule l'allure
## change : mêmes corps, mêmes places, et une maison enregistrée se recharge.
##   godot --headless --path . -s res://scripts/test_habits_maison.gd

const Cartes := preload("res://scripts/cartes.gd")
const Plan := preload("res://scripts/plan_maison.gd")
const Maison := preload("res://scripts/maison.gd")
const Habits := preload("res://scripts/habits_maison.gd")
const CASES := [Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0), Vector2i(0, 1), Vector2i(1, 1)]
const SYSTEMES := ["maison_realiste", "canon_realiste"]
## Ce qu'un modèle peut dépasser de la place d'un mur, de chaque côté (m).
const DEBORD := 0.12
const TRIANGLES_MAX := 4500

var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _lancer() -> void:
	await process_frame
	_tester_les_autres_cartes()
	Catalogue.choisir_reglages(Cartes.CARTES["essai"]["reglages"])
	_verifier(SYSTEMES.all(func(s: String) -> bool: return Catalogue.systeme_actif(s)), "allumés sur la carte d'essai")
	var reglages: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Habits.REGLAGES))
	_verifier(reglages["ensembles"].has(reglages["ensemble"]), "l'ensemble montré existe : %s" % reglages["ensemble"])
	var avant := _monter(null)
	for ensemble: String in reglages["ensembles"]:
		_tester_un_ensemble(ensemble, Habits.new(reglages, ensemble), avant)
	avant.free()
	_tester_la_sauvegarde()
	_tester_le_canon()
	print("\n%s" % ("TOUT EST OK" if _echecs == 0 else "%d ECHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


# Une maison en L : cinq cases, une porte, des murs partout ailleurs, un toit.
func _plan() -> RefCounted:
	var plan := Plan.new()
	for case: Vector2i in CASES:
		plan.pieces[Plan.sol(case)] = {"piece": "sol", "tour": 0, "y": 1.0, "bas": 0.4}
		plan.pieces[Plan.toit(case)] = {"piece": "toit", "tour": 0}
	for case: Vector2i in CASES:
		for cote: Vector2i in Plan.VOISINES:
			if not (case + cote) in CASES:
				var ou: Vector3i = Plan.bord(case, cote)
				var piece := "porte" if case == Vector2i.ZERO and cote == Vector2i.LEFT else "mur"
				plan.pieces[ou] = {"piece": piece, "tour": plan.dehors(ou)}
	return plan


func _monter(habits: RefCounted) -> Node3D:
	var maison: Node3D = Maison.new()
	maison.habits = habits
	maison.plan = _plan()
	maison.process_mode = Node.PROCESS_MODE_DISABLED
	root.add_child(maison)
	return maison


# Tout ce qui arrête quelqu'un : forme, taille, place, calque.
func _corps(racine: Node3D) -> Array:
	var liste := []
	for forme: CollisionShape3D in racine.find_children("*", "CollisionShape3D", true, false):
		var corps := forme.get_parent() as CollisionObject3D
		if corps is Area3D:
			continue  # la zone où l'on clique le battant a la taille du battant
		var taille: Variant = forme.shape.get_debug_mesh().get_aabb()
		liste.append("%s %s %s %d" % [forme.shape.get_class(), (forme.global_transform.origin * 1000.0).round(),
			(taille.size * 1000.0).round(), corps.collision_layer])
	liste.sort()
	return liste


func _tester_les_autres_cartes() -> void:
	print("\n-- Les autres cartes ne changent pas --")
	for carte: String in Cartes.CARTES:
		var reglages: String = Cartes.CARTES[carte]["reglages"]
		if reglages == "essai" or reglages.begins_with("essai+mondes/"):
			continue  # la carte d'essai, et le grand siège qui en prend les réglages
		Catalogue.choisir_reglages(Cartes.CARTES[carte]["reglages"])
		_verifier(not SYSTEMES.any(func(s: String) -> bool: return Catalogue.systeme_actif(s)) and Habits.choisir() == null,
			"%s : les deux systèmes sont éteints" % carte)
		var maison: Node3D = Maison.new()
		root.add_child(maison)
		_verifier(maison.habits == null and maison._dessins.keys() == [Maison.SOL, Maison.MUR, Maison.MUR_PORTE, Maison.CADRE, Maison.POTEAU],
			"%s : la maison garde le kit d'origine" % carte)
		maison.free()
		var canon: Node3D = load("res://scenes/canon.tscn").instantiate()
		root.add_child(canon)
		_verifier(canon._habits == null and canon.get_node("Tourelle/Fut/Modele").visible and canon.get_node("Tourelle").get_child_count() == 1,
			"%s : le canon garde son modèle" % carte)
		canon.free()


func _tester_un_ensemble(nom: String, habits: RefCounted, avant: Node3D) -> void:
	print("\n-- %s --" % habits.fiche["nom"])
	var maison := _monter(habits)
	_verifier(_corps(maison) == _corps(avant) and not _corps(avant).is_empty(), "mêmes corps, aux mêmes places (%d)" % _corps(avant).size())
	var murs := 0
	var total := 0
	for modele: String in habits.modeles():
		var maille: Mesh = habits.maillage(modele)
		var triangles := 0
		var habille := true
		for i in maille.get_surface_count():
			triangles += maille.surface_get_array_index_len(i) / 3
			habille = habille and maille.surface_get_material(i) in habits._matieres.values()
		var boite := maille.get_aabb()
		var nombre: int = maison._dessins[modele].multimesh.instance_count
		total += triangles * nombre
		_verifier(habille and triangles <= TRIANGLES_MAX, "%s : %d triangles, posé %d fois" % [modele, triangles, nombre])
		if modele in habits.fiche["mur"] or modele == habits.fiche["porte"]:
			murs += nombre if modele != habits.fiche["porte"] else 0
			var place := AABB(Vector3(-Plan.CASE / 2.0, 0.0, -Maison.EPAISSEUR_MUR), Vector3(Plan.CASE, Maison.HAUT_MUR, Maison.EPAISSEUR_MUR))
			var coeur := AABB(place.position + Vector3(0, 0, 0.1), place.size - Vector3(0, 0, 0.2))
			_verifier(place.grow(DEBORD).encloses(boite) and boite.grow(0.02).encloses(coeur),
				"%s tient dans sa place, sans jour au bord (%s)" % [modele, boite])
	_verifier(murs == avant._dessins[Maison.MUR].multimesh.instance_count, "chaque mur est dessiné une fois (%d)" % murs)
	_verifier(maison._dessins[habits.fiche["poteau"]].multimesh.instance_count == avant._dessins[Maison.POTEAU].multimesh.instance_count, "autant de poteaux")
	var portes: int = maison._dessins[habits.fiche["porte"]].multimesh.instance_count
	_verifier(portes > 0 and maison.find_children("Lanterne*", "MeshInstance3D", true, false).size() == portes, "une lanterne par porte (%d)" % portes)
	var toit: Mesh = maison._toit.mesh
	var vieux: AABB = avant._toit.mesh.get_aabb()
	# Le chaume a une épaisseur et des pailles, sous la surface où l'on marche.
	var pend: float = float(habits.toit["epaisseur"]) + float(habits.toit["frange"])
	var permise := vieux.grow(0.12).expand(vieux.position + Vector3.DOWN * maxf(pend, 0.12))
	_verifier(toit.get_surface_count() == 3 and absf(toit.get_aabb().end.y - vieux.end.y) < 0.12 and permise.encloses(toit.get_aabb()),
		"le toit suit celui où l'on marche (%s, avant %s)" % [toit.get_aabb(), vieux])
	_verifier(habits._lignes.values().all(func(l: MultiMeshInstance3D) -> bool: return l.multimesh.instance_count > 0), "le faîte est posé %s" % [
		habits._lignes.keys().map(func(m: String) -> String: return "%s : %d" % [m, habits._lignes[m].multimesh.instance_count])])
	print("        maison de %d cases : %d triangles de pièces" % [CASES.size(), total])
	# Reprendre le toit l'efface, le reposer le ramène.
	var toits := {}
	for case: Vector2i in CASES:
		toits[Plan.toit(case)] = maison.plan.pieces[Plan.toit(case)]
		maison.plan.pieces.erase(Plan.toit(case))
	maison.redessiner()
	_verifier((maison._toit.mesh == null or maison._toit.mesh.get_surface_count() == 0)
		and habits._lignes.values().all(func(l: MultiMeshInstance3D) -> bool: return l.multimesh.instance_count == 0), "sans toit, plus de faîte non plus")
	maison.plan.pieces.merge(toits)
	maison.redessiner()
	_verifier(maison._toit.mesh.get_surface_count() == 3, "le toit revient")
	maison.free()


# Ce que la sauvegarde écrit ne parle pas de modèles : une ancienne maison se rhabille.
func _tester_la_sauvegarde() -> void:
	print("\n-- Une maison enregistrée --")
	var texte := JSON.stringify(_plan().vers_liste())
	var maison: Node3D = Maison.new()
	_verifier(maison.plan.lire(JSON.parse_string(texte)) == 0, "l'ancienne maison se relit en entier")
	root.add_child(maison)
	_verifier(maison.habits != null and not maison._dessins.has(Maison.MUR) and maison._toit.mesh.get_surface_count() == 3
		and maison.plan.pieces == _plan().pieces, "elle porte les nouveaux habits, pièce pour pièce")
	maison.free()


func _tester_le_canon() -> void:
	print("\n-- Le canon --")
	Catalogue.forcer_systeme("canon_realiste", false)
	var avant: Node3D = load("res://scenes/canon.tscn").instantiate()
	root.add_child(avant)
	Catalogue.forcer_systeme("canon_realiste", true)
	var canon: Node3D = load("res://scenes/canon.tscn").instantiate()
	root.add_child(canon)
	_verifier(canon._habits != null and not canon.get_node("Tourelle/Fut/Modele").visible, "le nouveau canon est posé, l'ancien est caché")
	_verifier(_corps(canon) == _corps(avant) and canon.reglages == avant.reglages, "même corps, mêmes réglages")
	for angle: float in [5.0, 40.0, 65.0]:
		for c: Node3D in [avant, canon]:
			c.angle = angle
			c._orienter()
		var ecart: float = canon._bouche.global_position.distance_to(canon._habits.get_node("Fut/Bouche").global_position)
		_verifier(canon._bouche.global_position.is_equal_approx(avant._bouche.global_position) and ecart < 0.6,
			"à %d°, le héros part du même point, à %.2f m de la bouche dessinée" % [int(angle), ecart])
	var nus: Array = canon._habits.find_children("*", "MeshInstance3D", true, false).filter(func(m: MeshInstance3D) -> bool:
		return range(m.mesh.get_surface_count()).any(func(i: int) -> bool: return m.get_surface_override_material(i) == null))
	_verifier(nus.is_empty(), "chaque morceau a sa matière %s" % [nus])
	canon._habits.tirer()
	_verifier(canon._habits.get_node("Fut/Bouche").get_children().all(func(p: CPUParticles3D) -> bool: return p.emitting and p.mesh is QuadMesh),
		"le tir crache feu, étincelles et fumée, sans boules ni cubes")
	avant.free()
	canon.free()
