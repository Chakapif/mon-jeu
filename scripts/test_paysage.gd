extends "res://scripts/test_partie_protegee.gd"
## Tests headless du paysage autour du grand chemin (lieux/paysage.gd), et d'une partie
## enregistrée avant lui, là où une butte est venue :
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_paysage.gd

const Paysage := preload("res://scripts/lieux/paysage.gd")
const BUTTE := Vector3(-12, 0, -106)  # le milieu d'une butte de 4,5 m, sans arbre


func _lancer() -> void:
	await process_frame
	_auto = root.get_node("Sauvegarde")
	_nettoyer()
	_auto.chemin = CHEMIN
	_auto.demarrer()
	Catalogue.choisir_reglages("essai")
	Catalogue.forcer_systeme(Paysage.SYSTEME, false)
	await _ouvrir_scene()
	var bas := _au_sol(BUTTE).y
	_verifier(not _scene.has_node("Paysage") and Paysage.bosse(BUTTE.x, BUTTE.z) == 0.0, "éteint : la plaine d'avant")
	var maison := _maison_a(BUTTE)
	var dedans := _plancher(maison)
	Catalogue.forcer_systeme(Paysage.SYSTEME, true)
	await _rouvrir(maison, dedans, [dedans + Vector3(0.6, 0, 0.6), _au_sol(BUTTE + Vector3(6, 0, 0))])
	_titre("Le relief")
	_verifier(_au_sol(BUTTE).y > bas + 3.5, "la butte est là (de %.1f à %.1f m)" % [bas, _au_sol(BUTTE).y])
	for p: Array in Paysage.donnees()["plateaux"]:
		var hauteurs := range(24).map(func(i: int) -> float:
			var bord := Vector2.from_angle(i * TAU / 12.0) * float(p[2]) * (0.95 if i < 12 else 0.5)
			return _au_sol(Vector3(p[0] + bord.x, 0, p[1] + bord.y)).y)
		_verifier(hauteurs.max() - hauteurs.min() < 0.1 and absf(hauteurs[0] - float(p[4])) < 0.15,
			"le plateau en (%s ; %s) est plat, à %.2f m" % [p[0], p[1], hauteurs[0]])
	_verifier(_meme_forme(_maison(), maison) and _tient(), "la maison d'avant est entière et tient sur la butte (plancher à %.1f m)" % _plancher(_maison()).y)
	_verifier(_heros_en_surete(), "le héros enregistré dedans est en sûreté (%s)" % _joueur.global_position)
	_verifier(_objets_montres().size() == 2 and _auto.au_sol.all(func(f: Dictionary) -> bool:
		return f["position"][1] > _au_sol(Vector3(f["position"][0], 0, f["position"][2])).y - 0.2), "ses deux objets sont sur le sol, pas dessous")
	_tester_les_plantes()
	await _tester_les_objets()
	_auto.actif = false
	_nettoyer()
	print("\nBilan : %d / %d tests réussis" % [_nb - _echecs, _nb])
	quit(1 if _echecs > 0 else 0)


func _tester_les_plantes() -> void:
	_titre("Arbres")
	var mal := []
	var tous := _scene.get_node("ForestFar").get_children().filter(func(n: Node) -> bool: return "Paysage" in String(n.name))
	var nature: Node = _scene.get_node("Essais/Nature")
	for n: Node3D in tous:
		var sol: float = nature.hauteur_du_sol(n.global_position.x, n.global_position.z)
		if absf(n.global_position.y - sol) > 0.1 or not n.has_meta("dessin_nature"):
			mal.append("%s à %.2f m du sol" % [n.name, n.global_position.y - sol])
	_verifier(tous.size() == Paysage.donnees()["arbres"].size(), "%d arbres de plus" % tous.size())
	_verifier(mal.is_empty(), "tous au sol, dessinés par la nature : on les coupe %s" % [mal.slice(0, 4)])
	var sous := []
	for poste: Dictionary in get_first_node_in_group("postes_ennemis").obtenir_postes():
		var p: Vector3 = poste["position"]
		if absf(p.x) < 240.0 and absf(p.z) < 240.0 and p.y < nature.hauteur_du_sol(p.x, p.z) - 0.5:
			sous.append(p.snappedf(0.1))
	_verifier(sous.is_empty(), "aucun ennemi sous une butte %s" % [sous.slice(0, 4)])


func _tester_les_objets() -> void:
	_titre("Objets")
	var paysage: Node3D = _scene.get_node("Paysage")
	var dessins := paysage.get_children().filter(func(n: Node) -> bool: return n is MeshInstance3D)
	var triangles := 0
	var surfaces := 0
	for d: MeshInstance3D in dessins:
		surfaces += d.mesh.get_surface_count()
		triangles += d.mesh.get_faces().size() / 3
	print("        %d objets, %d dessins, %d triangles si tout se voyait" % [Paysage.donnees()["objets"].size(), surfaces, triangles])
	_verifier(dessins.all(func(d: MeshInstance3D) -> bool: return d.visibility_range_end > 0.0), "tous disparaissent au loin")
	var routes: RefCounted = _scene.get_node("Essais/Nature").routes
	var modeles: Dictionary = Paysage.donnees()["modeles"]
	var dessus: Array = Paysage.donnees()["objets"].filter(func(o: Array) -> bool:
		var bout := Vector2.from_angle(-deg_to_rad(o[3])) * float(modeles[o[0]].get("bloc", [0.6])[0]) * float(o[4]) / 2.0
		return [-1.0, -0.5, 0.0, 0.5, 1.0].any(func(k: float) -> bool: return routes.deborde(Vector2(o[1], o[2]) + bout * k, 0.1)))
	_verifier(dessus.is_empty(), "rien sur une route %s" % [dessus.slice(0, 3)])
	var nav := Navigation.pour(_scene)
	for i in 900:
		if nav.est_prete() and nav.est_a_jour():
			break
		await _images(10)
	_verifier(nav.mene_a(_au_sol(Vector3(58, 0, -100)), _au_sol(Vector3(-64, 0, -184))), "la route du lac au mur reste ouverte")
	_verifier(nav.mene_a(_au_sol(Vector3(-20, 0, 184)), _au_sol(Vector3(8, 0, 96))), "du départ à la forêt aussi")
	_verifier(nav.mene_a(_au_sol(Vector3(-20, 0, 184)), _au_sol(Vector3(-80, 0, 110))), "et le sentier de l'ouest")
