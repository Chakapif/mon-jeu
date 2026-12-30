extends SceneTree
## =============================================================================
## test_boss_final_mort.gd — La mort du Sorcier : déchiré, puis avalé
## =============================================================================
##     godot --headless --path . --fixed-fps 60 -s scripts/test_boss_final_mort.gd
## La scène seule, sans joueur ni sol : ses deux temps, sa durée, et plus aucun cube.
## Qu'elle ne coûte pas de vie, c'est test_boss_final_ossature.gd qui le vérifie.

const Mort := preload("res://scripts/boss_final/ossature/mort_du_sorcier.gd")
const SorcierSimple := preload("res://scripts/boss_final/ossature/sorcier_simple.gd")
const Fantomes := preload("res://scripts/boss_final/ossature/fantomes.gd")
const Dalle := preload("res://scripts/boss_final/ossature/dalle_neant.gd")
const ArmureBrisee := preload("res://scripts/boss_final/sorcier/armure_brisee.gd")


class FauxCombat extends Node3D:
	class Muet extends RefCounted:
		var voix := self
		func dire(_esprit: String, _quand: String, _combien: int) -> void:
			pass
	class Regles extends RefCounted:
		var poses: Array = ReglagesBossFinal.ELEMENTS.duplicate()
	var _tour := 1
	var sorcier: SorcierCombat
	var regles := Regles.new()
	var punitions := Muet.new()
	var fantomes := Fantomes.new()
	var joueurs: Array = []

	func _vivants() -> Array:
		return []

	func _attendre(secondes: float) -> void:
		await get_tree().create_timer(secondes, false).timeout


var _erreurs := 0
var _fiche: Dictionary = ReglagesBossFinal.lire("ossature")["fin"]


func _init() -> void:
	_tout.call_deferred()


func _tout() -> void:
	var monde := Node3D.new()
	root.add_child(monde)
	current_scene = monde
	await _du_debut_a_la_fin(monde)
	await _coupee(monde)
	await _les_eclats(monde)
	await _les_places(monde)
	print("test_boss_final_mort : %s" % ("OK" if _erreurs == 0 else "%d ERREURS" % _erreurs))
	quit(0 if _erreurs == 0 else 1)


func _verifier(vrai: bool, quoi: String) -> void:
	print("  [%s] %s" % ["OK" if vrai else "ERREUR", quoi])
	if not vrai:
		_erreurs += 1


func _attendre(secondes: float) -> void:
	for i in roundi(secondes * 60.0):
		await process_frame


func _un_combat(monde: Node3D) -> FauxCombat:
	var combat := FauxCombat.new()
	monde.add_child(combat)
	combat.fantomes.mannequins = true
	combat.add_child(combat.fantomes)
	for element: String in combat.regles.poses:
		combat.fantomes.ajouter(element, Vector3(8.0, 2.0, 0.0))
	combat.sorcier = SorcierSimple.new()
	combat.add_child(combat.sorcier)
	combat.sorcier.personnage.definir_pv_max(1000)
	combat.sorcier.personnage.definir_pv(10)
	combat.sorcier.elements = combat.regles.poses
	combat.sorcier.grandir(10.0)
	return combat


func _duree(noms: Array) -> float:
	var somme := 0.0
	for nom: String in noms:
		somme += float(_fiche[nom])
	return somme


func _cubes(ou: Node) -> int:
	var combien := 0
	for noeud in ou.find_children("*", "GeometryInstance3D", true, false):
		if (noeud is MeshInstance3D and noeud.mesh is BoxMesh) or (noeud is CPUParticles3D and noeud.mesh is BoxMesh):
			combien += 1
	return combien


