extends "res://scripts/test_tireurs_de_vague.gd"
## =============================================================================
## test_sortie_de_terre.gd — La créature de feu des vagues 8 et 9 (Jeanzantest)
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_sortie_de_terre.gd
## Le sol rougit sur la route, dehors, puis elle en sort et suit le héros. Code de sortie 1
## si un test échoue.

const INFERNAL := "infernal"
const ROUTES := ["ouest", "nord", "sud"]


func _tester() -> void:
	_les_vagues()
	await _sa_vie()
	for route: String in ROUTES:
		await _elle_sort_sur(route)
	await _le_heros_dans_la_cour()
	await _la_vague_l_attend()
	await _une_vague_arretee()


func _taches() -> Array:
	return get_nodes_in_group("sorties_de_terre").filter(func(s: Node) -> bool: return not s.is_queued_for_deletion())


func _creatures() -> Array:
	return _vagues.ennemis_vivants().filter(func(e: Node3D) -> bool: return e.id_pnj == INFERNAL)


# Le héros attend loin dans la plaine. Rend faux si le sol ne rougit jamais.
func _partir(route: String) -> bool:
	_vagues._retirer_les_ennemis()
	_joueur.assaut.nouvelle_partie()
	_joueur.assaut.prochaine = 9  # celle qu'une partie rouverte reprendrait
	Assaut.reglages()["vagues"]["9"] = [{"route": route, "apres_s": 0, "ennemis": {INFERNAL: 1, "squelette_guerrier": 6}}]
	_place = PLAINE
	_vagues.lancer(9)
	for i in 900:
		await _tenir(1)
		if not _taches().is_empty():
			return true
	return false


# Rend les secondes avant qu'elle apparaisse.
func _attendre_la_creature() -> float:
	var secondes := 0.0
	while _creatures().is_empty() and secondes < 6.0:
		await _tenir(1)
		secondes += 1.0 / 60.0
	return secondes


func _les_vagues() -> void:
	print("\n-- Dans quelles vagues --")
	var combien := range(1, 10).map(func(n: int) -> int:
		return Assaut.composition(n, 5).reduce(func(somme: int, g: Dictionary) -> int: return somme + int(g["ennemis"].get(INFERNAL, 0)), 0))
	_verifier(combien == [0, 0, 0, 0, 0, 0, 0, 1, 1], "une à la 8 et une à la 9 %s" % [combien])
	var fiche := Catalogue.obtenir_pnj(INFERNAL)
	_verifier(fiche["niveaux_donnes"] == 0 and fiche["experience_donnee"] == Catalogue.obtenir_pnj("squelette_guerrier")["experience_donnee"],
		"elle donne l'expérience d'un squelette, aucun niveau entier")


func _sa_vie() -> void:
	print("\n-- Sa vie --")
	var vies := []
	for cas in [[8, 11], [9, 12]]:
		_heros.definir_niveau(cas[1])
		var foule := await _poser({INFERNAL: 1, "brute": 1, "squelette_guerrier": 1}, 30.0, false, cas[0])
		var de := {}
		for ennemi: Node3D in foule:
			de[ennemi.get_meta("sorte")] = ennemi.pv_max
		vies.append(de[INFERNAL])
		_verifier(de[INFERNAL] > de["squelette_guerrier"] * 2 and de[INFERNAL] < de["brute"],
			"vague %d, niveau %d : %d, pour %d à une Brute et %d à un guerrier" % [cas[0], cas[1], de[INFERNAL], de["brute"], de["squelette_guerrier"]])
	_verifier(vies[1] > vies[0], "elle suit le héros")


