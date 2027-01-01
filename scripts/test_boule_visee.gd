extends "res://scripts/test_sorts.gd"
## =============================================================================
## test_boule_visee.gd — La boule de feu part là où regarde la caméra (Jeanzantest)
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_boule_visee.gd

const EffetsDanger := preload("res://scripts/effets_danger.gd")
const GardienDeVague := preload("res://scripts/gardien_de_vague.gd")
const BOULE := "boule_de_feu"

var _arrivees: Array = []  # où chaque boule a éclaté


func _lancer() -> void:
	await _ouvrir()
	await _au_niveau(10)
	await _style("robe_magicien", "baton")
	node_added.connect(_noter_la_boule)
	await _la_ou_il_regarde()
	await _a_la_fin_de_la_preparation()
	await _ennemi_clique()
	await _cible_morte()
	await _instantanee()
	await _le_rond()
	await _les_gros()
	_verifier(_oreille.erreurs == 0, "aucune erreur de script (%d)" % _oreille.erreurs)
	_conclure()


func _noter_la_boule(noeud: Node) -> void:
	if noeud.get("rayon_explosion") != null and noeud.has_signal("arrive"):
		noeud.arrive.connect(func(point: Vector3) -> void: _arrivees.append(point))


# La boule instantanée de la robe attend : celle-ci se prépare.
func _pret() -> void:
	await _preparer()
	_pouvoirs._instantanee_dans = 99.0
	_arrivees.clear()


# Attend cette part de la préparation en cours : sa durée se règle dans capacites.json.
func _preparee(part: float) -> void:
	await _temps(part * float(_combat.incantation().get("incantation_s", 0.0)))


func _regarder(degres: float) -> void:
	_joueur.get_node("CameraPivot").rotation.y = PI + deg_to_rad(degres)


func _rond() -> Node3D:
	return current_scene.get_node_or_null("RondDeVisee")


func _pleine_force() -> int:
	var fiche := Catalogue.obtenir_capacite(BOULE)
	return _pouvoirs.degats(int(fiche["degats"]), fiche)


func _la_ou_il_regarde() -> void:
	print("\n-- Là où regarde la caméra, pas vers le plus proche --")
	await _pret()
	var proche := await _poser(Vector3(6.0, 0.0, 0.0), 90000)
	var devant := await _poser(Vector3(0.0, 0.0, 14.0), 90000)
	_verifier(_combat.lancer(BOULE) and _combat.incante(), "elle se prépare")
	await _temps(3.5)
	_verifier(_perdu(devant) == _pleine_force() and _perdu(proche) == 0, "devant : %d, le plus proche, sur le côté : %d" % [_perdu(devant), _perdu(proche)])


func _a_la_fin_de_la_preparation() -> void:
	print("\n-- La direction se lit quand elle part --")
	await _pret()
	var avant := await _poser(Vector3(0.0, 0.0, 12.0), 90000)
	var apres := await _poser(Vector3(12.0, 0.0, 0.0), 90000)
	_combat.lancer(BOULE)
	await _preparee(0.67)
	_verifier(_combat.incante(), "encore en préparation quand il tourne la caméra")
	_regarder(90.0)
	await _temps(2.5)
	_verifier(_perdu(apres) == _pleine_force() and _perdu(avant) == 0, "le nouveau côté : %d, l'ancien : %d" % [_perdu(apres), _perdu(avant)])


# Collé au héros, il ne couvre pas le sol, et les zones de danger se voient par-dessus.
func _discret() -> void:
	await _pret()
	await _poser(Vector3(0.0, 0.0, 5.0), 90000)
	_combat.lancer(BOULE)
	await _temps(0.3)
	var menace: MeshInstance3D = EffetsDanger.disque(_joueur, 2.0, Color.RED)
	var dessous := _rond() != null
	var fond := 1.0
	var bord := INF
	for zone: MeshInstance3D in (_rond().get_children() if _rond() != null else []):
		dessous = dessous and zone.material_override.render_priority < menace.material_override.render_priority
		if zone.name.begins_with("Lisere"):
			var sommets: PackedVector3Array = zone.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
			bord = sommets[2].y - sommets[1].y
		else:
			fond = zone.material_override.albedo_color.a
	menace.free()
	_verifier(fond <= 0.05 and bord <= 0.05, "de près : intérieur à %.0f %%, bord de %.0f cm" % [fond * 100.0, bord * 100.0])
	_verifier(dessous, "il est dessiné sous les zones de danger")


func _ennemi_clique() -> void:
	print("\n-- Un ennemi cliqué est suivi --")
	await _pret()
	var clique := await _poser(Vector3(10.0, 0.0, 0.0), 90000)
	var devant := await _poser(Vector3(0.0, 0.0, 12.0), 90000)
	_joueur.get_node("Ciblage").choisir(clique)
	_combat.lancer(BOULE)
	await _preparee(0.5)
	clique.global_position += Vector3(0.0, 0.0, -4.0)
	await _temps(0.1)
	var ecart: float = _a_plat(_rond().global_position - clique.global_position) if _rond() != null else INF
	_verifier(ecart < 0.5, "le rond est sur lui, même s'il bouge (%.1f m)" % ecart)
	while _combat.incante():
		await physics_frame
	await _temps(0.2)
	clique.global_position += Vector3(0.0, 0.0, 3.0)  # la boule est déjà partie
	await _temps(2.5)
	_verifier(_perdu(clique) == _pleine_force() and _perdu(devant) == 0, "la boule aussi : %d, et rien devant (%d)" % [_perdu(clique), _perdu(devant)])


