extends SceneTree
## =============================================================================
## test_phare_modele.gd — Le phare aux deux étages choisi le 30/12, sur la vraie carte d'essai
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_phare_modele.gd
## Le modèle est là, l'ancienne tour en formes simples ne se voit plus, et rien ne change au jeu :
## chaque pan, la dalle, la rampe et son parapet portent comme avant. La montée jusqu'au feu,
## c'est test_histoire_acte1b. Code 1 si échec.

const Cartes := preload("res://scripts/cartes.gd")

var _echecs := 0
var _lignes: Array[String] = []


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print("[OK]    " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _lancer() -> void:
	Catalogue.choisir_reglages("essai")
	root.get_node("Sauvegarde").actif = false
	root.get_node("Debug").ligne_notee.connect(func(t: String) -> void: _lignes.append(t))
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	for i in 900:
		await process_frame
		if i > 10 and current_scene != null and current_scene.is_node_ready():
			break
	var acte: Node = current_scene.get_node_or_null("LieuxActe1b")
	for i in 300:
		if acte != null and acte.pret:
			break
		await process_frame
	_verifier(acte != null and acte.pret, "les lieux des quêtes 4 à 6 sont posés")
	if acte != null and acte.pret:
		_tester_le_phare(acte.phare)
		await _tester_le_dessous_de_la_rampe(acte.phare)
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


# Les points dessinés de [param corps] (son repère) à partir de [param y] mètres.
func _points_du_haut(corps: Node, y: float) -> Array[Vector3]:
	var hauts: Array[Vector3] = []
	for n: Node in corps.get_children():
		if n is MeshInstance3D and n.mesh != null:
			for s in n.mesh.get_surface_count():
				for point: Vector3 in n.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]:
					var ici: Vector3 = n.transform * point
					if ici.y >= y:
						hauts.append(ici)
	return hauts


# Sous la rampe, on tient debout ou on n'entre pas : à 1,7 m du sol, la taille du héros, il y
# entrait en marchant et n'en sortait plus, ni en sautant ni au dash (31/12, quête 4).
func _tester_le_dessous_de_la_rampe(phare: Node3D) -> void:
	print("-- sous la rampe --")
	for i in 3:
		await physics_frame
	var fiche: Dictionary = phare.reglages["rampe"]
	var rampe: Node = phare.get_node("Rampe")
	var espace: PhysicsDirectSpaceState3D = phare.get_world_3d().direct_space_state
	var basses: PackedStringArray = []
	var pleines := 0
	var hautes := 0
	for degre in range(0, 360, 3):
		for ecart: float in [-0.5, 0.0, 0.5]:
			var a := deg_to_rad(degre)
			var au_plan := Vector3(cos(a), 0.0, sin(a)) * (float(fiche["rayon_m"]) + ecart)
			# Le terrain n'est pas compté : seulement ce qui est au-dessus du pied du phare.
			var rayon := PhysicsRayQueryParameters3D.create(phare.to_global(au_plan + Vector3.UP * 0.15), phare.to_global(au_plan + Vector3.UP * 7.0))
			rayon.hit_from_inside = true
			var exclus: Array[RID] = []
			var libre := INF
			for essai in 6:  # d'autres corps d'abord : on ne veut que la rampe
				rayon.exclude = exclus
				var touche := espace.intersect_ray(rayon)
				if touche.is_empty():
					break
				if touche["collider"] == rampe:
					libre = phare.to_local(touche["position"]).y
					break
				exclus.append(touche["rid"])
			if libre <= 0.35:
				pleines += 1
			elif libre >= 2.0:
				hautes += 1
			else:
				basses.append("%d° à %+.1f m : %.2f m" % [degre, ecart, libre])
	_verifier(basses.is_empty(), "nulle part entre 0,35 et 2 m sous la rampe (%d pleins, %d hauts, %d trop bas%s)" % [pleines, hautes, basses.size(),
		" : " + ", ".join(basses.slice(0, 6)) if not basses.is_empty() else ""])


