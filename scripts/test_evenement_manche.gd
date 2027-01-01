extends SceneTree
## Évènement de manche : déroulé, reprise, mort, fichiers abîmés.
## Lancer : godot --headless --path . -s res://scripts/test_evenement_manche.gd

const Evenement := preload("res://scripts/evenement_manche.gd")
const Sorcier := preload("res://scripts/sorcier.gd")
const FICHIER := "user://test_evenements.json"

var _echecs := 0
var _reussis := 0
## Avec les vrais dragons : le joueur ne doit pas mourir pendant qu'on vérifie.
var _immortel := false


class FauxAttaques extends Node:
	var journal := []
	func _init() -> void:
		add_to_group("dragon_attaques")
	func suspendre() -> void:
		journal.append("suspendre")
	func reprendre(_delai := -1.0) -> void:
		journal.append("reprendre")
	func choisir_cible(groupe: StringName, _arret: float) -> void:
		journal.append(String(groupe))
	func annonce_au_sol() -> bool:  # impact_joueur.gd le demande
		return false


class FauxVagues extends Node:
	signal vague_preparee(numero: int, composition: Array)
	signal vague_commencee(numero: int)
	signal vague_finie(numero: int)
	signal serie_arretee(numero: int)
	var numero := 1
	var retenue := false
	func _init() -> void:
		add_to_group("vagues")
	func en_cours() -> bool:
		return false
	func retenir_fin(_cle: StringName) -> void:
		retenue = true
	func liberer_fin(_cle: StringName) -> void:
		retenue = false
	func lancer(n: int) -> void:
		numero = n
		vague_commencee.emit(n)


class FauxDragon extends Node3D:
	signal mort


func _init() -> void:
	_tout.call_deferred()


func _verifier(vrai: bool, quoi: String) -> void:
	if vrai:
		_reussis += 1
	else:
		_echecs += 1
		print("ÉCHEC : ", quoi)


func _attendre(condition: Callable, images := 900) -> bool:
	for i in images:
		if _immortel:
			root.get_node("Joueur").personnage.invulnerable = true
		if condition.call():
			return true
		await physics_frame
	return false


## Hors de l'évènement, ni dragon volant ni boss.
func _rien(carte: Node) -> bool:
	return not carte.get_node("Volant").visible and not carte.get_node("Boss").visible


## Champ d'un écran 16/9 : la fenêtre sans affichage est carrée et minuscule.
func _dans_le_champ(camera: Camera3D, point: Vector3) -> bool:
	var local := camera.global_transform.affine_inverse() * point
	var demi := tan(deg_to_rad(camera.fov) / 2.0)
	return local.z < 0.0 and absf(local.y / local.z) < demi and absf(local.x / local.z) < demi * 16.0 / 9.0


func _vers_le_lac(corps: Node3D) -> void:
	var vers := Vector3(100.0 - corps.global_position.x, 0.0, -105.0 - corps.global_position.z).normalized()
	var rig: Node3D = corps.camera_rig
	rig.tourner(angle_difference(rig.rotation.y, atan2(-vers.x, -vers.z)), 0.0, true)


func _au_loin() -> void:
	get_first_node_in_group("joueur").global_position = Vector3(0, 1, 0)


func _au_lac(ev: Node) -> void:
	ev.allure = 0.05
	ev._mise.allure = 0.05
	_verifier(await _poser_au_lac(ev), "une place pour la scène autour du lac")


## Pose le joueur à 40 m de la rive, face au lac, à l'angle donné. Vrai si une
## scène y tient.
func _poser_a(ev: Node, degres: float) -> bool:
	var corps: Node3D = get_first_node_in_group("joueur")
	var centre := Vector2(100, -105)
	var p: Vector2 = centre + (Vector2.ZERO - centre).normalized().rotated(deg_to_rad(degres)) * 65.0
	var haut := Vector3(p.x, 8.0, p.y)
	var sol := corps.get_world_3d().direct_space_state.intersect_ray(
		PhysicsRayQueryParameters3D.create(haut, haut + Vector3.DOWN * 20.0))
	if sol.is_empty():
		return false
	corps.global_position = sol["position"] + Vector3.UP * 0.2
	_vers_le_lac(corps)
	for i in 12:
		await physics_frame
	return ev._mise.place(corps.global_position, centre, 25.0) != null


