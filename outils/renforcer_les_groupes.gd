extends "res://outils/deplacer_ennemis.gd"
## =============================================================================
## renforcer_les_groupes.gd — Des groupes plus nombreux, aux mêmes endroits
## =============================================================================
##   godot --headless --path . --script res://outils/renforcer_les_groupes.gd
##
## Pour la carte Jeanzantest (#239) : ajoute des squelettes à chaque groupe, avec
## les règles de terrain de placer_ennemis.gd et de deplacer_ennemis.gd, et loin de
## l'escalier des îles. Personne ne bouge, sauf le mage de feu de la porte, qui part
## avec un groupe lointain : le premier groupe qu'on rencontre reste facile. Réglages :
## placement_ennemis.json ("renforts"). Les deux autres cartes ne changent pas.

const SCENE := "res://scenes/jeanzantest.tscn"
const DOSSIER := "res://scripts/bdd/data/jeanzantest/"
const COMMUN_RENFORTS := "res://scripts/bdd/data/renforts_ennemis.json"
const TIREURS := ["squelette_arbaletrier", "squelette_mage_feu", "squelette_mage_foudre"]

var _iles: Node3D


func _lancer() -> void:
	_r = JSON.parse_string(FileAccess.get_file_as_string(REGLAGES))
	var voulu: Dictionary = _r["renforts"]
	_pas = _r["pas_grille"]
	_n = int(2.0 * DEMI_COTE / _pas)
	_cases.resize(_n * _n)
	_hauteurs.resize(_n * _n)
	_scene = load(SCENE).instantiate()
	_scene.get_node("BulleEnnemis").free()
	root.add_child(_scene)
	for i in 10:
		await physics_frame
	_iles = get_first_node_in_group("iles_volantes")
	_mesurer_terrain()
	_retirer_eau()
	_retirer_inaccessible()
	_retirer_decors()
	_retirer_zones()

	# Les places de la carte d'essai, d'où part Jeanzantest.
	var ailleurs: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ESSAI))
	var liste: Array = JSON.parse_string(FileAccess.get_file_as_string(SORTIE))
	var groupes := {}
	for i in liste.size():
		var p: Dictionary = liste[i]
		var ici: Array = ailleurs.get("Poste%03d" % i, [p["x"], p["y"], p["z"]])
		groupes.get_or_add(int(p["groupe"]), []).append({"p": Vector2(ici[0], ici[2]), "pnj": p["pnj"]})

	var alea := RandomNumberGenerator.new()
	alea.seed = int(voulu["graine"])
	var zones: Array = _r["variantes_par_zone"]
	var renforts := []
	var trop_petits := []
	for g: int in groupes:
		var membres: Array = groupes[g]
		var taille := alea.randi_range(int(voulu["taille_min"]), int(voulu["taille_max"]))
		if g in voulu["petits_groupes"]:
			taille = int(voulu["taille_min"])
		var variantes: Array = zones[(g - 1) * zones.size() / groupes.size()]
		for place in _places_autour(membres, taille, alea):
			var pnj := _variante(variantes, membres, alea)
			membres.append({"p": place, "pnj": pnj})
			renforts.append({"groupe": g, "pnj": pnj, "x": snappedf(place.x, 0.01), "y": snappedf(_sol(place), 0.01),
				"z": snappedf(place.y, 0.01), "angle": snappedf(alea.randf() * TAU, 0.01)})
		if membres.size() < taille:
			trop_petits.append([g, membres.size(), taille])
	print("Renforts : %d, soit %d squelettes au lieu de %d" % [renforts.size(), liste.size() + 4 + renforts.size(), liste.size() + 4])
	print("Groupes plus petits que voulu : ", trop_petits)

	var accueil: Array = groupes[int(voulu["groupe_du_partant"])]
	var place := _places_autour(accueil, accueil.size() + 1, alea)
	if place.is_empty():
		push_error("Aucune place pour le squelette de la porte")
	else:
		var p: Vector2 = place[0]
		_ecrire(DOSSIER + "deplacements_ennemis.json", "Le mage de feu de la porte part avec un groupe lointain. Écrit par outils/renforcer_les_groupes.gd.",
			{voulu["partant"]: [snappedf(p.x, 0.01), snappedf(_sol(p), 0.01), snappedf(p.y, 0.01)]})
	_ecrire_les_renforts(COMMUN_RENFORTS, "Squelettes ajoutés aux groupes de postes_ennemis.json. Vide : la carte de jeu. Écrit par outils/renforcer_les_groupes.gd.", [])
	_ecrire_les_renforts(DOSSIER + "renforts_ennemis.json", "PROVISOIRE : des groupes de trois à cinq. Écrit par outils/renforcer_les_groupes.gd.", renforts)
	quit()


# Les places qui manquent pour que le groupe ait [param taille] membres.
func _places_autour(membres: Array, taille: int, alea: RandomNumberGenerator) -> Array:
	var pris: Array = membres.map(func(m: Dictionary) -> Vector2: return m["p"])
	var places := []
	var angle := alea.randf() * TAU
	for essai in 72:
		if membres.size() + places.size() >= taille:
			break
		var p: Vector2 = pris[0] + Vector2.from_angle(angle + essai * 2.4) \
			* float(_r["ecart_dans_le_groupe"]) * (1.0 + essai / 12 * 0.4)
		if _cases[_case_de(p)] == UTILE and _pente_douce(p) and not _interdit(p) and not _pres_du_village(p) \
				and _iles.distance_escalier(Vector3(p.x, 0.0, p.y)) >= float(_r["renforts"]["loin_de_l_escalier"]) \
				and (pris + places).all(func(m: Vector2) -> bool: return m.distance_to(p) > 2.2):
			places.append(p)
	return places


# La grille juge la pente au milieu de chaque case : ici, au point exact.
func _pente_douce(p: Vector2) -> bool:
	var touche := root.world_3d.direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(
		Vector3(p.x, 200.0, p.y), Vector3(p.x, -100.0, p.y), Calques.DECOR))
	return not touche.is_empty() and touche.normal.y > cos(deg_to_rad(float(_r["pente_max"]) - 2.0))


# De préférence une variante que le groupe n'a pas, et jamais plus de deux tireurs.
func _variante(variantes: Array, membres: Array, alea: RandomNumberGenerator) -> String:
	var deja: Array = membres.map(func(m: Dictionary) -> String: return m["pnj"])
	var tireurs := deja.filter(func(id: String) -> bool: return id in TIREURS).size()
	var possibles := variantes.filter(func(id: String) -> bool: return tireurs < 2 or not id in TIREURS)
	var nouvelles := possibles.filter(func(id: String) -> bool: return not id in deja)
	if not nouvelles.is_empty():
		possibles = nouvelles
	return possibles[alea.randi_range(0, possibles.size() - 1)]


func _ecrire_les_renforts(chemin: String, note: String, renforts: Array) -> void:
	var lignes := PackedStringArray()
	for r in renforts:
		lignes.append("\t\t" + JSON.stringify(r))
	var f := FileAccess.open(chemin, FileAccess.WRITE)
	f.store_string("{\n\t\"_\": %s,\n\t\"renforts\": [%s]\n}\n" % [JSON.stringify(note),
		"" if lignes.is_empty() else "\n" + ",\n".join(lignes) + "\n\t"])
	f.close()
