extends "res://scripts/test_chateau_cassable.gd"
## =============================================================================
## test_tour_du_chateau.gd — Au château, l'éléphant de guerre abat la tour d'un pan
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_tour_du_chateau.gd
## Le héros se cache droit derrière la tour : l'éléphant la charge jusqu'à l'abattre, et
## rien ne reste à sa place, ni debout ni en l'air. Le reste du château a son propre test
## (test_chateau_cassable.gd). Code 1 si échec.


func _tout_tester() -> void:
	_sauvegarde = root.get_node("Sauvegarde")
	_sauvegarde.actif = false
	_personnage = root.get_node("Joueur").personnage
	_sac = root.get_node("Joueur").inventaire
	root.size = Vector2i(1280, 720)
	root.get_node("Debug").ligne_notee.connect(func(ligne: String) -> void: _lignes.append(ligne))
	Catalogue.choisir_reglages(Cartes.CARTES["essai"]["reglages"])
	Catalogue.forcer_systeme(SYSTEME, true)
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)
	await _ouvrir_le_chateau()
	for nom: String in ["Mur_Sud_1", "Mur_Est_1"]:
		await _tester_l_elephant_abat_la_tour(nom)


func _tester_l_elephant_abat_la_tour(nom: String) -> void:
	print("-- Un éléphant contre la tour de %s, le héros caché derrière --" % nom)
	_mur = _chateau.murs[nom]
	_mur.reparer()
	var centre: Array = _chateau.reglages["centre"]
	var dehors := -signf(_mur.pan.to_local(Vector3(centre[0], 0.0, centre[1])).z)
	await _placer(_sol(0.0, -7.0 * dehors))
	_personnage.restaurer_tout()
	_elephant = Apparition.creer(ID)
	_elephant.position = _sol(0.0, 16.0 * dehors)
	_elephant.set_meta("poste_bulle", true)
	current_scene.add_child(_elephant)
	_fins.clear()
	_elephant.charge_finie.connect(func(resultat: String, contre: Node) -> void:
		_fins.append([resultat, str(contre.name) if contre != null else "rien", _mur.etat().duplicate()]))
	_elephant._changer_etat(_elephant.Etat.POURSUITE)
	var avant := _lignes.size()
	var tombee := await _attendre(func() -> bool:
		_personnage.restaurer_tout()
		return _mur._est_tombee(MurCassable.MILIEU), 150.0)
	_verifier(tombee >= 0.0, "%s : la tour tombe sous ses charges, en %.0f s" % [nom, tombee])
	if tombee < 0.0:
		print("   ses charges : %s" % [_fins])
		print("   il est en %s (repère du mur), état %d, charge %d" % [_mur.pan.to_local(_elephant.global_position).snappedf(0.1),
			_elephant.etat, _elephant.charge])
		print("   journal : %s" % [_lignes.slice(avant).filter(func(l: String) -> bool: return nom in l or "elephant" in l).slice(-12)])
		_elephant.free()
		_mur.reparer()
		return
	var notees := _lignes.slice(avant).filter(func(l: String) -> bool: return l.begins_with("[combat] %s, la tour : " % nom))
	_verifier(notees.size() == int(_mur.reglages["tour"]["coups"]) and "fissurée, encore" in notees[0]
		and notees[-1].begins_with("[combat] %s, la tour : écroulée, en (" % nom),
		"%s : chaque charge dans la tour a sa ligne au journal, avec l'endroit : %s" % [nom, notees.slice(-2)])
	_elephant.free()
	var melangees: Array = _mur._morceaux.keys().filter(func(maille: MeshInstance3D) -> bool:
		return range(maille.mesh.get_surface_count()).any(func(s: int) -> bool:
			return maille.get_surface_override_material(s) != maille.mesh.surface_get_material(s)))
	_verifier(melangees.is_empty(), "%s : chaque surface taillée garde sa matière (%d modèle(s) mélangé(s))" % [nom, melangees.size()])
	await _images(400)  # les blocs ont fini de tomber
	_verifier(_restes_a_la_place().is_empty(), "%s : plus rien à la place de la tour : %s" % [nom, _restes_a_la_place().slice(0, 8)])
	_mur.reparer()
	await _images(3)


# Ce qui se voit ou arrête encore quelqu'un, là où était la tour, plus haut que les blocs
# tombés : collisions, pierre du modèle, et tout autre objet du décor.
func _restes_a_la_place() -> Array:
	var restes := []
	var pied: Vector2 = _mur._tour["pied"]
	var espace := _joueur.get_world_3d().direct_space_state
	for y: float in [1.5, 4.0, 7.0, 10.0, 13.0, 16.0]:
		for x: float in [-pied.x + 0.3, 0.0, pied.x - 0.3]:
			var requete := PhysicsRayQueryParameters3D.create(_pres(x, y, pied.y + 1.0), _pres(x, y, -pied.y - 1.0))
			requete.exclude = [_joueur.get_rid()]
			var touche := espace.intersect_ray(requete)
			if not touche.is_empty():
				restes.append("collision %s en %s" % [touche["collider"].name, _mur.pan.to_local(touche["position"]).snappedf(0.1)])
	for maille: MeshInstance3D in _mur._morceaux:
		var vers: Transform3D = _mur.pan.global_transform.affine_inverse() * maille.global_transform
		var points := 0
		for point: Vector3 in maille.mesh.get_faces():
			var ici := vers * point
			if absf(ici.x) < pied.x - 0.1 and absf(ici.z) < pied.y + 1.0 and ici.y > 1.6:
				points += 1
		if points > 0:
			restes.append("%d points de %s" % [points, maille.name])
	for objet: VisualInstance3D in current_scene.find_children("*", "VisualInstance3D", true, false):
		if not objet.is_visible_in_tree() or objet is GPUParticles3D or objet is CPUParticles3D or _mur._morceaux.has(objet) \
				or objet in _mur._eboulis.values():  # ses blocs : plus bas
			continue
		var boite: AABB = objet.global_transform * objet.get_aabb()
		var ici: Vector3 = _mur.pan.to_local(boite.get_center())
		if absf(ici.x) < pied.x and absf(ici.z) < pied.y + 1.0 and ici.y > 1.6 and boite.size.length() < 30.0:
			restes.append("%s en %s" % [_mur.pan.get_path_to(objet) if _mur.pan.is_ancestor_of(objet) else objet.get_path(), ici.snappedf(0.1)])
	var blocs: MultiMeshInstance3D = _mur._eboulis.get(MurCassable.MILIEU)
	for i in blocs.multimesh.instance_count if blocs != null else 0:
		var ici: Vector3 = blocs.transform * blocs.multimesh.get_instance_transform(i).origin
		var sol: Variant = PlaceDeCombat.terrain(_mur, _mur.to_global(ici) + Vector3.UP * 0.5)
		if sol != null and _mur.to_global(ici).y - sol > 1.6:
			restes.append("bloc %d resté à %.1f m du sol, en %s" % [i, _mur.to_global(ici).y - sol, ici.snappedf(0.1)])
	return restes