func _poser_au_lac(ev: Node) -> bool:
	for degres in [0, 20, -20, 40, -40, 60, -60, 80, -80, 110, -110, 140, -140, 180]:
		if await _poser_a(ev, degres):
			return true
	return false


## La reprise d'une partie quittée est éteinte dans les données ; ce test
## l'allume pour la garder vérifiée, sauf dans _sans_reprise().
func _carte(manche: int, reprise := true) -> Array:
	var carte: Node = load("res://scenes/essai.tscn").instantiate()
	Catalogue.choisir_reglages("essai")  # avant de forcer : la carte, en s'ouvrant, oublierait le reste
	Catalogue.forcer_systeme("duel_dragons", false)  # la mécanique d'origine ; à deux : test_duel_dragons.gd
	var evenement: Node = carte.get_node("Essais/EvenementManche")
	# Les vrais acteurs sont remplacés par des doublures.
	for nom in ["Essais/DragonVolant", "Essais/IlesVolantes", "Essais/BossDragon"]:
		carte.get_node(nom).free()
	for nom in ["Iles", "Volant", "Boss"]:
		var noeud: Node3D = FauxDragon.new() if nom != "Iles" else Node3D.new()
		noeud.name = nom
		carte.add_child(noeud)
	evenement.acteurs = {"iles": NodePath("../../Iles"), "dragon_volant": NodePath("../../Volant"),
		"boss": NodePath("../../Boss")}
	evenement.fichier_memoire = FICHIER
	evenement.reprise_imposee = reprise
	evenement.allure = 0.05
	Evenement.manche_imposee = manche
	var attaques := FauxAttaques.new()
	carte.add_child(attaques)
	root.add_child(carte)
	current_scene = carte  # la foudre des îles se pose dans la scène en cours
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)  # la carte reste : on la regarde après la mort
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)
	for i in 10:
		await physics_frame
	return [carte, evenement, attaques]


func _fermer(carte: Node) -> void:
	current_scene = null
	carte.queue_free()
	for i in 3:
		await physics_frame


