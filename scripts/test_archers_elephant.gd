extends "res://scripts/test_elephant.gd"
## =============================================================================
## test_archers_elephant.gd — Les archers sur le dos de l'éléphant de guerre
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_archers_elephant.gd
## Sur la même dalle dans le ciel que test_elephant.gd. Code 1 si échec.

const Renforts := preload("res://scripts/renforts_vague.gd")
const PLACES := 2


func _tout_tester() -> void:
	root.get_node("Sauvegarde").actif = false
	_personnage = root.get_node("Joueur").personnage
	Catalogue.choisir_reglages(Cartes.CARTES["essai"]["reglages"])
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)
	await _ouvrir("essai")
	for ennemi in get_nodes_in_group("ennemis"):
		ennemi.process_mode = Node.PROCESS_MODE_DISABLED
	_poser_la_dalle()
	await _tester_l_equipage()
	await _tester_le_tir()
	await _tester_abattu()
	await _tester_chute_de_l_elephant()
	await _tester_chute_mortelle()
	await _tester_relais()
	await _tester_vague()


# Descendus, eux aussi iraient chercher les chemins du château, 300 m plus bas.
func _neuf(place_heros: Vector3) -> void:
	_avec_ses_archers = true
	await super(place_heros)
	for archer: Node in _elephant.equipage:
		archer._navigation = _sans_chemin


func _debout() -> Array:
	return _elephant.equipage.filter(func(a: Variant) -> bool: return is_instance_valid(a) and a.est_vivant())


func _hauteur(archer: Node3D) -> float:
	return archer.global_position.y - DALLE.y


func _tester_l_equipage() -> void:
	print("-- L'équipage --")
	await _neuf(Vector3(0, 0, 45))
	var archers := _debout()
	_verifier(archers.size() == PLACES and archers.all(func(a: Node) -> bool:
		return a.id_pnj == "squelette_arbaletrier" and a.is_in_group("ennemis")),
		"%d archers de la table des ennemis" % archers.size())
	_verifier(archers.all(func(a: Node3D) -> bool: return _hauteur(a) > 4.0 and _hauteur(a) < 5.5),
		"debout dans la nacelle, à %s m du sol" % [archers.map(func(a: Node3D) -> String: return "%.1f" % _hauteur(a))])
	_elephant._changer_etat(_elephant.Etat.POURSUITE)
	var depart := _elephant.global_position
	var pire := 0.0
	for i in 90:
		await physics_frame
		for archer: Node3D in archers:
			pire = maxf(pire, archer.global_position.distance_to(
				_elephant.nacelle().translated_local(archer.place).origin))
	_verifier(_elephant.global_position.distance_to(depart) > 2.0 and pire < 0.05,
		"l'éléphant marche, ils gardent leur place (écart %.2f m)" % pire)


func _tester_le_tir() -> void:
	print("-- Ils tirent d'en haut --")
	await _neuf(Vector3(0, 0, 18))
	var tirs := []
	var noter := func(noeud: Node) -> void:
		if noeud.is_in_group("projectiles_ennemis"):
			tirs.append([noeud.position.y - DALLE.y, _elephant.charge])
	node_added.connect(noter)
	await _images(60 * 9)
	node_added.disconnect(noter)
	_verifier(tirs.size() >= PLACES and tirs.all(func(t: Array) -> bool: return t[0] > 4.5),
		"%d tirs en 9 s, partis de la nacelle" % tirs.size())
	_verifier(tirs.any(func(t: Array) -> bool: return t[1] != _elephant.Charge.AUCUNE),
		"ils tirent aussi pendant la charge ou l'étourdissement")


func _tester_abattu() -> void:
	print("-- Abattus un par un --")
	await _neuf(Vector3(0, 0, 40))
	var archers := _debout()
	var cible: CharacterBody3D = archers[0]
	var combat := _joueur.get_node("CombatJoueur")
	_joueur.global_position = _elephant.global_position + Vector3(3.0, 0, 0)
	_verifier(not combat._a_portee(cible, 4.0), "l'épée ne l'atteint pas")
	_verifier(combat._en_vue(cible), "un tir l'atteint : l'éléphant ne le cache pas")
	cible.subir_degats(1)
	await _images(2)
	_verifier(_elephant.etat != _elephant.Etat.REPOS, "blessé, il réveille l'éléphant")
	cible.subir_degats(cible.pv_max)
	await _images(60)
	_verifier(_debout().size() == PLACES - 1 and _elephant.personnage.obtenir_pv() == _elephant.pv_max,
		"un de moins, l'éléphant n'a rien")
	_verifier(is_instance_valid(cible) and _hauteur(cible) < 0.3 and cible.get_parent() == _elephant.get_parent(),
		"son corps est tombé au sol, à fouiller")


