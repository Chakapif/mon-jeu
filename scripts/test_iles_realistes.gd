extends SceneTree
## =============================================================================
## test_iles_realistes.gd — Le décor réaliste des îles : le dessin change, rien d'autre
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_iles_realistes.gd
## Mêmes places et mêmes obstacles avec et sans ; ce que l'on voit suit ce que l'on touche ;
## la carte de jeu et Jeanzantest gardent l'ancien dessin.

const Cartes := preload("res://scripts/cartes.gd")
const SYSTEME := "iles_realistes"

var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _ouvrir(carte: String) -> Node:
	var avant := current_scene
	Catalogue.choisir_reglages(Cartes.CARTES[carte]["reglages"])
	change_scene_to_file(Cartes.CARTES[carte]["scene"])
	for i in 600:
		await process_frame
		if current_scene != null and current_scene != avant \
				and current_scene.scene_file_path == Cartes.CARTES[carte]["scene"]:
			break
	for i in 10:
		await physics_frame
	return current_scene


## Des îles neuves, seules dans un monde vide.
func _iles_neuves(monde: Node, regler := Callable()) -> Node3D:
	var iles: Node3D = load("res://scenes/essais/iles_volantes.tscn").instantiate()
	iles.au_chargement = true
	if regler.is_valid():
		regler.call(iles)
	monde.add_child(iles)
	for i in 600:
		if iles.presentes:
			break
		await physics_frame
	await physics_frame
	return iles


## Tout ce que l'on touche, et ce que le jeu lit : formes, places, repères, zones.
func _solide(iles: Node3D) -> Array:
	var liste := []
	for n: Node in iles.find_children("*", "CollisionShape3D", true, false):
		var forme: Shape3D = n.shape
		var mesures := []
		if forme is ConcavePolygonShape3D:
			mesures = [hash(forme.get_faces())]
		elif forme is ConvexPolygonShape3D:
			mesures = [hash(forme.points)]
		elif forme is BoxShape3D:
			mesures = [forme.size]
		elif forme is SphereShape3D:
			mesures = [forme.radius]
		else:
			mesures = [forme.radius, forme.height]
		liste.append([forme.get_class(), mesures, n.global_transform])
	for n: Node in iles.find_children("*", "Marker3D", true, false):
		liste.append([String(n.name), n.global_transform])
	liste.append([iles.trajets, iles.plantations])
	return liste