func _tout() -> void:
	root.size = Vector2i(1280, 720)
	DirAccess.remove_absolute(FICHIER)
	var joueur: Node = root.get_node("Joueur")
	var personnage = joueur.personnage

	# Manche 1 : rien du tout.
	var c: Array = await _carte(1)
	var carte: Node = c[0]
	var ev: Node = c[1]
	var iles: Node3D = carte.get_node("Iles")
	_verifier(not iles.visible and _rien(carte), "manche 1 : rien sur la carte")
	_verifier(c[2].journal.is_empty(), "manche 1 : attaques non touchées")
	await _fermer(carte)

	# Manche 10.
	c = await _carte(10)
	carte = c[0]; ev = c[1]; iles = carte.get_node("Iles")
	var attaques: Node = c[2]
	var corps: Node3D = get_first_node_in_group("joueur")
	_verifier(carte.get_node("Volant").visible, "le dragon volant est là dès le début")
	_verifier("repere_lac_evenement" in attaques.journal and "reprendre" in attaques.journal, "murs vers le lac")
	_verifier(not iles.visible and not carte.get_node("Boss").visible, "ni îles ni boss avant le lac")
	var rive: float = ev.distance_a_la_rive(corps.global_position)
	print("départ à %.0f m de la rive" % rive)
	_verifier(rive > 50.0, "le départ est à plus de 50 m de la rive")
	_verifier(get_nodes_in_group("repere_lac_evenement").size() == 1, "un repère au bord du lac")

	# Dix positions autour du lac : sorcier et boss dans le champ, rien devant.
	var vues := 0
	var essais := 0
	for k in 36:
		if vues >= 10:
			break
		var degres := k * 10.0
		ev.allure = 1.0
		essais += 1
		# Sans déclencher : on ne regarde que la place trouvée.
		ev.set_process(false)
		if not await _poser_a(ev, degres):
			continue
		var scene: Dictionary = ev._mise.place(corps.global_position, Vector2(100, -105), 25.0)
		# Le jeu tourne la vue vers la place trouvée : elle n'est pas toujours droit devant le lac.
		ev._scene = scene
		ev._tourner_vers_la_scene()
		for i in 75:  # une seconde, en douceur
			await physics_frame
		# Plus près que 28 m, faute de place : le haut de sa tête dépasse un peu (mise_en_scene.gd, DISTANCES).
		var tient_entier: bool = scene["portail"].distance_to(corps.global_position) >= 27.5
		var camera := root.get_viewport().get_camera_3d()
		var tout_vu: bool = [scene["sorcier"] + Vector3.UP * 3.0, scene["boss"] + Vector3.UP * 6.0,
				scene["boss"] + Vector3.UP * (10.3 if tient_entier else 7.0)].all(func(q): return _dans_le_champ(camera, q))
		_verifier(tout_vu, "à %d degrés : sorcier et boss dans le champ" % degres)
		var droite := camera.global_basis.x
		_verifier((scene["boss"] - scene["sorcier"]).dot(droite) > 8.0
			and (scene["sorcier"] - scene["porte_sorcier"]).dot(droite) > 1.0, "à %d degrés : de gauche à droite" % degres)
		_verifier(scene["boss"].distance_to(corps.global_position) >= 15.0, "à %d degrés : boss à 15 m au moins" % degres)
		vues += 1
	print("places trouvées : %d sur %d positions" % [vues, essais])
	ev._scene = {}
	_verifier(vues >= 10, "dix positions avec une place")
	ev.set_process(true)
	ev.allure = 0.5
	ev._mise.allure = 0.5
	_verifier(await _poser_au_lac(ev), "une place pour la scène")
	_verifier(await _attendre(func(): return personnage.invulnerable), "la scène commence près du lac")
	var pv: int = personnage.obtenir_pv()
	personnage.modifier_pv(-10000)
	_verifier(personnage.obtenir_pv() == pv, "rien ne tue pendant la scène")
	var ennemis := get_nodes_in_group("ennemis")
	_verifier(not ennemis.any(func(e): return e.get_parent() == ev), "le sorcier n'est pas un ennemi")
	_verifier(await _attendre(func(): return int(ev.memoire.etat.get("etape", 0)) == 2, 3000), "la scène se termine")
	var ordre := []
	for ligne in ["phrase : je_vous_vois", "phrase : neant", "phrase : mort", "rugissement"]:
		ordre.append(ev.journal.find(ligne))
	_verifier(ordre[0] >= 0 and ordre[0] < ordre[1] and ordre[1] < ordre[2] and ordre[2] < ordre[3],
		"journal : les phrases puis le rugissement %s" % [ordre])
	_verifier(iles.visible and is_equal_approx(iles.position.y, 0.0), "les îles sont sorties")
	_verifier(carte.get_node("Boss").visible, "le boss est invoqué")
	_verifier(not personnage.invulnerable, "de nouveau mortel")
	_verifier("pied_escalier_iles" in attaques.journal, "murs vers l'escalier")
	# Il repart pendant le rugissement et finit à la même seconde : un peu de marge.
	_verifier(await _attendre(func(): return ev.find_children("*", "OmniLight3D", true, false).is_empty(), 120),
		"portail et sorcier partis")
	_verifier(carte.get_node("Sun").light_energy < 1.0, "le ciel reste sombre")

	# Quitter et reprendre.
	await _fermer(carte)
	c = await _carte(0)
	carte = c[0]; ev = c[1]; attaques = c[2]
	_verifier(carte.get_node("Iles").visible and carte.get_node("Boss").visible, "reprise : îles et boss")
	_verifier(carte.get_node("Sun").light_energy < 1.0, "reprise : ciel sombre")
	_verifier("pied_escalier_iles" in attaques.journal, "reprise : murs vers l'escalier")

	# La barrière ferme l'escalier tant que le boss vit ; sa mort l'ouvre.
	for i in 5:
		await physics_frame
	_verifier(ev._barriere == null or ev._barriere.fermee, "boss vivant : fermé")
	# Un dragon mort le reste, puis les deux : c'est gagné.
	carte.get_node("Boss").mort.emit()
	await _fermer(carte)
	c = await _carte(0)
	carte = c[0]; ev = c[1]
	_verifier(not carte.get_node("Boss").visible and carte.get_node("Volant").visible, "le boss reste mort")
	carte.get_node("Volant").mort.emit()
	ev.allure = 0.05
	ev._mise.allure = 0.05
	ev._sur_atterrissage()
	_verifier(await _attendre(func(): return ev.memoire.etat.get("phase") == "combat" and not ev._en_cours),
		"dragon mort : le boss est relevé une dernière fois")
	carte.get_node("Boss").mort.emit()
	_verifier(await _attendre(func(): return int(ev.memoire.etat.get("etape", 0)) == 3), "victoire")
	_verifier(ev._barriere == null, "victoire : plus de barrière")
	for i in 30:
		await physics_frame
	_verifier(carte.get_node("Sun").light_energy > 1.19, "le ciel redevient clair")

	await _fermer(carte)

	# Avec un mécanisme de manches : 9, 10, gagner puis mourir, 11, 20, 30.
	DirAccess.remove_absolute(FICHIER)
	Evenement.manche_imposee = 0
	var vagues := FauxVagues.new()
	vagues.numero = 9
	root.add_child(vagues)
	c = await _carte(0)
	carte = c[0]; ev = c[1]
	_verifier(_rien(carte) and not vagues.retenue and not carte.get_node("Iles").visible, "manche 9 : rien")
	vagues.lancer(10)
	for i in 5:
		await physics_frame
	_verifier(carte.get_node("Volant").visible and vagues.retenue, "manche 10 : dragon, fin retenue")
	await _au_lac(ev)
	_verifier(await _attendre(func(): return int(ev.memoire.etat.get("etape", 0)) == 2), "manche 10 : scène")
	carte.get_node("Boss").mort.emit()
	for i in 5:
		await physics_frame
	_verifier(vagues.retenue, "un seul dragon mort : la manche continue")
	_verifier(ev.memoire.etat.get("phase") == "montee", "boss mort : la montée")
	for vol in 2:
		ev._sur_atterrissage()
		_verifier(await _attendre(func(): return ev.memoire.etat.get("phase") == "combat" and not ev._en_cours),
			"tour %d : le boss est relevé" % (vol + 1))
		_verifier(int(ev.memoire.etat.get("releves", 0)) == vol + 1, "tour %d compté" % (vol + 1))
		_verifier("phrase : leve_toi" in ev.journal, "tour %d : lève-toi" % (vol + 1))
		carte.get_node("Boss").mort.emit()
		for i in 5:
			await physics_frame
	carte.get_node("Volant").mort.emit()
	ev._sur_atterrissage()
	_verifier(await _attendre(func(): return int(ev.memoire.etat.get("etape", 0)) == 3),
		"dragon mort en vol : victoire à l'atterrissage, manche 10 gagnée")
	_verifier(int(ev.memoire.etat.get("releves", 0)) == 2, "sans dernière résurrection")
	_verifier(not vagues.retenue, "gagnée : la manche peut finir")
	personnage.modifier_pv(-10000)
	await _fin_de_la_mort()
	personnage.definir_pv(personnage.obtenir_pv_max())
	vagues.lancer(1)
	_verifier(carte.get_node("Iles").visible and _rien(carte), "mort après la victoire : les îles restent")
	vagues.lancer(11)
	_verifier(carte.get_node("Iles").visible and _rien(carte) and not vagues.retenue, "manche 11 : îles seules")

	# Mourir pendant la manche 10, sans que la manche change : tout repart.
	vagues.lancer(10)
	_au_loin()
	for i in 5:
		await physics_frame
	await _au_lac(ev)
	_verifier(await _attendre(func(): return int(ev.memoire.etat.get("etape", 0)) == 2), "nouvelle 10 : scène")
	carte.get_node("Boss").mort.emit()
	_au_loin()
	personnage.modifier_pv(-10000)
	await _fin_de_la_mort()
	_verifier(not ev.memoire.etat.has("morts") and int(ev.memoire.etat.get("etape", 0)) <= 1
		and not carte.get_node("Boss").visible, "mort pendant la 10 : boss et étapes oubliés")
	personnage.definir_pv(personnage.obtenir_pv_max())

	# Quitter et reprendre pendant la 20 ; puis la 30.
	for numero in [20, 30]:
		vagues.lancer(numero)
		_au_loin()
		for i in 5:
			await physics_frame
		_verifier(carte.get_node("Iles").visible and carte.get_node("Volant").visible
			and not carte.get_node("Boss").visible, "manche %d : départ" % numero)
		await _au_lac(ev)
		_verifier(await _attendre(func(): return int(ev.memoire.etat.get("etape", 0)) == 2), "manche %d : boss" % numero)
		await _fermer(carte)
		c = await _carte(0)
		carte = c[0]; ev = c[1]
		_verifier(carte.get_node("Boss").visible and int(ev.memoire.etat.get("etape", 0)) == 2
			and vagues.retenue, "manche %d reprise" % numero)
	await _fermer(carte)
	vagues.free()

	# Fichier abîmé : la partie démarre quand même.
	for abime in ["{n'importe quoi", "[1, 2]", "{\"manche\": \"x\", \"etat\": 3, \"acquis\": null}"]:
		FileAccess.open(FICHIER, FileAccess.WRITE).store_string(abime)
		c = await _carte(1)
		_verifier(c[1].memoire.etat.is_empty() and c[1].memoire.acquis.is_empty() and get_first_node_in_group("joueur") != null, "fichier abîmé : " + abime)
		await _fermer(c[0])

	# Modèle du sorcier absent : la scène va quand même au bout.
	DirAccess.remove_absolute(FICHIER)
	Sorcier.chemin_modele = "res://absent.glb"
	c = await _carte(10)
	ev = c[1]
	await _au_lac(ev)
	_verifier(await _attendre(func(): return int(ev.memoire.etat.get("etape", 0)) == 2), "sans modèle : scène finie")
	_verifier(not personnage.invulnerable and c[0].get_node("Boss").visible, "sans modèle : la partie continue")
	await _fermer(c[0])

	await _sans_reprise()
	await _vrais_acteurs()

	DirAccess.remove_absolute(FICHIER)
	print("%d réussis, %d échecs" % [_reussis, _echecs])
	quit(1 if _echecs else 0)


