extends SceneTree
## =============================================================================
## test_squelettes_jeanzantest.gd — Plus nombreux et plus forts, sur Jeanzantest
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_squelettes_jeanzantest.gd
## Les renforts des groupes (renforts_ennemis.json) et la force qui suit le niveau
## du héros (styles.json, « ennemis »). Les deux autres cartes ne changent pas.

const Cartes := preload("res://scripts/cartes.gd")
const Assaut := preload("res://scripts/assaut.gd")
const ENNEMI := preload("res://scenes/ennemi.tscn")
const PLAINE := Vector3(-110.0, 0.2, 60.0)
const PORTE := Vector2(60.0, -10.0)
const MURS := Rect2(51.0, -39.0, 78.0, 78.0)
const MAELLE := Vector2(1.8, -6.0)
const TIREURS := ["squelette_arbaletrier", "squelette_mage_feu", "squelette_mage_foudre"]

var _echecs := 0
var _joueur: Node
var _corps: CharacterBody3D
var _bulle: Node


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _images(n: int) -> void:
	for i in n:
		await physics_frame


func _aller(carte: String) -> void:
	change_scene_to_file(Cartes.ACCUEIL)
	await _images(10)
	var scene: String = Cartes.CARTES[carte]["scene"]
	change_scene_to_file(scene)
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == scene:
			break
	await _images(10)
	_joueur = root.get_node("Joueur")
	_corps = current_scene.get_node("Player")
	_bulle = current_scene.get_node("BulleEnnemis")


