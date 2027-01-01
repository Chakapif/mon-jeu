extends SceneTree
## Le retour au sol, sur la vraie carte d'essai : vrai boss, vrai tremplin, vrai
## vol, vrai sort sur le dragon volant, vrai atterrissage.
## Lancer : godot --headless --fixed-fps 60 --path . -s res://scripts/test_retour_au_sol.gd

const Sorcier := preload("res://scripts/sorcier.gd")
const FICHIER := "user://test_retour.json"
const SORT := "boule_de_feu"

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
	_carte = load("res://scenes/essai.tscn").instantiate()
	Catalogue.choisir_reglages("essai")  # avant de forcer : la carte, en s'ouvrant, oublierait le reste
	root.get_node("Joueur").relire_donnees()  # ce que la carte fait quand elle change de réglages (main.gd)
	Catalogue.forcer_systeme("duel_dragons", false)  # la mécanique d'origine ; à deux : test_duel_dragons.gd
	_ev = _carte.find_child("EvenementManche", true, false)
	_ev.fichier_memoire = FICHIER
	_ev.reprise_imposee = true  # éteinte dans les données
	root.add_child(_carte)
	Catalogue.forcer_systeme("coups_plafonnes", false)  # la règle d'origine ; plafonnés : test_dragons_un_coup.gd
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)  # la carte reste : on la regarde après la mort
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)
	current_scene = _carte
	for i in 60:
		await physics_frame
	# Les vies se comparent à l'unité près : l'arme ne frappe pas toute seule.
	for auto in root.find_children("CoupAutomatique", "", true, false):
		auto.free()


func _joueur() -> CharacterBody3D:
	return get_first_node_in_group("joueur")


func _combat_dragon() -> Node:
	return get_first_node_in_group("dragon_combat")


func _barre_dragon() -> int:
	return _combat_dragon()._barre.valeur()


func _pv_dragon() -> int:
	return _combat_dragon().cible.personnage.obtenir_pv()


## De "/vague 10" à la fin de la scène du sorcier.
func _jusqu_au_combat(quoi: String) -> void:
	var commandes: GDScript = load("res://scripts/commandes_terminal.gd")
	commandes.executer("/vague 10")
	_verifier(await _attendre(func(): return _ev.est_la_manche()), quoi + " : la vague 10 commence")
	for i in 10:
		await physics_frame
	await _au_lac(_ev)
	_immortel = true
	_verifier(await _attendre(func(): return int(_ev.memoire.etat.get("etape", 0)) == 2, 4000), quoi + " : la scène se joue")


func _tremplin() -> Node3D:
	for noeud in _carte.get_node("Essais/IlesVolantes").get_children():
		if "vol_de_combat" in noeud:
			return noeud
	return null


## Tue le boss, puis prend le vrai tremplin jusqu'au vol de combat.
func _tuer_et_decoller(quoi: String) -> void:
	var boss: Node3D = _ev._corps_du_boss()
	# Il se relève 2,5 s, intouchable.
	await _attendre(func(): return false, 200)
	boss.subir_degats(100000)
	_verifier(await _attendre(func(): return _ev.memoire.etat.get("phase") == "montee"), quoi + " : boss tué")
	for i in 5:
		await physics_frame
	var vol: Node = _joueur().get_node("VolPlane")
	var tremplin := _tremplin()
	_verifier(tremplin != null and tremplin.vol_de_combat, quoi + " : le tremplin donne le vol de combat")
	_joueur().velocity = Vector3.ZERO
	_joueur().global_position = tremplin.global_position + Vector3.UP * 0.1
	_verifier(await _attendre(func(): return vol.actif(), 120), quoi + " : le tremplin lance")
	_verifier(await _attendre(func(): return vol.en_vol_de_combat(), 300), quoi + " : vol de combat")


## Un vrai sort sur le dragon volant, en vol.
func _frapper(quoi: String) -> void:
	# Il vient à la hauteur du joueur.
	await _attendre(func(): return false, 240)
	var cible: Node3D = _combat_dragon().cible
	var combat: Node = _joueur().get_node("CombatJoueur")
	_joueur().get_node("Ciblage").choisir(cible)
	var avant := _pv_dragon()
	var parti := false
	for essai in 4:
		parti = combat.lancer(SORT) or parti
		if await _attendre(func(): return _pv_dragon() < avant, 60):
			break
	_verifier(parti, quoi + " : le sort part en l'air")
	_verifier(_pv_dragon() < avant, "%s : le dragon perd de la vie (%d puis %d)" % [quoi, avant, _pv_dragon()])


## Le vol de combat fini, le dragon reste blessable pendant toute la descente.
func _frapper_en_descente(quoi: String) -> void:
	var vol: Node = _joueur().get_node("VolPlane")
	_verifier(await _attendre(func(): return vol.etat == vol.Etat.RETOUR, 900), quoi + " : en descente")
	for i in 5:
		await physics_frame
	_verifier(_combat_dragon().cible.touchable, quoi + " : le dragon reste blessable en descente")
	var combat: Node = _joueur().get_node("CombatJoueur")
	_joueur().get_node("Ciblage").choisir(_combat_dragon().cible)
	var avant := _pv_dragon()
	for essai in 8:  # la recharge finit parfois en route, puis il faut le temps de l'incantation
		combat.lancer(SORT)
		if await _attendre(func(): return _pv_dragon() < avant, 45):
			break
	_verifier(_pv_dragon() < avant, "%s : un sort en descente le blesse (%d puis %d)" % [quoi, avant, _pv_dragon()])