func _elle_sort_sur(route: String) -> void:
	print("\n-- Par la route : %s --" % route)
	if not await _partir(route):
		_verifier(false, "le sol rougit")
		return
	var porte: Array = Assaut.reglages()["porte"][0]
	var ou: Vector3 = _taches()[0].global_position
	var ecart := Vector2(ou.x - porte[0], ou.z - porte[1]).length()
	_verifier(not Assaut.dans_la_cour(ou) and ecart > 20.0 and ecart <= 30.5, "le sol rougit dehors, à %.0f m de la porte" % ecart)
	_verifier(_creatures().is_empty() and _vagues.restants() == 7, "elle n'est pas encore là, et la vague la compte déjà")
	var secondes := await _attendre_la_creature()
	var sorties := _creatures()
	_verifier(sorties.size() == 1 and absf(secondes - 2.5) < 0.1 and _taches().is_empty(), "elle vient au bout de %.1f s, la tache disparaît" % secondes)
	if sorties.is_empty():
		return
	var creature: Node3D = sorties[0]
	var place := Vector2(creature.global_position.x - ou.x, creature.global_position.z - ou.z).length()
	_verifier(place < 0.5 and creature.is_visible_in_tree() and _vagues.restants() == 7, "là où le sol a rougi (%.1f m)" % place)
	_verifier(not creature.est_sorti(), "elle monte du sol")
	await _tenir(150)
	_verifier(creature.est_sorti(), "elle est debout")
	var avant := _distance(creature)
	await _tenir(240)
	_verifier(creature.marche.en_poursuite() and _distance(creature) < avant - 6.0, "elle suit le héros : de %.0f à %.0f m en 4 s" % [avant, _distance(creature)])
	var guerriers: Array = _vagues.ennemis_vivants().filter(func(e: Node3D) -> bool: return e != creature)
	_verifier(guerriers.any(func(e: Node3D) -> bool: return e.marche.cadence <= 1.0), "la foule, loin derrière, garde son pas")


# Le château n'est pas soigné entre deux images : la moindre perte se verrait.
func _le_heros_dans_la_cour() -> void:
	print("\n-- Le héros dans la cour --")
	await _partir("ouest")
	await _attendre_la_creature()
	var creature: Node3D = _creatures()[0]
	for ennemi in _vagues.ennemis_vivants():
		if ennemi != creature:
			await _tuer(ennemi)
	_place = _vagues._au_sol(Vector3(90.0, 0.0, 4.0)) + Vector3.UP * 0.1
	_joueur.assaut.vie = 1.0
	var entree := false
	for i in 1500:
		_corps.global_position = _place
		_corps.velocity = Vector3.ZERO
		_heros.definir_pv(_heros.obtenir_pv_max())
		await physics_frame
		entree = entree or Assaut.dans_la_cour(creature.global_position)
	var porte: Array = Assaut.reglages()["porte"][0]
	var ecart := Vector2(creature.global_position.x - porte[0], creature.global_position.z - porte[1]).length()
	_verifier(not entree and ecart >= 9.0 and ecart <= 25.0, "elle attend dehors, à %.0f m de la porte" % ecart)
	_verifier(is_equal_approx(_joueur.assaut.vie, 1.0) and _vagues.dedans() == 0, "le château ne perd rien")


func _la_vague_l_attend() -> void:
	print("\n-- Toute la foule tombe avant qu'elle sorte --")
	await _partir("ouest")
	for i in 60:
		await _tenir(1)
		if _vagues.ennemis_vivants().size() == 6:
			break
	for ennemi in _vagues.ennemis_vivants():
		await _tuer(ennemi)
	await _tenir(20)
	var ecrits: Array = _joueur.assaut.foule.get("vivants", [])
	_verifier(_vagues.numero == 9 and _vagues.restants() == 1, "la vague continue")
	_verifier(ecrits.size() == 1 and ecrits[0][0] == INFERNAL and not _vagues._foule_lisible(_joueur.assaut.foule).is_empty(),
		"une partie quittée à cet instant la garde %s" % [ecrits])
	await _tenir(300)
	_verifier(_creatures().size() == 1, "elle sort quand même")
	for creature in _creatures():
		await _tuer(creature)
	await _tenir(60)
	_verifier(_vagues.numero != 9, "elle morte, la vague finit")


func _une_vague_arretee() -> void:
	print("\n-- Une vague arrêtée pendant que le sol rougit --")
	await _partir("sud")
	_vagues.commande(PackedStringArray(["stop"]))
	await _tenir(240)
	_verifier(_taches().is_empty() and _vagues.ennemis_vivants().is_empty() and _vagues.restants() == 0, "plus de tache, et personne ne sort")


# Un gros coup ne suffit pas toujours (assauts.json, « os_ensorceles »).
func _tuer(ennemi: Node3D) -> void:
	for i in 10:
		if not ennemi.est_vivant():
			return
		ennemi.subir_degats(99999999)
		await _tenir(1)