## Le parcours du joueur, sans reprise : victoire, puis la vague 20.
func _sans_reprise() -> void:
	DirAccess.remove_absolute(FICHIER)
	Evenement.manche_imposee = 0
	var vagues := FauxVagues.new()
	root.add_child(vagues)
	var c: Array = await _carte(0, false)
	var carte: Node = c[0]
	var ev: Node = c[1]
	vagues.lancer(10)
	_au_loin()
	for i in 5:
		await physics_frame
	await _au_lac(ev)
	_verifier(await _attendre(func(): return int(ev.memoire.etat.get("etape", 0)) == 2), "sans reprise : scène")
	carte.get_node("Boss").mort.emit()
	for i in 5:
		await physics_frame
	carte.get_node("Volant").mort.emit()
	ev._sur_atterrissage()
	_verifier(await _attendre(func(): return ev.memoire.etat.get("phase") == "combat" and not ev._en_cours),
		"sans reprise : un dernier boss")
	carte.get_node("Boss").mort.emit()
	_verifier(await _attendre(func(): return int(ev.memoire.etat.get("etape", 0)) == 3), "sans reprise : victoire")
	vagues.lancer(20)
	_au_loin()
	for i in 5:
		await physics_frame
	_verifier(carte.get_node("Iles").visible and carte.get_node("Volant").visible
		and not carte.get_node("Boss").visible, "sans reprise : manche 20, départ")
	await _au_lac(ev)
	_verifier(await _attendre(func(): return int(ev.memoire.etat.get("etape", 0)) == 2), "sans reprise : manche 20, boss")
	_verifier(not FileAccess.file_exists(FICHIER), "sans reprise : rien n'est écrit")
	await _fermer(carte)
	vagues.free()