## Laisse le vol se finir seul, ou le mène sur une île ; puis attend le boss.
func _atterrir(quoi: String, sur_une_ile := false) -> void:
	var vol: Node = _joueur().get_node("VolPlane")
	var relevees := int(_ev.memoire.etat.get("releves", 0))
	var lignes: int = _ev.journal.size()
	if sur_une_ile:
		var iles: Node3D = _carte.get_node("Essais/IlesVolantes")
		vol.definir_point_de_chute(null)
		_joueur().global_position = iles.to_global(iles.centre(3)) + Vector3.UP * 4.0
	_verifier(await _attendre(func(): return not vol.actif() and _joueur().is_on_floor(), 2400), quoi + " : au sol")
	print("  %s : posé en %s" % [quoi, _joueur().global_position])
	_verifier(await _attendre(func(): return _ev.memoire.etat.get("phase") == "combat" and not _ev._en_cours, 1500), quoi + " : retour au combat")
	var suite: Array = _ev.journal.slice(lignes)
	_verifier("phrase : leve_toi" in suite, quoi + " : le sorcier revient")
	_verifier(int(_ev.memoire.etat.get("releves", 0)) == relevees + 1 and _ev._corps_du_boss().est_vivant(), quoi + " : le boss est relevé")
	_verifier(_ev._barriere != null and _ev._barriere.fermee, quoi + " : la barrière se referme")


## La vie du dragon ne remonte pas, même longtemps après.
func _sans_soin(quoi: String, attendu: int) -> void:
	_verifier(_pv_dragon() == attendu and _barre_dragon() == attendu,
		"%s : vie et barre gardées (%d attendu, vie %d, barre %d)" % [quoi, attendu, _pv_dragon(), _barre_dragon()])
	var combat := _combat_dragon()
	combat._sans_coup = float(combat.reglages["soin_apres_s"]) + 1.0
	for i in 5:
		await physics_frame
	_verifier(_pv_dragon() == attendu, "%s : pas de soin un moment après (vie %d)" % [quoi, _pv_dragon()])


func _tout() -> void:
	DirAccess.remove_absolute(FICHIER)
	Sorcier.chemin_modele = "res://assets/quaternius/sorcier/sorcier.glb"
	await _ouvrir_la_carte()
	await _jusqu_au_combat("départ")

	# Premier tour : le vol se finit seul, près du boss.
	await _tuer_et_decoller("tour 1")
	await _frapper("tour 1")
	await _frapper_en_descente("tour 1")
	await _atterrir("tour 1")
	_verifier(not _combat_dragon().cible.touchable, "tour 1 : au sol, le dragon est de nouveau intouchable")
	var vie := _pv_dragon()
	await _sans_soin("tour 1", vie)

	# Deuxième tour : atterrissage sur une île.
	await _tuer_et_decoller("tour 2")
	_verifier(_pv_dragon() == vie, "tour 2 : même vie au décollage (%d puis %d)" % [vie, _pv_dragon()])
	await _frapper("tour 2")
	vie = _pv_dragon()
	await _atterrir("tour 2, sur une île", true)
	await _sans_soin("tour 2", vie)

	# La partie quittée et reprise : la vie du dragon est la même.
	await _fermer(_carte)
	_immortel = false
	await _ouvrir_la_carte()
	_immortel = true
	for i in 30:
		await physics_frame
	await _sans_soin("partie reprise", vie)

	# Victoire : le dragon tombe au troisième vol, sans dernière résurrection.
	await _tuer_et_decoller("fin")
	await _attendre(func(): return false, 240)
	_combat_dragon().cible.subir_degats(100000)
	_verifier(await _attendre(func(): return "dragon_volant" in _ev.memoire.etat.get("morts", [])), "fin : le dragon volant meurt en vol")
	_verifier(await _attendre(func(): return int(_ev.memoire.etat.get("etape", 0)) == 3, 3000), "victoire")

	# Le joueur meurt, puis nouveau "/vague 10" : tout repart, le retour marche.
	await _fermer(_carte)
	DirAccess.remove_absolute(FICHIER)
	await _ouvrir_la_carte()
	await _jusqu_au_combat("avant la mort")
	# Abandon : une autre vague, puis de nouveau la 10.
	load("res://scripts/commandes_terminal.gd").executer("/vague 9")
	for i in 30:
		await physics_frame
	await _jusqu_au_combat("après abandon")
	await _attendre(func(): return false, 5)
	var vie_du_boss: int = _ev._corps_du_boss().pv_max
	await _tuer_et_decoller("après abandon")
	await _atterrir("après abandon")
	_immortel = false
	var personnage = root.get_node("Joueur").personnage
	personnage.invulnerable = false
	personnage.modifier_pv(-1000000)
	await _fin_de_la_mort()
	personnage.definir_pv(personnage.obtenir_pv_max())
	_verifier(int(_ev.memoire.etat.get("etape", 0)) == 0, "mort du joueur : tout recommence")
	await _jusqu_au_combat("après la mort")
	_verifier(_pv_dragon() == _combat_dragon().cible.personnage.obtenir_pv_max(), "après la mort : dragon à pleine vie")
	await _attendre(func(): return false, 5)
	_verifier(_ev._corps_du_boss().pv_max == vie_du_boss,
		"après la mort : le boss repart avec la vie du premier tour (%d, voulu %d)" % [_ev._corps_du_boss().pv_max, vie_du_boss])
	await _tuer_et_decoller("après la mort")
	await _frapper("après la mort")
	await _atterrir("après la mort")

	for ligne in _ev.journal:
		print("  journal | ", ligne)
	print("%d réussis, %d échecs" % [_reussis, _echecs])
	DirAccess.remove_absolute(FICHIER)
	quit(1 if _echecs > 0 else 0)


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