func _tester_le_phare(phare: Node3D) -> void:
	print("-- le phare aux deux étages --")
	var tour: Dictionary = phare.reglages["tour"]
	var modele := phare.get_node_or_null("Modele") as Node3D
	_verifier(modele != null and modele.scene_file_path == str(tour["modele"]) and modele.is_visible_in_tree(), "le modèle choisi est posé et se voit")
	if modele == null:
		return
	var mailles := modele.find_children("*", "MeshInstance3D", true, false)
	var boite := AABB()
	for m: MeshInstance3D in mailles:
		boite = boite.merge(m.get_aabb()) if boite.size != Vector3.ZERO else m.get_aabb()
	print("    modèle : %s" % boite)
	_verifier(boite.position.y < 0.0 and boite.end.y > phare.hauteur + 3.0, "posé au sol, sa lanterne au-dessus de la dalle")
	var dehors := float(phare.reglages["rampe"]["rayon_m"]) - float(phare.reglages["rampe"]["largeur_m"]) / 2.0
	_verifier(maxf(absf(boite.position.x), boite.end.x) <= dehors and maxf(absf(boite.position.z), boite.end.z) <= dehors, "rien du modèle sur la rampe (dehors à %.2f m)" % dehors)
	var ep := float(tour["epaisseur_m"])
	var pans_vus := 0
	var peaux := 0
	var pans_portent := 0
	var corps := phare.get_node("Tour")
	# Les pièces sont réunies en un maillage par matière (phare.gd, _reunir) : on les reconnaît aux
	# coins du haut. Un pan plein va jusqu'au dehors du mur, une peau reste dedans ; un bloc a
	# douze points en haut (trois par coin).
	var milieu := float(tour["rayon_m"])
	for point: Vector3 in _points_du_haut(corps, phare.hauteur - 0.05):
		if Vector2(point.x, point.z).length() > milieu + ep / 4.0:
			pans_vus += 1
		else:
			peaux += 1
	pans_vus = ceili(pans_vus / 12.0)
	peaux = roundi(peaux / 12.0)
	for n: Node in corps.get_children():
		if n is CollisionShape3D and (n as CollisionShape3D).shape is BoxShape3D and is_equal_approx(((n as CollisionShape3D).shape as BoxShape3D).size.x, ep):
			pans_portent += 1
	_verifier(pans_vus == 0, "l'ancienne tour ne se voit plus (%d pans pleins)" % pans_vus)
	# Les deux pans qui bordent la porte sont en deux morceaux : le bas est coupé (porte.jambage_m).
	var coupes := 2 if float(phare.reglages["porte"].get("jambage_m", 0.0)) > 0.0 else 0
	_verifier(peaux == int(tour["pans"]) and pans_portent == int(tour["pans"]) + coupes, "chaque pan porte comme avant, sa face du dedans se voit (%d peaux, %d pans qui portent)" % [peaux, pans_portent])
	var anciens := 0
	for n: Node in phare.get_children():
		if n is MeshInstance3D and (n as MeshInstance3D).mesh is CylinderMesh and is_equal_approx(((n as MeshInstance3D).mesh as CylinderMesh).bottom_radius, 2.3):
			anciens += 1
		if n is MeshInstance3D and (n as MeshInstance3D).mesh is BoxMesh and is_equal_approx(((n as MeshInstance3D).mesh as BoxMesh).size.y, 2.6):
			anciens += 1
	_verifier(anciens == 0, "ni l'ancienne cage ni l'ancien toit du foyer (%d)" % anciens)
	var parapet_vu := _points_du_haut(phare.get_node("Rampe"), phare.hauteur + 0.85).size()
	var parapet_porte := 0
	for n: Node in phare.get_node("Rampe").get_children():
		if n is CollisionShape3D and (n as CollisionShape3D).shape is BoxShape3D and is_equal_approx(((n as CollisionShape3D).shape as BoxShape3D).size.x, 0.24):
			parapet_porte += 1
	_verifier(parapet_vu == 0 and parapet_porte > 10, "le parapet du jeu arrête toujours, les créneaux du modèle le montrent (%d vus, %d qui arrêtent)" % [parapet_vu, parapet_porte])
	# La rampe : des marches de la pierre du phare, plus sombre, en un seul dessin avec son socle,
	# son palier et son rebord (le parapet ne se voit pas : le modèle a ses créneaux).
	var vues: Array = phare.get_node("Rampe").get_children().filter(func(n: Node) -> bool: return n is MeshInstance3D)
	var marches := phare.get_node("Rampe").get_node_or_null("Marches") as MeshInstance3D
	var pierre_rampe := marches.material_override as StandardMaterial3D if marches != null else null
	var teinte_tour: Array = tour["pierre"]
	_verifier(vues.size() == 1 and pierre_rampe != null and pierre_rampe.albedo_texture != null
		and pierre_rampe.albedo_color.get_luminance() < Color(teinte_tour[0], teinte_tour[1], teinte_tour[2]).get_luminance(),
		"la rampe en un dessin, de pierre plus sombre que la tour (%d dessin(s))" % vues.size())
	var marches_vues := int(phare.reglages["rampe"]["marches"]) * int(phare.reglages["rampe"].get("marches_par_dalle", 2))
	# Cinq faces de deux triangles par marche, comptées dans ce qui se dessine vraiment.
	var dessines := marches.mesh.get_faces().size() / 3 if marches != null else 0
	_verifier(dessines >= marches_vues * 10, "chaque marche se voit : %d triangles dessinés pour %d marches" % [dessines, marches_vues])
	_verifier(_lignes.any(func(l: String) -> bool: return l.begins_with("[histoire] phare : la rampe en %d marches" % marches_vues)), "au journal : la rampe en %d marches" % marches_vues)
	var vasque := phare.get_node_or_null("Vasque") as MeshInstance3D
	var braises := vasque.material_override as ShaderMaterial if vasque != null else null
	_verifier(braises != null and float(braises.get_shader_parameter("feu")) == (1.0 if phare.allume else 0.0) and vasque.mesh.get_faces().size() / 3 <= 100,
		"le foyer : une vasque de charbon, ses braises %s, %d triangles" % ["luisent" if phare.allume else "froides", vasque.mesh.get_faces().size() / 3 if vasque != null else -1])
	_verifier(_lignes.any(func(l: String) -> bool: return l.begins_with("[histoire] phare : le foyer, une vasque")), "au journal : le foyer")
	_verifier(phare.get_node_or_null("Sommet") != null and phare.foyer != null and phare.get_node_or_null("PorteMuree") != null, "la dalle, le foyer et la porte murée sont là")
	_verifier(_lignes.any(func(l: String) -> bool: return l.begins_with("[histoire] phare : modèle posé, phare.glb")), "au journal : le modèle posé")
	var loin := float(tour["loin_m"])
	var leger := phare.get_node_or_null("ModeleLoin") as Node3D
	_verifier(leger != null and leger.scene_file_path == str(tour["modele_loin"]), "sa version légère est là, pour le voir de loin")
	var de_pres := mailles.all(func(m: MeshInstance3D) -> bool: return m.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF and is_equal_approx(m.visibility_range_end, loin))
	var de_loin := leger != null and leger.find_children("*", "MeshInstance3D", true, false).all(func(m: MeshInstance3D) -> bool: return m.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF and is_equal_approx(m.visibility_range_begin, loin))
	_verifier(de_pres and de_loin, "le modèle jusqu'à %.0f m, la version légère au-delà, aucun des deux ne porte d'ombre" % loin)
	var triangles_loin := 0
	if leger != null:
		for m: MeshInstance3D in leger.find_children("*", "MeshInstance3D", true, false):
			triangles_loin += m.mesh.get_faces().size() / 3
	var triangles_pres := 0
	for m: MeshInstance3D in mailles:
		triangles_pres += m.mesh.get_faces().size() / 3
	_verifier(triangles_loin > 0 and triangles_loin <= 8000 and triangles_pres <= 65000, "léger : %d triangles de près, %d de loin" % [triangles_pres, triangles_loin])
	var ombre := phare.get_node_or_null("OmbreDuModele")
	_verifier(ombre != null and ombre.get_child_count() == 2 and ombre.get_children().all(func(m: MeshInstance3D) -> bool: return m.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY),
		"son ombre portée par deux formes simples, qui ne se voient pas")
	var bougie: OmniLight3D = phare.get("_bougie")
	var calque: int = phare.get_script().get_script_constant_map()["CALQUE_MODELE"]
	_verifier(bougie != null and (bougie.shadow_caster_mask & calque) == 0 and mailles.all(func(m: MeshInstance3D) -> bool: return (m.layers & calque) != 0),
		"la bougie ne compte pas le modèle dans son ombre")