func _du_debut_a_la_fin(monde: Node3D) -> void:
	var combat := _un_combat(monde)
	var scene := Mort.new(combat)
	combat.add_child(scene)
	var journal: Array[String] = []
	var debug := root.get_node_or_null("Debug")
	if debug != null:
		debug.ligne_notee.connect(func(ligne: String) -> void: journal.append(ligne))
	var fini := [false, 0]
	var debut := Engine.get_process_frames()
	var lancer := func() -> void:
		fini[0] = await scene.jouer()
		fini[1] = Engine.get_process_frames() - debut
	lancer.call()
	var avant := _duree(["genoux_s", "vol_s", "souffle_s"]) + 5.0 * float(_fiche["arrivee_s"])
	await _attendre(avant - 0.05)
	var armure: ArmureBrisee = scene._armure
	_verifier(armure != null and armure._plaques.is_empty(), "les cinq sont autour de lui, son armure est encore entière")
	_les_forces(combat, scene)
	await _attendre(5.0 * float(_fiche["dechire_s"]) + 0.05)
	_verifier(armure._plaques.size() == combat.sorcier.apparence._fiche["mort"]["morceaux"].size(), "son armure est en morceaux")
	_verifier(scene.forces.values().all(func(force: Variant) -> bool: return not is_instance_valid(force) or not force.is_processing()), "toutes sont entrées en lui")
	_verifier(Array(armure._depuis).all(func(s: float) -> bool: return s > 0.0), "les cinq l'ont déchiré, l'un après l'autre : %s" % armure._depuis)
	_des_morceaux(armure)
	_verifier(scene._dechirures.size() == 5 and _cubes(combat) == 0, "cinq matières, plus aucun cube")
	_verifier(combat.sorcier.personnage.obtenir_pv() > 0, "il n'est pas encore mort")
	await _attendre(float(_fiche["suspens_s"]) + float(_fiche["sphere_s"]) * 0.6)
	_verifier(scene._sphere != null and _noir(scene) > 0.8, "la sphère noire est ouverte (%.2f m)" % _noir(scene))
	# Jusqu'à son éclat : chaque attente du jeu peut durer une image de plus.
	var noir := _noir(scene)
	for i in 120:
		if scene._sphere.age >= 0.0:
			break
		noir = _noir(scene)
		await process_frame
	_verifier(is_equal_approx(armure._plaques[0].get_shader_parameter("avale"), 1.0) and noir < 0.05, "elle a tout avalé, et se referme (%.2f m)" % noir)
	await _attendre(float(_fiche["eclat_s"]) * 0.5)
	_verifier(combat.sorcier.personnage.obtenir_pv() == 0 and not combat.sorcier.visible, "il est mort, il ne reste rien")
	await _attendre(float(_fiche["eclat_s"]) + 0.5)
	var total := float(fini[1]) / 60.0 + _duree(["blanc_s", "eclaircit_s"])
	_verifier(fini[0] and total >= 10.0 and total <= 15.0, "du dernier coup au coffre : %.1f s" % total)
	var dits := ["à genoux", "la force", "entre en lui", "la sphère du vide", "le vide l'a avalé", "l'écran devient blanc"].filter(
		func(mot: String) -> bool: return journal.any(func(ligne: String) -> bool: return mot in ligne))
	_verifier(debug != null and dits.size() == 6 and journal.filter(func(ligne: String) -> bool: return "fin : la force" in ligne).size() == 5,
		"au journal, chaque temps de sa mort (%d lignes « fin »)" % journal.filter(func(ligne: String) -> bool: return "fin : " in ligne).size())
	scene.eclaircir()
	await _attendre(_duree(["blanc_s", "eclaircit_s"]) + 0.2)
	_verifier(not is_instance_valid(scene), "l'image revenue, la scène s'efface")
	combat.queue_free()
	await _attendre(0.1)


# Cinq forces sans corps : aucun ancien gardien ne se montre. Chacune est à sa place, du côté
# qu'elle va arracher.
func _les_forces(combat: FauxCombat, scene: Node) -> void:
	var pied: Vector3 = combat.sorcier.global_position
	var mal: Array[String] = []
	for element: String in combat.regles.poses:
		_verifier(not combat.fantomes.de(element).visible, "%s : son ancien gardien ne se montre pas" % element)
		var force: Mort.Force = scene.forces[element]
		var place: Vector3 = force._place - pied
		if force.global_position.distance_to(force._place) > 2.5:
			mal.append("%s à %.1f m de sa place" % [element, force.global_position.distance_to(force._place)])
		var de_lui: Vector3 = scene._armure.lieu(element) - scene._armure.coeur()
		if element in ["foudre", "eau"] and de_lui.slide(Vector3.UP).dot(place.slide(Vector3.UP)) <= 0.0:
			mal.append("%s du mauvais côté" % element)
	_verifier(mal.is_empty(), "chaque force est à sa place, de son côté %s" % [mal])


func _noir(scene: Node) -> float:
	return scene._sphere._coeur.material_override.get_shader_parameter("taille")


# L'armure découpée est bien la sienne : rien de perdu, et chaque esprit en a sa part.
func _des_morceaux(armure: ArmureBrisee) -> void:
	for i in armure._mailles.size():
		var maille := armure._mailles[i]
		var plaques := armure.get_child(i) as MeshInstance3D
		var tableaux := plaques.mesh.surface_get_arrays(0)
		var rangs: PackedInt32Array = tableaux[Mesh.ARRAY_INDEX]
		var entiere: PackedInt32Array = maille.mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX]
		var milieux: PackedFloat32Array = tableaux[Mesh.ARRAY_CUSTOM0]
		var departs: PackedFloat32Array = tableaux[Mesh.ARRAY_CUSTOM1]
		var morceaux := {}
		var parts := {}
		var coupes := 0
		for t in range(0, rangs.size(), 3):
			var lui := milieux[rangs[t] * 4 + 3]
			morceaux[lui] = true
			parts[roundi(departs[rangs[t] * 4 + 3])] = true
			if milieux[rangs[t + 1] * 4 + 3] != lui or milieux[rangs[t + 2] * 4 + 3] != lui:
				coupes += 1
		_verifier(rangs.size() == entiere.size() and coupes == 0, "%s : %d triangles en %d morceaux, aucun de déchiré" % [maille.name, rangs.size() / 3.0, morceaux.size()])
		if maille.name == "armure":
			_verifier(parts.size() == 5, "chaque esprit emporte une part de l'armure (%s)" % [parts.keys()])
		_verifier(tableaux[Mesh.ARRAY_TEX_UV2] != null, "%s : ses fissures restent à leur place" % maille.name)


