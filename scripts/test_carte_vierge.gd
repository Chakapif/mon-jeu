extends SceneTree
## La carte d'essai s'ouvre vierge, et le redevient après abandon, mort ou
## relance ; « /vague 10 » amène tout, depuis le début.
## Lancer : godot --headless --fixed-fps 60 --path . -s res://scripts/test_carte_vierge.gd

const Coulisses := preload("res://scripts/coulisses.gd")
const Sorcier := preload("res://scripts/sorcier.gd")
const FICHIER := "user://test_vierge.json"

var _echecs := 0
var _reussis := 0
var _immortel := false
var _carte: Node
var _ev: Node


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



func _vers_le_lac(corps: Node3D) -> void:
	var vers := Vector3(100.0 - corps.global_position.x, 0.0, -105.0 - corps.global_position.z).normalized()
	var rig: Node3D = corps.camera_rig
	rig.tourner(angle_difference(rig.rotation.y, atan2(-vers.x, -vers.z)), 0.0, true)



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



func _au_lac(ev: Node) -> void:
	ev.allure = 0.05
	ev._mise.allure = 0.05
	_verifier(await _poser_au_lac(ev), "une place pour la scène autour du lac")



func _fermer(carte: Node) -> void:
	carte.queue_free()
	for i in 3:
		await physics_frame



func _ouvrir_la_carte() -> void:
	Catalogue.choisir_reglages("essai")  # avant de forcer : la carte, en s'ouvrant, oublierait le reste
	Catalogue.forcer_systeme("duel_dragons", false)  # la mécanique d'origine ; à deux : test_duel_dragons.gd
	_carte = load("res://scenes/essai.tscn").instantiate()
	_ev = _carte.find_child("EvenementManche", true, false)
	_ev.fichier_memoire = FICHIER
	root.add_child(_carte)
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)  # la carte reste : on la regarde après la mort
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)
	current_scene = _carte
	for i in 60:
		await physics_frame


func _joueur() -> CharacterBody3D:
	return get_first_node_in_group("joueur")


func _combat_dragon() -> Node:
	return get_first_node_in_group("dragon_combat")


func _jusqu_au_combat(quoi: String) -> void:
	var commandes: GDScript = load("res://scripts/commandes_terminal.gd")
	commandes.executer("/vague 10")
	_verifier(await _attendre(func(): return _ev.est_la_manche()), quoi + " : la vague 10 commence")
	for i in 10:
		await physics_frame
	await _au_lac(_ev)
	_immortel = true
	_verifier(await _attendre(func(): return int(_ev.memoire.etat.get("etape", 0)) == 2, 4000), quoi + " : la scène se joue")


func _acteur(nom: String) -> Node3D:
	return _carte.get_node("Essais/" + nom)


func _images(n: int) -> void:
	for i in n:
		if _immortel:
			root.get_node("Joueur").personnage.invulnerable = true
		await physics_frame


func _mourir(quoi: String) -> void:
	_immortel = false
	var personnage = root.get_node("Joueur").personnage
	personnage.invulnerable = false
	personnage.modifier_pv(-1000000)
	await _fin_de_la_mort()
	_vierge(quoi)


# La remise à neuf a lieu quand l'écran est noir (voir retour_au_spawn.gd).
func _fin_de_la_mort() -> void:
	var retour: Node = _joueur().get_node("RetourAuSpawn")
	_verifier(await _attendre(func(): return not retour.en_cours()), "la scène de la mort se termine")
	await _images(60)


## Une mort rend l'état d'une partie neuve, puis « /vague 10 » rejoue tout.
func _morts_a_chaque_etape() -> void:
	for moment in ["la scène", "le combat", "le vol", "la descente", "lève-toi", "la résurrection", "la victoire"]:
		var quoi: String = "mort pendant " + moment
		if moment == "la scène":
			var avant_scene: int = _ev.journal.size()
			await _commande("/vague 10")
			_verifier(await _poser_au_lac(_ev), quoi + " : au lac")
			_verifier(await _attendre(func(): return "phrase : je_vous_vois" in _ev.journal.slice(avant_scene), 3000),
					quoi + " : commencée")
		else:
			await _jusqu_au_combat(quoi)
			await _images(200)
		if moment in ["le vol", "la descente", "lève-toi", "la résurrection"]:
			_ev._corps_du_boss().subir_degats(100000)
			_verifier(await _attendre(func(): return _ev.memoire.etat.get("phase") == "montee"), quoi + " : boss tué")
		if moment == "la descente":
			_au_loin()
			await _images(30)
		if moment in ["lève-toi", "la résurrection"]:
			var avant: int = _ev.journal.size()
			_ev._sur_atterrissage()
			var repere := "phrase : leve_toi" if moment == "lève-toi" else "barrière fermée"
			_verifier(await _attendre(func(): return _ev.journal.slice(avant).any(
					func(l): return l.begins_with(repere)), 1500), quoi + " : atteint")
		if moment == "la victoire":
			_ev._corps_du_boss().subir_degats(100000)
			await _images(30)
			_combat_dragon().cible.touchable = true
			_combat_dragon().cible.plancher = 0
			_combat_dragon().cible.subir_degats(100000)
			await _images(30)
			_ev._sur_atterrissage()
			_verifier(await _attendre(func(): return int(_ev.memoire.etat.get("etape", 0)) == 3, 1500), quoi + " : gagnée")
		await _mourir(quoi)
		_au_loin()
	var avant_fin: int = _ev.journal.size()
	await _jusqu_au_combat("après toutes les morts")
	await _images(300)
	_verifier("phrase : neant" in _ev.journal.slice(avant_fin), "après toutes les morts : scène complète")
	_verifier(_ev._corps_du_boss().global_position.y < 3.0, "après toutes les morts : boss posé")
	await _mourir("dernière mort")


