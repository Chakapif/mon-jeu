extends "res://outils/placer_ennemis.gd"
## =============================================================================
## deplacer_ennemis.gd — Dégage la porte et les murs du château (carte d'essai)
## =============================================================================
##   godot --headless --path . --script res://outils/deplacer_ennemis.gd
##
## Les groupes qui ont un membre trop près de la porte ("porte_libre") ou des
## murs ("murs_libres") sont posés ailleurs, avec les mêmes règles de terrain
## que placer_ennemis.gd. Personne n'est supprimé. Réglages :
## placement_ennemis.json. La carte de jeu ne change pas.

const COMMUN := "res://scripts/bdd/data/deplacements_ennemis.json"
const ESSAI := "res://scripts/bdd/data/essai/deplacements_ennemis.json"
const MURS := Rect2(51.0, -39.0, 78.0, 78.0)  # l'enceinte, comme CHATEAU
const MAELLE := Vector2(1.8, -6.0)


func _lancer() -> void:
	_r = JSON.parse_string(FileAccess.get_file_as_string(REGLAGES))
	_pas = _r["pas_grille"]
	_n = int(2.0 * DEMI_COTE / _pas)
	_cases.resize(_n * _n)
	_hauteurs.resize(_n * _n)
	_scene = load("res://scenes/main.tscn").instantiate()
	_scene.get_node("BulleEnnemis").free()
	root.add_child(_scene)
	for i in 5:
		await physics_frame
	_mesurer_terrain()
	_retirer_eau()
	_retirer_inaccessible()
	_retirer_decors()
	_retirer_zones()

	# Numéro de groupe -> [[nom, position], ...] ; 0 : ceux posés dans main.tscn.
	var groupes := {}
	for e in _scene.get_node("Ennemis").get_children():
		groupes.get_or_add(0, []).append([String(e.name), Vector2(e.position.x, e.position.z)])
	var liste = JSON.parse_string(FileAccess.get_file_as_string(SORTIE))
	for i in liste.size():
		var p: Dictionary = liste[i]
		groupes.get_or_add(int(p["groupe"]), []).append(["Poste%03d" % i, Vector2(p["x"], p["z"])])

	var gardes: Array[Vector2] = []
	var a_bouger := []
	for g in groupes:
		if groupes[g].any(func(m): return _interdit(m[1])):
			a_bouger.append(g)
		else:
			gardes.append(groupes[g][0][1])
	print("Groupes à déplacer : ", a_bouger)
	_resumer_distances("avant", groupes, {})

	var places_prises := {}
	for g in a_bouger:
		var membres: Array = groupes[g]
		# Le groupe de la porte va au plus près du village : la quête reste courte.
		var but: Vector2 = MAELLE if g == 0 else membres[0][1]
		var choix := Vector2.INF
		for i in _cases.size():
			var c := _centre(i)
			if _cases[i] != UTILE or c.distance_to(but) >= but.distance_to(choix) or _interdit(c) \
					or _pres_du_village(c) \
					or gardes.any(func(a): return a.distance_to(c) < float(_r["espacement_minimal"]) + 5.0):
				continue
			if _serrer(c, membres.size()).size() == membres.size():
				choix = c
		if choix == Vector2.INF:
			push_error("Aucune place pour le groupe %d" % g)
			quit(1)
			return
		gardes.append(choix)
		var places := _serrer(choix, membres.size())
		for k in membres.size():
			var p: Vector2 = places[k]
			places_prises[membres[k][0]] = [snappedf(p.x, 0.01), snappedf(_sol(p), 0.01), snappedf(p.y, 0.01)]
		print("groupe %d : %s -> %s" % [g, membres[0][1], choix])
	_resumer_distances("après", groupes, places_prises)

	var vides := {}
	for nom in places_prises:
		vides[nom] = []
	_ecrire(COMMUN, "Ennemis posés ailleurs. Vide : la carte de jeu. essai/ donne les nouvelles places. Écrit par outils/deplacer_ennemis.gd.", vides)
	_ecrire(ESSAI, "PROVISOIRE : porte et murs du château dégagés. Écrit par outils/deplacer_ennemis.gd.", places_prises)
	_scene.free()
	quit()


func _interdit(p: Vector2) -> bool:
	return p.distance_to(PORTE) < float(_r["porte_libre"]) \
		or p.distance_to(p.clamp(MURS.position, MURS.end)) < float(_r["murs_libres"])


func _pres_du_village(p: Vector2) -> bool:
	var loin := float(_r["loin_du_village"])
	return p.distance_to(MAELLE) < loin or p.distance_to(DEPART) < loin


# Les places des membres d'un groupe autour de [param centre].
func _serrer(centre: Vector2, nombre: int) -> Array:
	var membres: Array = [centre]
	for essai in 48:
		if membres.size() >= nombre:
			break
		var p: Vector2 = centre + Vector2.from_angle(essai * 2.4) \
			* float(_r["ecart_dans_le_groupe"]) * (1.0 + essai / 8)
		if _cases[_case_de(p)] == UTILE and not _interdit(p) and not _pres_du_village(p) \
				and membres.all(func(m): return m.distance_to(p) > 2.0):
			membres.append(p)
	return membres


func _resumer_distances(quand: String, groupes: Dictionary, deplaces: Dictionary) -> void:
	var maelle := []
	var porte := []
	for g in groupes:
		var nom: String = groupes[g][0][0]
		var p: Vector2 = groupes[g][0][1]
		if deplaces.has(nom):
			p = Vector2(deplaces[nom][0], deplaces[nom][2])
		maelle.append(MAELLE.distance_to(p))
		porte.append(PORTE.distance_to(p))
	maelle.sort()
	porte.sort()
	print("DISTANCES %s : groupes les plus proches de Maëlle %.0f, %.0f, %.0f m ; de la porte %.0f, %.0f m" % [
		quand, maelle[0], maelle[1], maelle[2], porte[0], porte[1]])


func _ecrire(chemin: String, note: String, valeurs: Dictionary) -> void:
	var lignes := PackedStringArray(["\t\"_\": " + JSON.stringify(note)])
	for nom in valeurs:
		lignes.append("\t%s: %s" % [JSON.stringify(nom), JSON.stringify(valeurs[nom])])
	var f := FileAccess.open(chemin, FileAccess.WRITE)
	f.store_string("{\n" + ",\n".join(lignes) + "\n}\n")
	f.close()