# Le combat s'arrête au milieu : la scène aussi, sans rien laisser.
func _coupee(monde: Node3D) -> void:
	var combat := _un_combat(monde)
	var scene := Mort.new(combat)
	combat.add_child(scene)
	var rendu := [true]
	var lancer := func() -> void:
		rendu[0] = await scene.jouer()
	lancer.call()
	await _attendre(_duree(["genoux_s", "vol_s", "souffle_s"]) + 5.0 * float(_fiche["arrivee_s"]) + 1.5)
	combat._tour += 1
	await _attendre(1.0)
	_verifier(rendu[0] == false and not is_instance_valid(scene), "le combat s'arrête : la scène aussi")
	combat.queue_free()
	await _attendre(0.1)


func _les_eclats(monde: Node3D) -> void:
	var dalle := Dalle.new()
	monde.add_child(dalle)
	for element: String in ReglagesBossFinal.ELEMENTS:
		dalle.poser(element)
	await _attendre(0.5)
	for element: String in ReglagesBossFinal.ELEMENTS:
		var secteur: Node3D = dalle._secteurs[element]
		_verifier(secteur.find_children("Eclats*", "CPUParticles3D", true, false).size() == 2 and _cubes(secteur) == 0, "%s : au bord de la dalle, des éclats de sa matière" % element)
	var eclats := EclatsElement.jaillir(monde, "eau", Vector3.ZERO, 3.0, EclatsElement.SANS_FIN)
	await _attendre(1.0)
	var loin := 0.0
	for i in eclats.multimesh.instance_count:
		loin = maxf(loin, eclats._place_de(i).origin.length())  # sans écran, un MultiMesh ne rend pas ses places
	_verifier(loin > 1.5 and loin <= 3.05, "ils partent jusqu'où on l'a dit (%.1f m)" % loin)
	eclats.avaler(Vector3(0.0, 5.0, 0.0), 1.0)
	await _attendre(0.1)
	var reste := 0.0
	for i in eclats.multimesh.instance_count:
		reste = maxf(reste, eclats._place_de(i).basis.get_scale().length())
	_verifier(reste < 0.02, "la sphère n'en laisse aucun")
	var brefs := EclatsElement.jaillir(monde, "neant", Vector3.ZERO, 3.0, 0.5)
	await _attendre(0.7)
	_verifier(not is_instance_valid(brefs), "les éclats d'un choc s'effacent d'eux-mêmes")
	dalle.queue_free()
	eclats.queue_free()
	await _attendre(0.1)


# Le joueur regarde le Sorcier, de près ou de loin, de face ou de dos : les cinq forces sont à
# l'écran, et aucune n'en cache une autre, ni le Sorcier.
func _les_places(monde: Node3D) -> void:
	var joueur: Node3D = load("res://scenes/player.tscn").instantiate()
	monde.add_child(joueur)
	var camera := Camera3D.new()
	monde.add_child(camera)
	camera.fov = (joueur.camera_rig.spring_arm.get_node("Camera3D") as Camera3D).fov
	for distance: float in [9.0, 15.0, 25.0]:
		for droite: float in [-1.0, 1.0]:
			camera.look_at_from_position(Vector3(0.0, 3.0, distance), Vector3(0.0, 4.0, 0.0))
			await process_frame
			var a_l_ecran := true
			var ecart := INF
			var places: Array[Vector3] = [camera.global_transform.affine_inverse() * (Vector3.UP * float(_fiche["taille_m"]) / 2.0)]  # lui
			for element: String in ReglagesBossFinal.ELEMENTS:
				var milieu := Mort.place(element, Vector3.FORWARD, droite, _fiche)
				for bord: float in [-2.2, 2.2]:
					a_l_ecran = a_l_ecran and camera.is_position_in_frustum(milieu + Vector3.UP * bord)
				var vu := camera.global_transform.affine_inverse() * milieu
				for autre in places:
					# À la distance du plus proche des deux : ce qui les sépare aux yeux du joueur.
					var pres := minf(-vu.z, -autre.z)
					ecart = minf(ecart, (Vector2(vu.x, vu.y) / -vu.z - Vector2(autre.x, autre.y) / -autre.z).length() * pres)
				places.append(vu)
			_verifier(a_l_ecran and ecart > 3.0,
				"vues à %d m : toutes à l'écran, à %.1f m au moins l'une de l'autre et du Sorcier, pour l'œil" % [distance, ecart])
	camera.free()
	joueur.queue_free()
	await _attendre(0.1)