func _au_loin() -> void:
	_joueur().global_position = Vector3(0, 1, 0)


## Douze places à moins de 50 m du lac (dont quatre au bord), quatre regards.
func _partout_au_bord_du_lac() -> void:
	var quand: Dictionary = _ev._fiche["etapes"][1]["quand"]
	var centre := Vector2(100, -105)
	var vers_depart := (Vector2.ZERO - centre).normalized()
	var pire := 0.0
	var joueur := _joueur()
	var allure_avant: float = _ev.allure
	_ev.allure = 1.0
	_ev.set_process(false)
	_immortel = true
	for k in 12:
		var rive: float = [2.0, 5.0, 8.0, -3.0, 15.0, 22.0, 30.0, 40.0, 48.0, 12.0, 35.0, 45.0][k]
		var p := centre + vers_depart.rotated(deg_to_rad(k * 30.0)) * (25.0 + rive)
		var sol := joueur.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(
				Vector3(p.x, 8.0, p.y), Vector3(p.x, -12.0, p.y)))
		var ou := "rive %.0f m, %d degrés" % [rive, k * 30]
		for regard in 4:
			joueur.global_position = (sol["position"] if not sol.is_empty() else Vector3(p.x, 0.0, p.y)) + Vector3.UP * 0.2
			var vers := Vector3(centre.x - p.x, 0.0, centre.y - p.y)
			var rig: Node3D = joueur.camera_rig
			rig.tourner(angle_difference(rig.rotation.y, atan2(-vers.x, -vers.z) + regard * PI / 2.0), 0.0, true)
			await _images(10)
			_ev._attente_lac = 0.0
			var images := 0
			while images < 300 and not _ev._scene_prete(quand, 1.0 / 60.0):
				root.get_node("Joueur").personnage.invulnerable = true  # squelettes du monde
				await physics_frame
				images += 1
			pire = maxf(pire, images / 60.0)
			_verifier(images <= 180, "%s, regard %d : la scène part (%.1f s)" % [ou, regard, images / 60.0])
			if images > 180:
				continue
			_ev._tourner_vers_la_scene()
			await _images(90)
			var camera := root.get_viewport().get_camera_3d()
			_verifier([_ev._scene["sorcier"] + Vector3.UP * 3.0, _ev._scene["boss"] + Vector3.UP * 5.0].all(
					func(q): return camera.is_position_in_frustum(q)), "%s, regard %d : scène visible" % [ou, regard])
	print("délai maximal mesuré : %.2f s" % pire)
	_immortel = false
	root.get_node("Joueur").personnage.invulnerable = false
	_ev.allure = allure_avant
	_ev.set_process(true)
	_au_loin()


func _places() -> Array:
	var boss: Node3D = _ev._corps_du_boss()
	var places := [_acteur("BossDragon").transform, boss.transform, _acteur("DragonVolant").transform,
		_acteur("IlesVolantes").transform.basis]
	for ile in _acteur("IlesVolantes").get_children():
		if ile is Node3D:
			places.append(ile.transform)
	return places


func _verifier_iles() -> bool:
	return absf(_acteur("IlesVolantes").position.y - _ev._emergences["iles"]._hauteur) < 0.01


## Ni boss, ni dragon volant, ni îles, ni barrière, ni attaque, ni repère.
func _vierge(quoi: String) -> void:
	for nom in ["BossDragon", "DragonVolant", "IlesVolantes"]:
		var acteur := _acteur(nom)
		_verifier(not acteur.is_visible_in_tree() or nom == "IlesVolantes" and acteur.position.y < -30.0,
			"%s : %s invisible" % [quoi, nom])
		if nom != "IlesVolantes":
			_verifier(not acteur.can_process() and Coulisses.y_est(acteur), "%s : %s à l'arrêt" % [quoi, nom])
	_verifier(get_nodes_in_group("ennemis").all(func(e):
		return not (_acteur("BossDragon").is_ancestor_of(e) or _acteur("DragonVolant").is_ancestor_of(e)) \
			or Coulisses.y_est(e)), quoi + " : ni Tab ni les cartes ne les voient")
	_verifier(_carte.find_children("*", "CanvasLayer", true, false).all(func(c):
		return not c.visible or c.get_script() == null or not c.get_script().resource_path.ends_with("barre_boss.gd")),
		quoi + " : aucune barre de boss")
	_verifier(_carte.find_children("ZoneBoss", "", true, false).is_empty(), quoi + " : aucune zone d'attaque")
	_verifier(_ev._barriere == null, quoi + " : pas de barrière")
	_verifier(_carte.get_node("Sun").light_energy > 1.19, quoi + " : ciel normal")