func _lancer() -> void:
	print("=== Îles réalistes ===")
	var monde := Node3D.new()
	root.add_child(monde)
	Catalogue.choisir_reglages("essai")
	_verifier(Catalogue.systeme_actif(SYSTEME), "carte d'essai : décor réaliste allumé")

	var journal: Array[String] = []
	root.get_node("Debug").ligne_notee.connect(func(ligne: String) -> void: journal.append(ligne))
	var neuves := await _iles_neuves(monde)
	_verifier(journal.filter(func(l: String) -> bool: return "décor réaliste posé" in l).size() == 1,
		"journal de partie : une seule ligne pour le décor posé")
	_verifier(neuves._decor != null, "la disposition est celle des modèles")
	var solide := _solide(neuves)
	_la_roche_suit_la_forme(neuves)
	_les_ponts_suivent_les_trajets(neuves)
	_la_vegetation(neuves)
	await _le_tremplin(neuves)
	_la_barriere(neuves)
	neuves.free()

	Catalogue.forcer_systeme(SYSTEME, false)
	var anciennes := await _iles_neuves(monde)
	_verifier(anciennes._decor == null and anciennes.get_node_or_null("BrumeDesIles") == null, "système éteint : l'ancien dessin")
	_verifier(_solide(anciennes) == solide, "avec et sans : les mêmes %d obstacles et repères, aux mêmes places" % solide.size())
	_ancien_tremplin(anciennes, "système éteint")
	anciennes.free()
	Catalogue.revenir_aux_differences()
	Catalogue.choisir_reglages("essai")

	var deplacees := await _iles_neuves(monde, func(iles: Node3D) -> void: iles.positions[1].x += 3.0)
	_verifier(deplacees._decor == null and deplacees.presentes, "une île déplacée dans la scène : l'ancien dessin, sans erreur")
	_verifier(journal.any(func(l: String) -> bool: return "disposition changée" in l), "journal de partie : l'ancien dessin est signalé")
	deplacees.free()
	monde.free()

	for carte: String in ["jeu", "jeanzantest"]:
		var scene := await _ouvrir(carte)
		_verifier(not Catalogue.systeme_actif(SYSTEME), "%s : système éteint" % carte)
		var iles := scene.get_node_or_null("Essais/IlesVolantes")
		_verifier(iles == null or iles._decor == null, "%s : les îles gardent leur ancien dessin" % carte)
		var tremplins := get_nodes_in_group("tremplin")
		_verifier(tremplins.all(func(t: Node) -> bool: return t._decor == null and t.get_node("Anneau").visible),
			"%s : %d tremplin(s), toujours l'anneau" % [carte, tremplins.size()])

	print("\n%s" % ("TOUT EST OK" if _echecs == 0 else "%d ECHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


## Le dessus dessiné est à la hauteur du sol, et la roche ne s'éloigne pas de ce que l'on touche.
func _la_roche_suit_la_forme(iles: Node3D) -> void:
	var fautes := []
	for i in iles.positions.size():
		var noeud: MeshInstance3D = iles.get_node("Ile%d" % (i + 1))
		var milieu: Vector3 = iles.centre(i)
		var rayon: float = iles.positions[i].w
		var boite := noeud.mesh.get_aabb()
		if absf(boite.end.y - milieu.y) > 0.03:
			fautes.append("île %d : dessus à %.2f m du sol" % [i + 1, boite.end.y - milieu.y])
		if noeud.transform != Transform3D.IDENTITY or noeud.material_override != null:
			fautes.append("île %d : la mise en scène ne saurait plus la copier" % (i + 1))
		var dessus := noeud.mesh.generate_triangle_mesh()
		for k in 60:
			var d := Vector3(cos(k * 2.4), 0, sin(k * 2.4)) * (rayon - 0.4) * sqrt((k + 0.5) / 60.0)
			var touche := dessus.intersect_ray(milieu + d + Vector3.UP * 3.0, Vector3.DOWN)
			# 0,2 m : le lit des ruisseaux, creusé dans le dessin seulement.
			if touche.is_empty() or absf(touche["position"].y - milieu.y) > 0.22:
				fautes.append("île %d : pas de sol dessiné en %s" % [i + 1, d])
	_verifier(fautes.is_empty(), "les îles : le sol dessiné est celui que l'on touche %s" % [fautes])


func _les_ponts_suivent_les_trajets(iles: Node3D) -> void:
	var ponts: MeshInstance3D = iles.get_node("Ponts")
	var modeles: Array = [ponts] + ponts.find_children("Passage*", "MeshInstance3D", false, false)
	var fautes := []
	for t in iles.trajets.size():
		var formes: TriangleMesh = modeles[t].mesh.generate_triangle_mesh()
		var a: Vector3 = iles.trajets[t][1]
		var b: Vector3 = iles.trajets[t][2]
		var avant := (b - a).normalized()
		var cote := avant.cross(Vector3.UP).normalized()
		var trous := 0
		for k in range(1, 40):
			var p := a.lerp(b, k / 40.0)
			if p.y < 0.5:
				continue
			for x: float in [-1.6, 0.0, 1.6]:
				# Un pied, pas un point : entre deux planches il y a un jour de 12 cm.
				var porte := false
				var faux := false
				for pas: float in [-0.15, 0.0, 0.15]:
					var q := p + avant * pas
					var touche := formes.intersect_ray(q + cote * x + Vector3.UP * 2.0, Vector3.DOWN)
					if not touche.is_empty():
						porte = true
						faux = faux or absf(touche["position"].y - q.y) > 0.3
				# Une planche peut manquer d'un bout ; le sol, jamais plus de 0,3 m plus bas.
				trous += int(faux or not porte)
		if trous > 6:
			fautes.append("passage %d : %d trous" % [t, trous])
	_verifier(modeles.size() == iles.trajets.size() and fautes.is_empty(), "l'escalier et les ponts : on marche sur ce que l'on voit %s" % [fautes])


func _la_vegetation(iles: Node3D) -> void:
	var fautes := []
	var plantes := 0
	var morts := 0
	for ancien: String in iles.plantations:
		var parent: Node = iles.get_node("Iles_" + ancien)
		var suivant := 0
		for k in iles.plantations[ancien].size():
			plantes += 1
			var ici: Vector3 = iles.plantations[ancien][k].origin
			var debut := suivant
			var vu_a := {}
			while suivant < parent.get_child_count() and parent.get_child(suivant).position.is_equal_approx(ici):
				var noeud: MeshInstance3D = parent.get_child(suivant)
				if noeud.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
					vu_a[noeud.visibility_range_begin] = noeud.visibility_range_end
				suivant += 1
			morts += int(suivant - debut == 3)
			if ancien.begins_with("Tree") and not _toujours_visible(vu_a) or suivant == debut:
				fautes.append("%s %d" % [ancien, k])
		if suivant != parent.get_child_count():
			fautes.append(ancien)
	_verifier(plantes > 0 and morts > 0 and fautes.is_empty(), "%d plantes aux places des anciennes, dont %d arbres morts, visibles à toute distance %s" % [plantes, morts, fautes])


## Les versions d'un arbre se suivent sans trou : chacune commence où finit la précédente.
func _toujours_visible(vu_a: Dictionary) -> bool:
	var a := 0.0
	for i in vu_a.size():
		if not vu_a.has(a):
			return false
		a = vu_a[a]
	return a == 0.0


func _le_tremplin(iles: Node3D) -> void:
	var tremplin: Area3D = iles.find_children("*", "Area3D", true, false).filter(
		func(n: Node) -> bool: return n.is_in_group("tremplin"))[0]
	var decor: Node3D = tremplin._decor
	_verifier(decor != null and not tremplin.get_node("Anneau").visible, "tremplin : plus d'anneau lumineux")
	_verifier(decor.find_children("*", "CollisionObject3D", true, false).is_empty(), "tremplin : son dessin n'arrête personne")
	_verifier(decor.get_node("Colonne").visible and decor.get_node("Feuilles").visible, "tremplin allumé : le souffle monte")
	tremplin.eteint = true
	_verifier(not decor.get_node("Colonne").visible and not decor.get_node("Feuilles").visible, "tremplin éteint : plus rien ne monte")
	tremplin.eteint = false
	_verifier(decor.get_node("Colonne").visible and decor.get_node("Feuilles").visible, "tremplin rallumé : le souffle revient")
	for version: String in ["a", "b"]:
		var autre: Node3D = load("res://scripts/tremplin_decor.gd").new()
		autre.version = version
		iles.add_child(autre)
		await process_frame
		var taille: AABB = autre.get_node("Modele").mesh.get_aabb()
		_verifier(taille.size.x > 3.0 and taille.position.y > -0.8, "tremplin, version %s : dessinée (%.1f m de haut)" % [version, taille.end.y])
		autre.free()


func _ancien_tremplin(iles: Node3D, quand: String) -> void:
	for n: Node in iles.find_children("*", "Area3D", true, false):
		if n.is_in_group("tremplin"):
			_verifier(n._decor == null and n.get_node("Anneau").visible, "%s : le tremplin garde son anneau" % quand)


## Le dessin ferme le passage d'un pilier à l'autre, sans dépasser ; le mur invisible, lui, reste entier.
func _la_barriere(iles: Node3D) -> void:
	var gardiens := iles.get_node_or_null("Gardiens")
	_verifier(gardiens != null, "les gardiens sont là")
	if gardiens == null:
		return
	var barriere: Node3D = gardiens.barrieres.values()[0][0]
	var dessin := barriere.get_node_or_null("Foudre")
	_verifier(dessin != null and barriere._eclairs.get_surface_count() == 0, "la barrière est faite de vrais éclairs")
	if dessin != null:
		var voile: AABB = dessin.get_node("Voile").mesh.get_aabb()
		_verifier(voile.size.x >= iles.LARGEUR and voile.end.y >= 3.0 and voile.position.y <= 0.0,
			"son voile ferme le passage : %.1f m de large, %.1f m de haut" % [voile.size.x, voile.end.y])
		_verifier(voile.end.x <= 2.76 and voile.end.y <= 4.65, "il ne dépasse ni les piliers ni leur tige")
	_verifier(barriere._murs[0].shape.size.y == barriere.hauteur, "le mur invisible garde sa hauteur")
	_verifier(barriere.fermee and barriere.visible, "fermée, on la voit")
	barriere.ouvrir(true)
	_verifier(not barriere.visible, "ouverte, elle disparaît")