func _tester_chute_de_l_elephant() -> void:
	print("-- L'éléphant meurt --")
	await _neuf(Vector3(0, 0, 16))
	await _attendre(_phase(_elephant.Charge.ANNONCE), 5.0)
	var archers := _debout()
	archers[0].subir_degats(archers[0].pv_max)
	archers[1]._recharge = archers[1].cadence_attaque  # le pire : il vient de tirer
	_elephant.subir_degats(_elephant.pv_max)
	await _images(90)
	var survivants := archers.slice(1)
	_verifier(survivants.all(func(a: Node3D) -> bool:
		return a.est_vivant() and a.monture == null and _hauteur(a) < 0.3), "les survivants sont à terre, vivants")
	_verifier(survivants.all(func(a: Node3D) -> bool: return a.distance_bord(_elephant.global_position) > 1.5),
		"à côté du corps, pas dedans")
	var tirs := [0]
	var noter := func(noeud: Node) -> void:
		if noeud.is_in_group("projectiles_ennemis") and noeud.position.y - DALLE.y < 2.0:
			tirs[0] += 1
	node_added.connect(noter)
	await _images(60 * 5)
	node_added.disconnect(noter)
	_verifier(tirs[0] >= 2, "ils se battent à pied : %d tirs en 5 s" % tirs[0])
	_verifier(survivants.all(func(a: Node) -> bool: return a.collision_mask != 0), "les murs les arrêtent de nouveau")
	for archer in archers:
		if is_instance_valid(archer):
			archer.queue_free()


# Le réglage « a_pied » à faux : la chute les tue, et leur butin se fouille.
func _tester_chute_mortelle() -> void:
	print("-- L'éléphant meurt, réglé pour que ses archers meurent aussi --")
	await _neuf(Vector3(0, 0, 45))
	var equipage: Dictionary = _elephant.reglages["equipage"]
	equipage["a_pied"] = false
	var archers := _debout()
	_elephant.subir_degats(_elephant.pv_max)
	await _images(60)
	equipage["a_pied"] = true
	_verifier(archers.size() == PLACES and archers.all(func(a: Variant) -> bool:
		return is_instance_valid(a) and not a.est_vivant() and _hauteur(a) < 0.3), "ils sont morts, au sol")
	for archer in archers:
		archer.queue_free()


func _tester_relais() -> void:
	print("-- Un nouvel éléphant revient --")
	await _neuf(Vector3(0, 0, 45))
	var nom := _elephant.name
	var parent := _elephant.get_parent()
	var archers := _debout()
	_elephant.subir_degats(_elephant.pv_max)
	await _images(120)
	_elephant.free()
	await _images(120)
	_verifier(archers.all(func(a: Variant) -> bool: return is_instance_valid(a)), "sans éléphant, ils restent")
	var nouveau := Apparition.creer(ID)
	nouveau.name = nom
	nouveau.position = DALLE + Vector3.UP * 0.1
	nouveau.set_meta("poste_bulle", true)
	parent.add_child(nouveau)
	nouveau._navigation = _sans_chemin
	_elephant = nouveau
	await _images(5)
	for archer in archers:
		archer.oublier_joueur()  # sinon ils le poursuivent, jusqu'à 60 m du poste
	var partis := await _attendre(func() -> bool:
		return archers.all(func(a: Variant) -> bool: return not is_instance_valid(a)), 20.0)
	_verifier(partis >= 0.0 and _debout().size() == PLACES, "l'équipage neuf les remplace : personne en double")


func _tester_vague() -> void:
	print("-- Dans une vague --")
	var vagues: Node = get_first_node_in_group("vagues")
	vagues.set_physics_process(true)
	vagues.vague_preparee.connect(func(_n: int, composition: Array) -> void:
		composition.assign([ID]), CONNECT_ONE_SHOT)
	_elephant.free()
	_joueur.global_position = DALLE + Vector3.UP * 0.05
	_personnage.restaurer_tout()
	vagues.lancer(1)
	await _attendre(func() -> bool: return vagues.ennemis_vivants().size() == 1, 15.0)
	_verifier(vagues.ennemis_vivants().size() == 1, "un éléphant dans la vague")
	if vagues.ennemis_vivants().is_empty():
		return
	_elephant = vagues.ennemis_vivants()[0]
	var archers := _debout()
	# Des vagues solides (système « vagues_solides ») ont leur propre part : voir vagues.gd.
	var part := float(Renforts.reglages().get("part_du_coup", Catalogue.reglages_vagues()["part_du_coup"]))
	_verifier(archers.size() == PLACES and archers.all(func(a: Node) -> bool: return is_equal_approx(a.part_du_coup, part)),
		"leurs tirs valent ceux des autres squelettes d'une vague : %.2f, %s" % [
			part, archers.map(func(a: Node) -> float: return a.part_du_coup)])
	_elephant.subir_degats(_elephant.pv_max)
	await _images(5)
	_verifier(vagues.restants() == PLACES, "l'éléphant mort, il reste %d archers à battre" % vagues.restants())
	for archer in archers:
		archer.subir_degats(archer.pv_max)
	var finie := [false]
	vagues.vague_finie.connect(func(_n: int) -> void: finie[0] = true, CONNECT_ONE_SHOT)
	await _images(10)
	_verifier(finie[0], "le dernier archer tombé, la vague est finie")
	vagues.arreter()