func _lancer() -> void:
	print("\n-- Les autres cartes --")
	var tailles := {}
	for carte in ["jeu", "essai"]:
		await _aller(carte)
		tailles[carte] = _bulle.obtenir_postes().size()
		_verifier(tailles[carte] == 80, "%s : %d postes, comme avant" % [carte, tailles[carte]])
		var temoin := await _poser(Vector3(0.0, 0.0, 6.0))
		_joueur.personnage.definir_niveau(20)
		var second := await _poser(Vector3(0.0, 0.0, 8.0))
		var fiche: Dictionary = temoin.donnees
		_verifier(Styles.force_des_ennemis(_joueur, "squelette") == Vector2.ONE and second.degats == fiche["degats"]
			and (carte != "jeu" or temoin.pv_max == 75 and second.pv_max == 75 and second.degats == 6),
			"%s : un guerrier garde sa fiche, sans la force des styles (%d, %d)" % [carte, second.pv_max, second.degats])

	await _aller("jeanzantest")
	_verifier(Catalogue.lister_erreurs().is_empty(), "données sans faute %s" % [Catalogue.lister_erreurs()])
	# Un niveau donné pour essayer ouvrirait l'écran des cartes, et tout s'arrêterait.
	current_scene.get_node("EcranChoix").free()
	paused = false
	_controler_les_groupes()
	await _controler_la_force()
	await _controler_la_bulle()
	await _controler_la_jauge()
	print("\n%s" % ("TOUT EST OK" if _echecs == 0 else "%d ECHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _poser(ecart: Vector3, id_pnj := "squelette_guerrier") -> CharacterBody3D:
	var ennemi: CharacterBody3D = ENNEMI.instantiate()
	ennemi.id_pnj = id_pnj
	ennemi.set_meta("poste_bulle", true)
	current_scene.add_child(ennemi)
	ennemi.global_position = _corps.global_position + ecart
	ennemi.process_mode = Node.PROCESS_MODE_DISABLED
	await physics_frame
	return ennemi


# --- Le nombre ------------------------------------------------------------------

func _controler_les_groupes() -> void:
	print("\n-- Des groupes de trois à cinq --")
	var regles: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://scripts/bdd/data/placement_ennemis.json"))
	var communs: Array = JSON.parse_string(FileAccess.get_file_as_string("res://scripts/bdd/data/postes_ennemis.json"))
	var renforts := Catalogue.renforts_ennemis()
	var postes: Array = _bulle.obtenir_postes()
	_verifier(postes.size() == 80 + renforts.size() and postes.size() >= 150 and postes.size() <= 175, "%d squelettes au lieu de 80" % postes.size())
	var groupes := {}
	for i in communs.size():
		var ici: Vector3 = _bulle._postes.filter(func(p) -> bool: return p.nom == StringName("Poste%03d" % i))[0].transforme.origin
		groupes.get_or_add(int(communs[i]["groupe"]), []).append([ici, communs[i]["pnj"]])
	var anciens := groupes.duplicate(true)
	for r in renforts:
		if int(r["groupe"]) > 0:
			groupes[int(r["groupe"])].append([Vector3(r["x"], r["y"], r["z"]), r["pnj"]])
	var tailles: Array = groupes.values().map(func(g: Array) -> int: return g.size())
	# Le premier qu'on rencontre : celui de la porte, puis le groupe 1.
	var porte: Array = _bulle._postes.filter(func(p) -> bool: return String(p.nom).begins_with("Squelette") and Vector2(p.transforme.origin.x + 35.0, p.transforme.origin.z + 28.0).length() < 12.0)
	_verifier(porte.size() == 3 and groupes[1].size() <= 3, "les deux premiers groupes : %d et %d" % [porte.size(), groupes[1].size()])
	var premiers: Array = porte.map(func(p) -> String: return p.id_pnj)
	_verifier("squelette_guerrier" in premiers and not "squelette_mage_feu" in premiers, "le premier garde le guerrier, le mage de feu est parti %s" % [premiers])
	tailles.sort()
	_verifier(groupes.keys().all(func(g: int) -> bool: return g == 1 or groupes[g].size() >= 3 and groupes[g].size() <= 5), "tous les autres : 3 à 5 (%s)" % [tailles])

	var espace := _corps.get_world_3d().direct_space_state
	var iles := get_first_node_in_group("iles_volantes")
	var fautes := []
	for r in renforts:
		var ici := Vector3(r["x"], r["y"], r["z"])
		var plat := Vector2(r["x"], r["z"])
		var sol := espace.intersect_ray(PhysicsRayQueryParameters3D.create(ici + Vector3.UP * 3.0, ici + Vector3.DOWN * 3.0, 1))
		if sol.is_empty() or absf(sol.position.y - ici.y) > 0.3 or sol.position.y < -0.55 or sol.normal.y < cos(deg_to_rad(regles["pente_max"])):
			fautes.append(["sol", r])
		if not root.get_node("Sauvegarde").position_valide(_corps, ici + Vector3.UP * 0.1):
			fautes.append(["décor", r])
		if plat.distance_to(PORTE) < regles["porte_libre"] or plat.distance_to(plat.clamp(MURS.position, MURS.end)) < regles["murs_libres"]:
			fautes.append(["château", r])
		if plat.distance_to(MAELLE) < regles["loin_du_village"] or plat.length() < regles["loin_du_village"]:
			fautes.append(["village", r])
		if iles.distance_escalier(ici) < 25.0:
			fautes.append(["escalier", r])
	_verifier(fautes.is_empty(), "renforts au sol, loin du château, du village, du départ, de l'escalier et de l'eau %s" % [fautes.slice(0, 3)])
	var serres := []
	var melange := []
	for g in groupes:
		var membres: Array = groupes[g]
		var zone: Array = regles["variantes_par_zone"][(g - 1) * 3 / groupes.size()]
		for i in membres.size():
			if not membres[i][1] in zone:
				melange.append([g, membres[i][1]])
			for k in i:
				var ecart: float = membres[i][0].distance_to(membres[k][0])
				if ecart < 2.0 or ecart > 16.0:
					serres.append([g, ecart])
		if membres.filter(func(m: Array) -> bool: return m[1] in TIREURS).size() > 2 and anciens[g].size() < membres.size() \
				and anciens[g].filter(func(m: Array) -> bool: return m[1] in TIREURS).size() <= 2:
			melange.append([g, "trop de tireurs"])
	var tours: Array = get_nodes_in_group("dome_magique")[0].find_children("Tour*", "", false, false)
	var dans_les_tours: Array = _bulle._postes.filter(func(p) -> bool: return tours.any(func(t: Node3D) -> bool:
		return Vector2(t.global_position.x - p.transforme.origin.x, t.global_position.z - p.transforme.origin.z).length() < 11.0))
	_verifier(tours.size() == 4 and dans_les_tours.is_empty(), "aucun dans les %d tours du dôme %s" % [tours.size(), dans_les_tours.map(func(p) -> String: return p.nom)])
	_verifier(serres.is_empty(), "dans un groupe, entre 2 et 16 m les uns des autres %s" % [serres.slice(0, 3)])
	_verifier(melange.is_empty(), "les variantes de leur zone, deux tireurs au plus %s" % [melange.slice(0, 5)])


# --- La force -------------------------------------------------------------------

func _controler_la_force() -> void:
	print("\n-- Plus durs, avec le niveau du héros --")
	_bulle.process_mode = Node.PROCESS_MODE_DISABLED
	_corps.global_position = PLAINE
	await _images(5)
	for cas in [[1, 105, 75], [7, 261, 111], [12, 391, 141], [20, 600, 189], [22, 651, 201], [30, 819, 249], [60, 1449, 429]]:
		_joueur.personnage.definir_niveau(cas[0])
		var ennemi := await _poser(Vector3(0.0, 0.0, 6.0))
		_verifier([ennemi.pv_max, ennemi.personnage.obtenir_pv(), ennemi.personnage.obtenir_pv_max(), ennemi.degats] == [cas[1], cas[1], cas[1], cas[2]],
			"niveau %d : %d points de vie, %d dégâts (attendu %d et %d)" % [cas[0], ennemi.personnage.obtenir_pv(), ennemi.degats, cas[1], cas[2]])
		ennemi.free()
	_joueur.personnage.definir_niveau(1)
	_joueur.personnage.equipement.equiper_objet("arme", "dague_rouillee")
	await _images(2)
	var coup: Dictionary = Catalogue.obtenir_capacite(_joueur.personnage.sorts.obtenir_barre()[0])
	var force: int = _corps.get_node("CombatJoueur").pouvoirs.degats(int(coup["degats"]), coup)
	_verifier(ceili(105.0 / force) == 6, "au niveau 1, six coups de dague rouillée (%d points chacun)" % force)
	_joueur.personnage.definir_niveau(20)
	var renforce := await _poser(Vector3(0.0, 0.0, 6.0))
	renforce.renforcer(1.0, 1.0)
	_verifier(renforce.pv_max == 600 and renforce.degats == 189, "une vague sans hausse les laisse tels quels (%d, %d)" % [renforce.pv_max, renforce.degats])
	renforce.renforcer(1.5, 2.0)
	_verifier(renforce.pv_max == 900 and renforce.degats == 378, "une hausse s'ajoute à celle du niveau (%d, %d)" % [renforce.pv_max, renforce.degats])
	renforce.free()
	_joueur.personnage.definir_niveau(7)
	var de_vague := await _poser(Vector3(0.0, 0.0, 6.0))
	de_vague.renforcer(1.24, 1.2)
	_verifier(de_vague.pv_max == 324 and de_vague.degats == 133, "niveau 7, vie x1,24 et dégâts x1,2 : %d et %d (attendu 324 et 133)" % [de_vague.pv_max, de_vague.degats])
	de_vague.free()
	_joueur.personnage.definir_niveau(22)
	var de_la_5 := await _poser(Vector3(0.0, 0.0, 6.0))
	de_la_5.renforcer(Assaut.vie_de(5), 1.0)
	_verifier(de_la_5.pv_max == 879, "niveau 22, vague 5 : %d points de vie (440 avant)" % de_la_5.pv_max)
	de_la_5.free()
	await _controler_le_pire_coup()
	_joueur.personnage.definir_niveau(20)
	_joueur.personnage.equipement.equiper_objet("arme", "epee:legendaire")
	var arme := await _poser(Vector3(0.0, 0.0, 6.0))
	_verifier(arme.pv_max == 600, "une arme légendaire ne les rend pas plus durs")
	_joueur.personnage.definir_niveau(30)
	_verifier(arme.pv_max == 600 and arme.degats == 189, "leur force ne bouge plus une fois apparus")
	var mage := await _poser(Vector3(0.0, 0.0, 6.0), "squelette_mage_feu")
	mage._joueur = _corps
	mage._tirer()
	var boule: Node = get_nodes_in_group("projectiles_ennemis")[0]
	_verifier(boule.degats == mage.degats and mage.degats > 100, "les tirs aussi (%d)" % boule.degats)
	boule.free()
	mage.free()
	arme.free()
	var autres := []
	for id in ["mannequin", "gardien_ogre", "dragon_boss"]:
		autres.append(Styles.force_des_ennemis(_joueur, Catalogue.obtenir_pnj(id)["famille"]))
	_verifier(autres.all(func(f: Vector2) -> bool: return f == Vector2.ONE), "Cethiel, gardiens et mannequins ne changent pas")
	_joueur.personnage.definir_niveau(1)


# À pleine vie et sans armure, un squelette de la carte ne tue jamais d'un seul coup.
func _controler_le_pire_coup() -> void:
	var pire := 0.0
	for niveau in range(1, Catalogue.niveau_max() + 1):
		_joueur.personnage.definir_niveau(niveau)
		await physics_frame  # sa vie suit à l'image d'après
		var hausse := Styles.force_des_ennemis(_joueur, "squelette").y
		for pnj in Catalogue.lister_pnjs():
			if pnj["famille"] == "squelette":
				pire = maxf(pire, pnj["degats"] * hausse / _joueur.personnage.obtenir_pv_max())
	_verifier(pire > 0.0 and pire < 0.12, "le pire coup d'un squelette, à tout niveau : %.1f %% de la vie" % (pire * 100.0))


func _poste(nom: String):
	return _bulle._postes.filter(func(p) -> bool: return p.nom == StringName(nom))[0]


func _s_eloigner_et_revenir(poste, niveau: int) -> void:
	_corps.global_position = poste.transforme.origin + Vector3(0.0, 0.5, 0.0) + Vector3(-160.0 if poste.transforme.origin.x > 0.0 else 160.0, 30.0, 0.0)
	await _images(10)
	_joueur.personnage.definir_niveau(niveau)
	_corps.global_position = poste.transforme.origin + Vector3(20.0, 3.0, 0.0)
	for i in 240:
		await physics_frame
		if is_instance_valid(poste.noeud):
			break
	await _images(3)


func _controler_la_bulle() -> void:
	print("\n-- Partir, revenir, réapparaître --")
	_joueur.personnage.invulnerable = true
	_corps.set_physics_process(false)
	_bulle.process_mode = Node.PROCESS_MODE_INHERIT
	var poste = _poste("Renfort000")
	var base: int = Catalogue.obtenir_pnj(poste.id_pnj)["points_de_vie"]
	await _s_eloigner_et_revenir(poste, 1)
	var plein := roundi(base * 1.4)
	_verifier(poste.noeud.pv_max == plein, "un renfort est là, avec %d points de vie" % poste.noeud.pv_max)
	poste.noeud.process_mode = Node.PROCESS_MODE_DISABLED
	poste.noeud.personnage.definir_pv(41)
	await _s_eloigner_et_revenir(poste, 1)
	_verifier(poste.noeud.personnage.obtenir_pv() == 41 and poste.noeud.personnage.obtenir_pv_max() == plein, "blessé, il le reste au point près (%d / %d)" % [poste.noeud.personnage.obtenir_pv(), poste.noeud.pv_max])
	poste.noeud.process_mode = Node.PROCESS_MODE_DISABLED
	await _s_eloigner_et_revenir(poste, 11)
	var fort := roundi(base * 1.4 * 3.48)
	_verifier(poste.noeud.pv_max == fort and absi(poste.noeud.personnage.obtenir_pv() - 143) <= 2,
		"niveau 11 entre-temps : plus fort, blessé de la même part (%d / %d)" % [poste.noeud.personnage.obtenir_pv(), poste.noeud.pv_max])
	poste.noeud.subir_degats(999999)
	await _images(3)
	_verifier(not poste.vivant and poste.retour_dans > 0.0, "mort, il est attendu dans %.0f s" % poste.retour_dans)
	poste.retour_dans = 0.5
	_joueur.personnage.definir_niveau(21)
	await _s_eloigner_et_revenir(poste, 21)
	await _images(60)
	await _s_eloigner_et_revenir(poste, 21)
	_verifier(poste.vivant and is_instance_valid(poste.noeud) and poste.noeud.pv_max == roundi(base * 1.4 * 5.96) and poste.noeud.personnage.obtenir_pv() == poste.noeud.pv_max,
		"il réapparaît en pleine forme, à la force du niveau 21")
	_bulle.process_mode = Node.PROCESS_MODE_DISABLED
	for p in _bulle._postes:
		if is_instance_valid(p.noeud):
			p.noeud.free()
	_corps.set_physics_process(true)


func _controler_la_jauge() -> void:
	print("\n-- La jauge de l'elfe et du magicien --")
	var pouvoirs: Node = _corps.get_node("CombatJoueur").pouvoirs
	_corps.global_position = PLAINE
	# Elle suit l'arme, quelle que soit la tenue (Styles.style_de_la_jauge) : arc ou bâton.
	for arme: String in ["arc", "baton"]:
		_joueur.personnage.equipement.equiper_objet("arme", arme)
		await _images(5)
		var gains := []
		for niveau in [1, 20]:
			_joueur.personnage.definir_niveau(niveau)
			await _images(3)
			pouvoirs._vider_la_jauge()
			var ennemi := await _poser(Vector3(0.0, 0.0, 6.0))
			await _images(2)
			ennemi.subir_degats(ennemi.pv_max)
			gains.append(pouvoirs.jauge)
			ennemi.free()
		_verifier(is_equal_approx(gains[0], 0.05) and is_equal_approx(gains[1], 0.05), "%s : un squelette tué la remplit autant au niveau 1 qu'au niveau 20 %s" % [arme, gains])