func _present(quoi: String) -> void:
	_verifier(_acteur("BossDragon").is_visible_in_tree() and _ev._corps_du_boss().est_vivant(), quoi + " : le boss est là, debout")
	_verifier(_acteur("DragonVolant").is_visible_in_tree() and _acteur("DragonVolant").can_process(), quoi + " : le dragon volant est là")
	_verifier(_acteur("IlesVolantes").is_visible_in_tree(), quoi + " : les îles sont là")
	_verifier(_ev._barriere != null and _ev._barriere.fermee, quoi + " : la barrière est fermée")
	_verifier("phrase : je_vous_vois" in _ev.journal and "phrase : neant" in _ev.journal, quoi + " : la scène est jouée")


func _commande(texte: String) -> void:
	load("res://scripts/commandes_terminal.gd").executer(texte)
	await _images(30)


func _tout() -> void:
	# Comme après une partie laissée en plein combat.
	var reste := FileAccess.open(FICHIER, FileAccess.WRITE)
	reste.store_string(JSON.stringify({"manche": 10, "acquis": {"iles": true},
		"etat": {"etape": 2, "phase": "montee", "morts": ["boss"]}}))
	reste.close()
	root.get_node("Joueur").vague = 10
	Sorcier.chemin_modele = "res://assets/quaternius/sorcier/sorcier.glb"
	await _ouvrir_la_carte()
	var pv: int = root.get_node("Joueur").personnage.obtenir_pv()
	await _images(2400)
	_vierge("à l'ouverture, 40 s")
	var places := _places()
	_verifier(root.get_node("Joueur").personnage.obtenir_pv() >= pv, "à l'ouverture : aucune attaque reçue")

	await _jusqu_au_combat("/vague 10")
	await _images(60)
	_present("/vague 10")
	print("ÉTAPE ouverture et /vague 10 : %d réussis, %d échecs" % [_reussis, _echecs])

	# Abandon, boss tué : tout repart, et le boss revient entier.
	await _images(200)
	_ev._corps_du_boss().subir_degats(100000)
	await _images(30)
	await _commande("/vague stop")
	_immortel = false
	_vierge("abandon")
	await _jusqu_au_combat("après abandon")
	await _images(60)
	_present("après abandon")
	_verifier(_ev._corps_du_boss().personnage.obtenir_pv() == _ev._corps_du_boss().pv_max, "après abandon : boss à pleine vie")

	# Victoire.
	await _images(200)
	_ev._corps_du_boss().subir_degats(100000)
	await _images(30)
	_combat_dragon().cible.touchable = true
	_combat_dragon().cible.plancher = 0
	_combat_dragon().cible.subir_degats(100000)
	await _images(30)
	# Le dragon vert est mort en vol : pas de dernier boss, on gagne en se posant.
	_ev._sur_atterrissage()
	_verifier(await _attendre(func(): return int(_ev.memoire.etat.get("etape", 0)) == 3, 1500), "victoire")
	await _commande("/vague stop")
	_verifier(_acteur("IlesVolantes").is_visible_in_tree(), "après la victoire : les îles restent")
	_verifier(not _acteur("BossDragon").is_visible_in_tree() and not _acteur("DragonVolant").is_visible_in_tree(), "après la victoire : plus de boss ni de dragon")

	# Mort en plein combat.
	await _jusqu_au_combat("avant la mort")
	await _images(60)
	_immortel = false
	var personnage = root.get_node("Joueur").personnage
	personnage.invulnerable = false
	var ancien := _acteur("BossDragon")
	personnage.modifier_pv(-1000000)
	# Le coup mortel vient souvent d'un acteur : il ne part pas en plein geste.
	_verifier(ancien.is_inside_tree(), "mort : rien n'est retiré pendant le coup")
	await _fin_de_la_mort()
	_vierge("mort")
	_verifier(_places() == places, "mort : boss, dragon et îles à leur place d'origine %s / %s" % [_places(), places])

	await _morts_a_chaque_etape()
	await _partout_au_bord_du_lac()

	# Carte quittée en plein combat, puis rouverte.
	await _jusqu_au_combat("deuxième scène")
	await _images(300)
	var corps: Node3D = _ev._corps_du_boss()
	_verifier(corps.global_position.y < 3.0, "deuxième scène : le boss est au sol (y = %.1f)" % corps.global_position.y)
	_verifier(_verifier_iles(), "deuxième scène : les îles à leur hauteur")
	_verifier(_combat_dragon().vie_gardee()[0] == _combat_dragon().cible.personnage.obtenir_pv_max(), "dragon à pleine vie")
	await _fermer(_carte)
	_immortel = false
	await _ouvrir_la_carte()
	await _images(120)
	_vierge("carte rouverte")

	print("%d réussis, %d échecs" % [_reussis, _echecs])
	DirAccess.remove_absolute(FICHIER)
	quit(1 if _echecs > 0 else 0)