## La carte telle quelle : îles, boss, barrière et dragon volant véritables.
func _vrais_acteurs() -> void:
	DirAccess.remove_absolute(FICHIER)
	Sorcier.chemin_modele = "res://assets/quaternius/sorcier/sorcier.glb"
	Evenement.manche_imposee = 0
	var carte: Node = load("res://scenes/essai.tscn").instantiate()
	Catalogue.choisir_reglages("essai")  # avant de forcer : la carte, en s'ouvrant, oublierait le reste
	Catalogue.forcer_systeme("duel_dragons", false)  # la mécanique d'origine ; à deux : test_duel_dragons.gd
	var ev: Node = carte.get_node("Essais/EvenementManche")
	ev.fichier_memoire = FICHIER
	ev.allure = 0.05
	root.add_child(carte)
	current_scene = carte  # la foudre des îles se pose dans la scène en cours
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)  # la carte reste : on la regarde après la mort
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)
	for i in 30:
		await physics_frame
	var personnage = root.get_node("Joueur").personnage
	_verifier(not ev.est_la_manche() and not carte.get_node("Essais/BossDragon").visible
		and not carte.get_node("Essais/DragonVolant").visible, "carte d'essai : vierge avant l'évènement")
	_verifier(get_nodes_in_group("vagues").size() == 1, "carte d'essai : les vagues sont là")
	# La vraie commande, comme au terminal.
	var commandes: GDScript = load("res://scripts/commandes_terminal.gd")
	print("réponse à /vague 10 : ", commandes.executer("/vague 10"))
	_verifier(await _attendre(func(): return ev.est_la_manche()), "la vague 10 commence")
	for i in 10:
		await physics_frame
	_verifier(ev.est_la_manche() and not carte.get_node("Essais/BossDragon").visible,
		"/vague 10 lance l'évènement, le boss attend")
	await _au_lac(ev)
	_verifier(await _attendre(func(): return int(ev.memoire.etat.get("etape", 0)) == 2, 3000), "vrais acteurs : scène")
	_immortel = true
	var iles: Node3D = carte.get_node("Essais/IlesVolantes")
	var boss: Node3D = ev._corps_du_boss()
	_verifier(iles.visible and iles.can_process(), "vraies îles en place")
	_verifier(boss.is_visible_in_tree() and boss.can_process(), "vrai boss présent")
	_verifier(boss.find_children("*", "MeshInstance3D", true, false).all(
		func(m): return m.get_surface_override_material_count() == 0 or not m.get_surface_override_material(0) is ShaderMaterial),
		"plus de plan de coupe sur le boss")
	_verifier(ev._barriere != null and ev._barriere.fermee, "vraie barrière fermée")
	for tour in 3:
		boss = ev._corps_du_boss()
		boss.subir_degats(100000)
		_verifier(await _attendre(func(): return ev.memoire.etat.get("phase") == "montee"), "tour %d : boss tué" % tour)
		if tour == 2:
			# Le dragon vert est mort en vol : on gagne en se posant, sans dernier boss.
			ev._acteur("dragon_volant").get_node("Attaques").dragon_mort.emit()
			ev._sur_atterrissage()
			_verifier(await _attendre(func(): return int(ev.memoire.etat.get("etape", 0)) == 3), "vrais acteurs : victoire")
			break
		ev._sur_atterrissage()
		_verifier(await _attendre(func(): return ev.memoire.etat.get("phase") == "combat" and not ev._en_cours, 3000),
			"tour %d : boss relevé" % tour)
		_verifier(ev._corps_du_boss().est_vivant(), "tour %d : il est vivant" % tour)
		# Il se relève pendant 2,5 s, intouchable.
		for i in 200:
			personnage.invulnerable = true
			await physics_frame
	_immortel = false
	personnage.invulnerable = false
	personnage.modifier_pv(-100000)
	await _fin_de_la_mort()
	personnage.definir_pv(personnage.obtenir_pv_max())
	for ligne in ev.journal:
		print("  journal | ", ligne)
	await _fermer(carte)


# Après un coup mortel : la remise à neuf a lieu quand l'écran est noir, puis
# l'image revient (voir retour_au_spawn.gd).
func _fin_de_la_mort() -> void:
	var retour := get_first_node_in_group("retour_au_spawn")
	for i in 900:
		if retour == null or not retour.en_cours():
			break
		await physics_frame
	for i in 5:
		await physics_frame