func _instantanee() -> void:
	print("\n-- La boule instantanée de la robe --")
	await _pret()
	_pouvoirs._instantanee_dans = 0.0
	await _poser(Vector3(6.0, 0.0, 0.0), 90000)
	var devant := await _poser(Vector3(0.0, 0.0, 12.0), 90000)
	_combat.lancer(BOULE)
	await _temps(0.1)
	_verifier(not _combat.incante() and _rond() == null, "sans préparation, pas de rond")
	await _temps(2.0)
	_verifier(_perdu(devant) == _pleine_force(), "même visée (%d)" % _perdu(devant))


func _cible_morte() -> void:
	print("\n-- Elle part toujours --")
	for cas in ["morte", "trop loin"]:
		await _pret()
		var cible := await _poser(Vector3(9.0, 0.0, 0.0), 90000)
		var derriere := await _poser(Vector3(0.0, 0.0, 14.0), 90000)
		_joueur.get_node("Ciblage").choisir(cible)
		_combat.lancer(BOULE)
		await _preparee(0.4)
		if cas == "morte":
			cible.subir_degats(999999)
		else:
			cible.global_position += Vector3(70.0, 0.0, 0.0)
		await _temps(3.2)
		_verifier(_perdu(derriere) == _pleine_force(), "ennemi cliqué %s : elle part quand même, là où il regarde (%d)" % [cas, _perdu(derriere)])


func _le_rond() -> void:
	print("\n-- Le rond montre où elle éclate --")
	for cas in ["un ennemi", "un mur", "personne"]:
		await _pret()
		var mur: Node = null
		if cas == "un ennemi":
			await _poser(Vector3(0.3, 0.0, 9.0), 90000)
			await _poser(Vector3(0.0, 0.0, 18.0), 90000)
		elif cas == "un mur":
			mur = _mur(_joueur.global_position + Vector3(0.0, 2.0, 11.0), Vector3(8.0, 6.0, 1.0))
			await _poser(Vector3(0.0, 0.0, 16.0), 90000)
		await _temps(0.1)
		var sans := _rond() == null
		_combat.lancer(BOULE)
		await _preparee(0.67)
		var rond := _rond()
		var ou := rond.global_position if rond != null else Vector3.INF
		_verifier(sans and rond != null, "%s : il apparaît avec la préparation" % cas)
		_verifier(get_nodes_in_group("annonce_sol").is_empty(), "%s : il ne passe pas pour une menace" % cas)
		await _temps(0.8)
		_verifier(_rond() == null, "%s : il disparaît quand elle part" % cas)
		await _temps(3.5)
		var ecart: float = Vector2(_arrivees[0].x - ou.x, _arrivees[0].z - ou.z).length() if _arrivees.size() == 1 else INF
		_verifier(ecart < 1.0, "%s : elle éclate à %.2f m de son milieu, à %.1f m du héros" % [cas, ecart, _a_plat(ou - _joueur.global_position)])
		if mur != null:
			mur.free()
	await _discret()
	await _pret()
	_combat.lancer(BOULE)
	await _preparee(0.4)
	var ici := _rond().global_position if _rond() != null else Vector3.INF
	_regarder(60.0)
	await _temps(0.1)
	_verifier(_rond() != null and _rond().global_position.distance_to(ici) > 5.0, "il suit le regard")
	_combat.interrompre()
	await _temps(0.1)
	_verifier(_rond() == null, "préparation coupée : plus de rond")


# Un corps plus grand et plus large qu'un squelette. Le rond, puis la boule, sans cliquer.
func _les_gros() -> void:
	print("\n-- Les gardiens et Cethiel --")
	for id: String in ["gardien_ogre", "gardien_yeti", "gardien_elementaire", "gardien_geant"]:
		await _pret()
		var gardien := GardienDeVague.creer(id)
		gardien.position = _joueur.global_position + Vector3(0.0, 0.0, 12.0)
		var vagues: Node = current_scene.get_node("Vagues")
		vagues.add_child(gardien)
		gardien.set_physics_process(false)
		var route := PackedVector3Array()
		for i in 8:
			route.append(gardien.position + Vector3(0.0, 0.0, i))
		vagues._mettre_en_marche(gardien, id, route, 0.0)  # frappé, il se retourne : il lui faut sa route
		await _lancer_sur(gardien, id)
		gardien.free()
	await get_first_node_in_group("evenement_manche")._presenter("boss", true)
	await _temps(1.0)
	var cethiel: Node3D = get_first_node_in_group("boss")
	for quoi in ["set_physics_process", "set_process"]:
		cethiel.propagate_call(quoi, [false])
	await _pret()
	_joueur.global_position = cethiel.global_position + Vector3(0.0, 0.5, -16.0)
	await _temps(0.3)
	await _lancer_sur(cethiel, "Cethiel")


func _lancer_sur(gros: Node3D, nom: String) -> void:
	gros.personnage.definir_pv_max(900000)
	gros.personnage.definir_pv(900000)
	_combat.lancer(BOULE)
	await _preparee(0.67)
	var rond := _rond()
	var au_bord: bool = rond != null and _a_plat(rond.global_position - gros.global_position) < 10.0
	await _temps(3.5)
	var pris: int = 900000 - gros.personnage.obtenir_pv()
	var haut: float = _arrivees[0].y - gros.global_position.y if _arrivees.size() == 1 else INF
	_verifier(au_bord and pris >= _pleine_force() and haut > 0.3 and haut < 3.0,
		"%s : %d dégâts pour %d, la boule arrive à %.1f m du sol" % [nom, pris, _pleine_force(), haut])
