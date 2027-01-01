extends SceneTree
## =============================================================================
## test_facon_regles.gd — Une façon de jouer : ses coups, sa fragilité, et le héros rendu tel quel
## =============================================================================
##   godot --headless --path . -s res://scripts/test_facon_regles.gd

const Calques := preload("res://scripts/calques.gd")
const Cartes := preload("res://scripts/cartes.gd")
const Commandes := preload("res://scripts/commandes_terminal.gd")
const Groupees := preload("res://scripts/commandes_groupees.gd")
const CHEMIN := "user://test_facon_regles.json"
const CARNET := "user://test_facon_regles.cfg"
const ICI := Vector3(0.0, 1.0, 12.0)

var _echecs := 0
var _nb := 0
var _donnees: Node
var _carte: Node
var _joueur: CharacterBody3D
var _combat: Node
var _facons: Node
var _soldat: Node
var _souris: FausseSouris


class FausseSouris extends RefCounted:
	var mouse_mode := Input.MOUSE_MODE_VISIBLE
	func warp_mouse(_ou: Vector2) -> void:
		pass


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	_nb += 1
	_echecs += int(not condition)
	print(("[OK]    " if condition else "[ECHEC] ") + texte)


func _physique(n: int) -> void:
	for i in n:
		await physics_frame


func _images(n := 3) -> void:
	for i in n:
		await process_frame


func _ouvrir(carte: String) -> void:
	var avant := current_scene
	change_scene_to_file(Cartes.CARTES[carte]["scene"])
	for i in 900:
		await process_frame
		if current_scene != null and current_scene != avant and current_scene.is_node_ready():
			break
	_retrouver()
	await _physique(10)


func _retrouver() -> void:
	_carte = current_scene
	_joueur = _carte.get_node("Player")
	_combat = _joueur.get_node("CombatJoueur")
	_facons = _carte.get_node_or_null("FaconsDeJouer")
	_soldat = _facons.get_node("SoldatDuFutur") if _facons != null else null
	_souris = FausseSouris.new()
	_joueur.camera_rig.souris = _souris


func _touche(code: Key, appuie := true, relache := true) -> void:
	for enfonce: bool in ([true] if appuie else []) + ([false] if relache else []):
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.pressed = enfonce
		root.push_input(e)


func _clic(bouton: MouseButton, enfonce: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = bouton
	e.pressed = enfonce
	e.position = Vector2(root.size) / 2.0
	root.push_input(e, true)


func _guerir() -> void:
	_donnees.personnage.restaurer_tout()


# Un squelette devant lui, à [param distance], le viseur sur son buste.
func _poser_un_ennemi(id := "squelette_guerrier", distance := 6.0) -> Node3D:
	var ennemi: Node3D = load("res://scenes/ennemi.tscn").instantiate() if ResourceLoader.exists("res://scenes/ennemi.tscn") else null
	if ennemi == null:
		return null
	ennemi.id_pnj = id
	ennemi.position = _joueur.global_position + _joueur.devant() * distance
	_carte.add_child(ennemi)
	await _physique(3)
	return ennemi


# Tourné là où rien ne bouche la vue : le château peut changer de place.
func _regarder_au_large() -> void:
	var espace := _joueur.get_world_3d().direct_space_state
	var mieux := -1.0
	var choisi := 0.0
	for i in 24:
		var cap := TAU * i / 24.0
		var vers := Vector3(sin(cap), 0.0, cos(cap))
		var libre := 30.0
		for haut: float in [0.5, 1.6]:
			var depart := _joueur.global_position + Vector3.UP * haut
			var rayon := PhysicsRayQueryParameters3D.create(depart, depart + vers * 30.0, 5, [_joueur.get_rid()])
			var mur := espace.intersect_ray(rayon)
			if not mur.is_empty():
				libre = minf(libre, depart.distance_to(mur["position"]))
		if libre > mieux:
			mieux = libre
			choisi = cap
	_joueur.camera_rig.rotation.y = choisi - PI
	_joueur.camera_rig.aligner_le_heros()
	print("        libre devant lui : %.1f m" % mieux)


func _viser(point: Vector3) -> void:
	var vers: Vector3 = point - _soldat.vue.global_position
	_joueur.camera_rig.rotation.y = atan2(-vers.x, -vers.z)
	_joueur.camera_rig.pitch_pivot.rotation.x = atan2(vers.y, Vector2(vers.x, vers.z).length())
	_joueur.camera_rig.aligner_le_heros()
	_soldat._recul = Vector2.ZERO
	_soldat._placer_la_vue()


func _lancer() -> void:
	_donnees = root.get_node("Joueur")
	root.get_node("Sauvegarde").actif = false
	root.get_node("Sauvegarde").chemin_carnet = CARNET
	for carte: String in ["jeu", "jeanzantest"]:
		await _ouvrir(carte)
		_verifier(_facons == null and _combat.facon == null and not Commandes.a_une_fonction("facon"), "%s : ni soldat ni commande" % carte)
		_donnees.reinitialiser()
	root.size = Vector2i(1280, 720)
	await _ouvrir("essai")
	_verifier(Catalogue.lister_erreurs().is_empty(), "données sans faute : %s" % [Catalogue.lister_erreurs()])
	_verifier(_soldat != null and not _soldat.en_main, "carte d'essai : là, et le fusil n'est pas en main")
	if _soldat != null:
		_joueur.global_position = ICI
		await _physique(20)
		_regarder_au_large()
		await _tester_la_commande()
		_facons.rendre()
		await _tester_l_autre_facon()
		_facons.prendre("soldat")
		await _images()
		await _tester_le_chargeur()
		await _tester_un_vrai_combat()
		await _tester_les_degats()
		await _tester_la_portee()
		await _tester_les_touches()
		await _tester_la_precision()
		await _tester_la_fragilite()
		await _tester_l_or()
		await _tester_la_roulade()
		await _tester_la_grenade()
		await _tester_la_souris()
		await _tester_f()
		await _tester_ce_qui_le_baisse()
		await _tester_la_partie()
		await _tester_la_mort()
	print("=== %d / %d ===" % [_nb - _echecs, _nb])
	quit(1 if _echecs > 0 else 0)


func _tester_la_commande() -> void:
	print("-- Prendre et rendre --")
	_verifier(Groupees.traduire(self, "/heros style soldat").get("lignes") == ["/facon soldat"], "« /heros style soldat » : %s" % [Groupees.traduire(self, "/heros style soldat")])
	_verifier("soldat" not in str(Groupees.traduire(self, "/heros").get("dit", "")) and "facon" not in Groupees.techniques(), "l'aide ne le montre pas")
	var sorts: CarnetSorts = _donnees.personnage.sorts
	var barre := sorts.obtenir_barre()
	var garde := JSON.stringify(sorts.vers_dictionnaire())
	var talents := JSON.stringify(_donnees.talents.vers_dictionnaire())
	var mana: int = _donnees.personnage.obtenir_mana()
	Commandes.executer("/facon soldat")
	await _images()
	var cases: Array = _soldat._interface._cases
	_verifier(cases.size() == 4 and cases.all(func(c: EmplacementSort) -> bool: return c.image_icone.texture != null) and cases[1].etiquette_info.text == "30 / 30",
		"quatre cases à icône, 30 balles")
	_verifier(_soldat._interface._barre.get_global_rect().end.x <= _carte.get_node("Hud").barre_actions.get_global_rect().position.x, "elles ne passent pas sur les boutons du bas")
	_verifier(_soldat.en_main and _soldat.vue.current and _combat.facon == _soldat, "fusil en main, vue de près")
	_verifier(sorts.obtenir_barre().size() == barre.size() and sorts.obtenir_barre().all(func(id: String) -> bool: return id == ""), "aucun sort dans la barre")
	_verifier(JSON.stringify(sorts.vers_dictionnaire()) == garde, "la sauvegarde garde la vraie barre")
	var hud: Node = _carte.get_node("Hud")
	_verifier(hud.bouton_talents != null and not hud.bouton_talents.visible, "aucun talent : pas de bouton")
	_touche(KEY_N)
	_verifier(hud.panneau_ouvert == null, "ni de fenêtre avec N")
	_verifier(hud._barre_objets.visible, "la barre d'objets reste : il boit ses potions")
	for id: String in barre.filter(func(b: String) -> bool: return b != ""):
		_verifier(not _combat.lancer(id), "%s ne part pas" % id)
	Commandes.executer("/facon normal")
	await _images()
	_verifier(not _soldat.en_main and not _soldat.vue.current and _combat.facon == null, "rendu : la vue du jeu revient")
	_verifier(sorts.obtenir_barre() == barre and JSON.stringify(sorts.vers_dictionnaire()) == garde, "la même barre, les mêmes sorts")
	_verifier(JSON.stringify(_donnees.talents.vers_dictionnaire()) == talents and _donnees.personnage.obtenir_mana() == mana, "les mêmes points, la même mana")
	_verifier(hud.bouton_talents.visible, "le bouton des talents revient avec le héros")
	_verifier(_carte.get_node("Hud").barre_sorts.visible and _joueur.part_d_allure == 0.0, "la barre se voit, l'allure est la sienne")
	Commandes.executer("/facon soldat")
	await _images()


# Une façon chasse l'autre, et la dernière rend le héros. Seulement si l'autre est là.
func _tester_l_autre_facon() -> void:
	if not _facons._facons.has("tisseombre"):
		return
	print("-- Soldat, Tisseombre, normal --")
	var sorts: CarnetSorts = _donnees.personnage.sorts
	var garde := JSON.stringify(sorts.vers_dictionnaire())
	Commandes.executer("/facon soldat")
	await _images()
	Commandes.executer("/facon tisseombre")
	await _images()
	_verifier(_facons.en_cours == "tisseombre" and not _soldat.en_main and _combat.facon != _soldat and sorts.est_pretee() and not _soldat.vue.current,
		"le Tisseombre prend la place du soldat, avec sa barre et la vue du jeu")
	Commandes.executer("/facon soldat")
	await _images()
	_verifier(_soldat.en_main and _combat.facon == _soldat and sorts.obtenir_barre().all(func(id: String) -> bool: return id == ""), "et le soldat reprend la sienne")
	Commandes.executer("/facon tisseombre")
	Commandes.executer("/facon normal")
	await _images()
	_verifier(_facons.en_cours == "" and _combat.facon == null and not sorts.est_pretee() and JSON.stringify(sorts.vers_dictionnaire()) == garde,
		"puis le héros normal, avec sa vraie barre")
	_verifier(_carte.get_node("Hud").barre_sorts.visible and not _joueur.camera_rig.vue_libre, "sa barre se voit, la souris est rendue")


func _tester_le_chargeur() -> void:
	print("-- Chargeur --")
	_verifier(_soldat.balles == 30, "30 balles")
	_soldat.presser_la_gachette(true)
	await _physique(61)
	var tirees: int = 30 - _soldat.balles
	_verifier(tirees >= 9 and tirees <= 11, "10 balles par seconde : %d" % tirees)
	_verifier(_soldat.ecart > 1.5, "la rafale écarte les balles : %.1f degrés" % _soldat.ecart)
	await _physique(125)
	_verifier(_soldat.balles == 0 and _soldat.recharge > 0.0, "vide, il recharge seul")
	var pendant: int = _soldat.balles
	await _physique(30)
	_verifier(_soldat.balles == pendant and not _soldat.peut_tirer(), "il ne tire pas en rechargeant")
	_soldat.presser_la_gachette(false)
	await _physique(120)
	_verifier(_soldat.balles == 30 and _soldat.recharge == 0.0, "plein après 2 s")
	_verifier(not _soldat.recharger(), "plein, R ne fait rien")


# Le regard tourne par un vrai mouvement de souris, comme à la main.
func _viser_a_la_souris(point: Vector3) -> void:
	var rig: Node3D = _joueur.camera_rig
	var vers: Vector3 = point - _soldat.vue.global_position
	var e := InputEventMouseMotion.new()
	e.relative = Vector2(-angle_difference(rig.rotation.y, atan2(-vers.x, -vers.z)),
		-(atan2(vers.y, Vector2(vers.x, vers.z).length()) - rig.pitch_pivot.rotation.x)) / rig.sensibilite
	root.push_input(e)


# Le clic droit est tenu : quatre fois plus près, l'arme hors de vue, et la balle au milieu.
func _tester_la_lunette() -> void:
	await _physique(20)
	var vue: Camera3D = _soldat.vue
	var fois := tan(deg_to_rad(float(_soldat.reglages["vue"]["champ"])) / 2.0) / tan(deg_to_rad(vue.fov) / 2.0)
	_verifier(absf(fois - 4.0) < 0.05, "la lunette grossit %.2f fois" % fois)
	var ecran: Control = _soldat._interface
	_verifier(ecran._lunette.visible and not _soldat.fusil._arme.visible, "le rond de la lunette se voit, plus l'arme")
	_verifier(_soldat._a_la_lunette, "le journal sait que l'œil y est")
	_verifier(ecran._lunette.get_global_rect().get_center().distance_to(ecran.get_global_rect().get_center()) < 0.6
		and ecran._lunette.get_index() < _carte.get_node("Hud").barre_sorts.get_index(), "elle est au milieu de l'écran, sous la vie et le chargeur")
	var au_bout: Vector3 = vue.global_position - vue.global_basis.z * 40.0
	_verifier(vue.unproject_position(au_bout).distance_to(ecran.get_global_rect().get_center()) < 1.0 and _soldat.ecart_total() < 0.06,
		"la balle part au milieu du réticule, à %.2f degré près" % _soldat.ecart_total())


# Il lève vraiment son arme, cercle compris ; il frapperait dans [param reste] secondes.
func _lever_son_arme(ennemi: Node3D, reste: float) -> Node:
	var coup: Node = ennemi.get_node("CoupAnnonce")
	coup.annuler()
	ennemi._trouver_le_joueur()
	coup._annoncer()
	coup.annonce = reste
	return coup


# Rien que des événements de la souris et du clavier, du regard jusqu'aux points de vie.
func _tester_un_vrai_combat() -> void:
	print("-- Vrais clics --")
	var ennemi := await _poser_un_ennemi()
	ennemi.set_physics_process(false)
	var vie: int = ennemi.personnage.obtenir_pv()
	_viser_a_la_souris(ennemi.global_position + Vector3.UP * 1.0)
	await _images()
	_clic(MOUSE_BUTTON_RIGHT, true)
	await _images(20)
	_verifier(_soldat.part_visee == 1.0 or _soldat.part_visee > 0.5, "clic droit tenu : il vise (%.2f)" % _soldat.part_visee)
	await _tester_la_lunette()
	_clic(MOUSE_BUTTON_LEFT, true)
	await _physique(8)
	_clic(MOUSE_BUTTON_LEFT, false)
	var tirees: int = 30 - _soldat.balles
	await _physique(10)
	_verifier(tirees >= 1 and _soldat.balles == 30 - tirees, "clic gauche : %d balles, et plus une après le relâchement" % tirees)
	_verifier(ennemi.personnage.obtenir_pv() < vie, "l'ennemi visé perd de la vie : %d au lieu de %d" % [ennemi.personnage.obtenir_pv(), vie])
	_verifier(not get_nodes_in_group("effets_heros").is_empty() or _carte.find_children("Effet_impact_os*", "", false, false).size() > 0, "un éclat d'os au point touché")
	var temps: Array = []
	var noter_un_temps := func(lequel: String) -> void: temps.append(lequel)
	_soldat.temps_de_recharge.connect(noter_un_temps)
	_touche(KEY_R)
	_verifier(_soldat.recharge > 0.0, "R : il recharge")
	await _physique(125)
	_soldat.temps_de_recharge.disconnect(noter_un_temps)
	_verifier(temps == ["chargeur_retire", "chargeur_mis", "culasse"], "le chargeur sort, le neuf entre, la culasse claque : %s" % [temps])
	_verifier(_soldat.balles == 30, "et le chargeur est plein")
	ennemi.queue_free()
	await _physique(2)
	var chevalier := await _poser_un_ennemi("squelette_chevalier")
	chevalier.set_physics_process(false)
	_viser_a_la_souris(chevalier.global_position + Vector3.UP * 1.0)
	await _images(20)
	var coup := _lever_son_arme(chevalier, 0.3)
	_clic(MOUSE_BUTTON_LEFT, true)
	await _physique(3)
	_clic(MOUSE_BUTTON_LEFT, false)
	_verifier(coup.annonce == 0.0, "un seul clic au bon moment : le coup doré éclate")
	_clic(MOUSE_BUTTON_RIGHT, false)
	chevalier.queue_free()
	_soldat._remplir()
	await _images(20)


func _tester_les_degats() -> void:
	print("-- Coups donnés --")
	var ennemi := await _poser_un_ennemi()
	_verifier(ennemi != null, "un squelette devant lui")
	if ennemi == null:
		return
	ennemi.set_physics_process(false)
	var recus: Array = []
	var noter := func(_c: Node3D, sort: String, voulu: int, _p: int, _e: String, critique: bool) -> void: recus.append([sort, voulu, critique])
	_donnees.coup_donne.connect(noter)
	var vie: float = _soldat.vie_d_un_squelette()
	_verifier(absf(ennemi.pv_max - vie) <= 1.0, "la vie d'un squelette de base au niveau du héros : %.0f, la sienne %d" % [vie, ennemi.pv_max])
	var voulu := roundi(vie / 3.0 * 1.02)
	_viser(ennemi.global_position + Vector3.UP * 0.9)
	_soldat._envoyer(_soldat.vue.global_position, -_soldat.vue.global_basis.z, false)
	_viser(ennemi.global_position + Vector3.UP * ennemi.collision.position.y * 1.9)
	_soldat._envoyer(_soldat.vue.global_position, -_soldat.vue.global_basis.z, false)
	if recus.size() < 2:
		var depart: Vector3 = _soldat.vue.global_position
		print("        œil %s, ennemi %s, rayon : %s" % [depart, ennemi.global_position, _joueur.get_world_3d().direct_space_state.intersect_ray(
			PhysicsRayQueryParameters3D.create(depart, ennemi.global_position + Vector3.UP * 0.9, 0xFFFFFFFF, [_joueur.get_rid()]))])
	_verifier(recus.size() == 2 and recus[0][0] == "tir_fusil", "deux balles touchent : %s" % [recus])
	if recus.size() == 2 and not recus[0][2] and not recus[1][2]:
		_verifier(absi(recus[0][1] - voulu) <= 1 and absf(recus[1][1] - recus[0][1] * 3.0) <= 3.0,
			"au corps, un tiers de sa vie (%d) ; à la tête, trois fois plus (%d)" % [recus[0][1], recus[1][1]])
	_donnees.coup_donne.disconnect(noter)
	ennemi.queue_free()
	await _physique(2)
	# Un squelette neuf : trois balles au corps le couchent, et chacune le fait reculer.
	ennemi = await _poser_un_ennemi()
	ennemi.set_physics_process(false)
	await _physique(3)
	var reculs: Array[String] = []
	var noter_recul := func(l: String) -> void:
		if "reculé de" in l:
			reculs.append(l)
	root.get_node("Debug").ligne_notee.connect(noter_recul)
	for i in 3:
		_viser(ennemi.global_position + Vector3.UP * 0.9)
		_soldat._envoyer(_soldat.vue.global_position, -_soldat.vue.global_basis.z, false)
		if i == 0:
			await _physique(20)
			_verifier(not reculs.is_empty(), "touché, il recule : %s" % [reculs])
	root.get_node("Debug").ligne_notee.disconnect(noter_recul)
	await _physique(2)
	_verifier(not ennemi.est_vivant(), "trois balles au corps couchent un squelette de base")
	if is_instance_valid(ennemi):
		ennemi.queue_free()
	await _physique(2)
	# La mesure : balles par squelette aux niveaux 1, 10, 30 et 60, et la force contre un boss.
	var heros: Personnage = _donnees.personnage
	var niveau := heros.obtenir_niveau()
	var ordinaire := Node.new()
	var boss := Node.new()
	boss.add_to_group("boss")
	for n: int in [1, 10, 30, 60]:
		heros.definir_niveau(n)
		var pv: float = _soldat.vie_d_un_squelette()
		var balle: int = _soldat.degats_d_une_balle(ordinaire, false, 10.0)
		var a_la_tete: int = _soldat.degats_d_une_balle(ordinaire, true, 10.0)
		print("        niveau %d : squelette %.0f PV ; carabine %d par balle, %d au corps, %d à la tête ; contre un boss %d par balle, %.0f par seconde" % [
			n, pv, balle, ceili(pv / balle), ceili(pv / a_la_tete), _soldat.degats_d_une_balle(boss, false, 10.0),
			_soldat.degats_d_une_balle(boss, false, 10.0) * 30.0 / (30.0 * 0.1 + 2.0)])
		_verifier(ceili(pv / balle) == 3 and ceili(pv / a_la_tete) == 1, "niveau %d : trois balles au corps, une à la tête" % n)
	heros.definir_niveau(niveau)
	ordinaire.free()
	boss.free()


# Au-delà de la portée, la balle ne fait rien, et le viseur le montre. La portée est
# raccourcie le temps du test : un vrai champ de 50 m dégagé n'est pas sûr sur la carte.
func _tester_la_portee() -> void:
	print("-- Portée --")
	var lignes: Array[String] = []
	var noter := func(ligne: String) -> void: lignes.append(ligne)
	root.get_node("Debug").ligne_notee.connect(noter)
	_verifier(is_equal_approx(_soldat.portee_du_tir(), 200.0) and is_equal_approx(_soldat.part_a_distance(100.0), 1.0)
		and is_equal_approx(_soldat.part_a_distance(150.0), 0.75) and is_equal_approx(_soldat.part_a_distance(200.0), 0.5),
		"portée : %.0f m ; la balle perd au-delà de 100 m, la moitié au bout" % _soldat.portee_du_tir())
	var ennemi := await _poser_un_ennemi()
	ennemi.set_physics_process(false)
	_viser(ennemi.global_position + Vector3.UP * 0.9)
	await _physique(2)
	var ecran: Control = _soldat._interface
	_verifier(_soldat.au_viseur < 6.5 and _soldat.au_viseur <= _soldat.portee_du_tir(), "le viseur mesure %.1f m jusqu'à lui" % _soldat.au_viseur)
	var vie: int = ennemi.personnage.obtenir_pv()
	var fiche: Dictionary = _soldat.reglages["fusil"]
	var garde: float = fiche["portee_m"]
	fiche["portee_m"] = 4.0
	_viser(ennemi.global_position + Vector3.UP * 0.9)
	var coup: Dictionary = _soldat._suivre_la_balle(_soldat.vue.global_position, -_soldat.vue.global_basis.z)
	_soldat._envoyer(_soldat.vue.global_position, -_soldat.vue.global_basis.z, false)
	_verifier(coup["ennemi"] == null and ennemi.personnage.obtenir_pv() == vie, "portée de 4 m, ennemi à 6 : rien")
	await _physique(2)
	_verifier(_soldat.au_viseur > _soldat.portee_du_tir() and ecran.visible, "et le viseur dit trop loin")
	fiche["portee_m"] = 8.0
	_viser(ennemi.global_position + Vector3.UP * 0.9)
	_soldat._envoyer(_soldat.vue.global_position, -_soldat.vue.global_basis.z, false)
	_verifier(ennemi.personnage.obtenir_pv() < vie, "portée de 8 m : touché")
	fiche["portee_m"] = garde
	await _physique(2)
	_viser(ennemi.global_position + Vector3.UP * 30.0)
	_joueur.camera_rig.pitch_pivot.rotation.x = deg_to_rad(80.0)
	_soldat._placer_la_vue()
	await _physique(2)
	_verifier(_soldat.au_viseur == INF, "vers le ciel : rien à mesurer")
	root.get_node("Debug").ligne_notee.disconnect(noter)
	_verifier(lignes.any(func(l: String) -> bool: return l.begins_with("[soldat] viseur : trop loin"))
		and lignes.any(func(l: String) -> bool: return l == "[soldat] viseur : le ciel"), "le journal le dit : %s" % [lignes.filter(func(l: String) -> bool: return "viseur" in l)])
	ennemi.queue_free()
	await _physique(2)


# À la première personne : A et D font les pas de côté, Q et E tournent. Pour lui seul.
func _tester_les_touches() -> void:
	print("-- A, D, Q, E --")
	var rig: Node3D = _joueur.camera_rig
	_joueur.global_position = ICI
	await _physique(10)
	_regarder_au_large()
	rig.pitch_pivot.rotation.x = 0.0
	await _physique(5)
	_verifier(rig.a_d_de_cote, "fusil en main : A et D sont à lui")
	var cap: float = _joueur.cap
	var depart := _joueur.global_position
	Input.action_press("pivoter_droite")
	await _physique(20)
	Input.action_release("pivoter_droite")
	await _physique(4)
	var pas := _joueur.global_position - depart
	pas.y = 0.0
	var cote: Vector3 = _joueur.devant().cross(Vector3.UP)
	_verifier(pas.length() > 0.8 and pas.normalized().dot(cote) > 0.8 and absf(angle_difference(_joueur.cap, cap)) < 0.01,
		"D : un pas de côté de %.1f m, sans tourner" % pas.length())
	var tour: float = rig.rotation.y
	depart = _joueur.global_position
	Input.action_press("pas_droite")
	await _physique(20)
	Input.action_release("pas_droite")
	await _physique(4)
	pas = _joueur.global_position - depart
	pas.y = 0.0
	_verifier(absf(angle_difference(rig.rotation.y, tour)) > 0.3 and pas.length() < 0.2,
		"E : il tourne de %.0f degrés sans bouger" % rad_to_deg(absf(angle_difference(rig.rotation.y, tour))))
	_facons.rendre()
	await _images()
	_verifier(not rig.a_d_de_cote, "le héros rendu : A et D tournent de nouveau")
	_facons.prendre("soldat")
	await _images()
	# Tourné par E, il regarde peut-être un mur : la suite veut la vue dégagée.
	_joueur.global_position = ICI
	await _physique(10)
	_regarder_au_large()
	await _physique(5)


func _molette(vers_le_haut := false) -> void:
	for enfonce: bool in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_WHEEL_UP if vers_le_haut else MOUSE_BUTTON_WHEEL_DOWN
		e.pressed = enfonce
		e.position = Vector2(root.size) / 2.0
		root.push_input(e, true)


# Ce que coûte une arme à dessiner : une surface, un appel ; ses triangles.
func _cout_de(noeud: Node) -> Vector2i:
	var cout := Vector2i.ZERO
	for maille: MeshInstance3D in noeud.find_children("*", "MeshInstance3D", true, false):
		if maille.mesh == null or not maille.visible:
			continue
		cout.x += maille.mesh.get_surface_count()
		cout.y += maille.mesh.get_faces().size() / 3
	return cout


# Le fusil de précision : la molette, un coup par appui, 100 m, et la tête compte plus.
func _tester_la_precision() -> void:
	print("-- Fusil de précision --")
	var lignes: Array[String] = []
	var noter := func(ligne: String) -> void: lignes.append(ligne)
	root.get_node("Debug").ligne_notee.connect(noter)
	_joueur.global_position = ICI
	await _physique(10)
	_regarder_au_large()
	await _physique(5)
	_soldat.balles = 17
	var sac: Inventaire = _donnees.inventaire
	sac.retirer(_soldat.PRECISION, sac.compter(_soldat.PRECISION))
	_molette()
	await _images()
	_verifier(_soldat.arme == "carabine" and lignes.any(func(l: String) -> bool: return l.begins_with("[soldat] molette : un seul fusil")),
		"sans le fusil de précision au sac, la molette ne change rien")
	await _physique(45)
	sac.ajouter(_soldat.PRECISION, 1)
	_molette()
	await _images()
	var equipe: String = _donnees.personnage.equipement.a_lui("arme")
	_verifier(equipe == _soldat.PRECISION and sac.possede(_soldat.FUSIL, 1) and not sac.possede(_soldat.PRECISION, 1),
		"l'objet fusil de précision est équipé, la carabine au sac (%s)" % equipe)
	_verifier(_soldat.arme == "precision" and _soldat.balles == 5 and is_equal_approx(_soldat.portee_du_tir(), 500.0),
		"molette : le fusil de précision, 5 balles, 500 m (%s, %d, %.0f)" % [_soldat.arme, _soldat.balles, _soldat.portee_du_tir()])
	var seul := Node.new()
	_verifier(_soldat.degats_d_une_balle(seul, false, 10.0) >= _soldat.vie_d_un_squelette(), "une balle au corps couche un squelette de base")
	seul.free()
	_verifier(lignes.any(func(l: String) -> bool: return l.begins_with("[soldat] arme : precision")), "le journal le dit")
	_verifier(_soldat.fusil._anim == null or _soldat.fusil._anim == _soldat.fusil._armes.get("precision", _soldat.fusil._armes["carabine"])["anim"], "son modèle en main")
	_molette()
	await _images()
	_verifier(_soldat.arme == "precision", "pendant le geste, la molette ne fait rien")
	await _physique(45)
	_verifier(lignes.any(func(l: String) -> bool: return l.begins_with("[soldat] deux fusils")), "les deux fusils en main ou au sac : la phrase de la molette est dite")
	# Clic droit tenu, la molette règle la lunette de l'arme en main, sans changer d'arme.
	_soldat.viser(true)
	await _physique(20)
	var champ_avant: float = _soldat.vue.fov
	var sens_avant: float = _soldat._rig.sensibilite
	for i in 4:
		_molette(true)
		await _images()
	await _physique(30)
	_verifier(_soldat.arme == "precision" and is_equal_approx(_soldat.grossit(), 12.0) and _soldat.vue.fov < champ_avant - 5.0,
		"dans la lunette, la molette grossit : ×%.1f, champ %.0f° → %.0f°" % [_soldat.grossit(), champ_avant, _soldat.vue.fov])
	_verifier(_soldat._rig.sensibilite < sens_avant * 0.7, "la souris ralentit d'autant (%.3f → %.3f)" % [sens_avant, _soldat._rig.sensibilite])
	_verifier(not _soldat.fusil._arme.visible, "l'arme ne se dessine pas dans la lunette")
	for i in 20:
		_molette()
		await _images()
	await _physique(30)
	_verifier(is_equal_approx(_soldat.grossit(), 2.0), "pas en dessous de ×2 (×%.1f)" % _soldat.grossit())
	_molette(true)
	await _images()
	_soldat.viser(false)
	await _physique(30)
	_verifier(_soldat.fusil._arme.visible, "hors de la lunette, l'arme revient")
	for nom: String in _soldat.fusil._armes:
		var cout := _cout_de(_soldat.fusil._armes[nom]["noeud"])
		print("        coût de l'arme en main, %s : %d appels de dessin, %d triangles" % [nom, cout.x, cout.y])
	# Coup par coup : la gâchette tenue ne tire qu'une balle.
	_soldat.presser_la_gachette(true)
	await _physique(150)
	_soldat.presser_la_gachette(false)
	_verifier(_soldat.balles == 4, "gâchette tenue 2,5 s : une seule balle (%d restent)" % _soldat.balles)
	_soldat.presser_la_gachette(true)
	await _physique(2)
	_soldat.presser_la_gachette(false)
	_verifier(_soldat.balles == 3, "un nouvel appui tire, après le verrou (%d restent)" % _soldat.balles)
	# Contre un boss, les mêmes dégâts par seconde que la rafale, à peu près, recharges comprises.
	var c: Dictionary = _soldat.reglages["fusil"]
	var p: Dictionary = _soldat.fiche_arme
	var rafale := float(c["balles"]) * float(c["part_de_l_attaque"]) / (float(c["balles"]) * float(c["entre_balles_s"]) + float(c["recharge_s"]))
	var precis := float(p["balles"]) * float(p["part_de_l_attaque"]) / (float(p["balles"]) * float(p["entre_balles_s"]) + float(p["recharge_s"]) - float(p["entre_balles_s"]))
	_verifier(absf(precis / rafale - 1.0) < 0.2 and float(p["tete_boss"]) > float(c["tete_boss"]),
		"contre un boss, par seconde : %.2f contre %.2f à la rafale ; la tête ×%.1f contre ×%.1f" % [precis, rafale, p["tete_boss"], c["tete_boss"]])
	_verifier(_soldat.grossit() >= 2.0, "sa lunette garde le cran choisi, ×%.1f" % _soldat.grossit())
	# 480 m : touché ; 520 m : rien. En l'air, vers le haut : rien entre les deux.
	for cas: Array in [[480.0, true], [520.0, false]]:
		var ennemi := await _poser_un_ennemi()
		ennemi.set_physics_process(false)
		var sens: Vector3 = (_joueur.devant() + Vector3.UP * 0.45).normalized()
		ennemi.global_position = _soldat.vue.global_position + sens * float(cas[0]) - Vector3.UP * 0.9
		await _physique(3)
		_viser(ennemi.global_position + Vector3.UP * 0.9)
		var coup: Dictionary = _soldat._suivre_la_balle(_soldat.vue.global_position, -_soldat.vue.global_basis.z)
		_verifier((coup["ennemi"] == ennemi) == cas[1], "ennemi à %.0f m : %s" % [cas[0], "touché" if coup["ennemi"] == ennemi else "rien"])
		ennemi.queue_free()
		await _physique(2)
	_molette()
	await _images()
	_verifier(_soldat.arme == "carabine" and _soldat.balles == 17 and is_equal_approx(_soldat.grossit(), 4.0), "et la carabine revient, son chargeur tel quel")
	_verifier(absf(float(_soldat._zoom_voulu.get("precision", 0.0)) - 2.0 * 1.19) < 0.01, "la lunette du fusil de précision garde son cran")
	_verifier(_soldat.fusil_en_main() == _soldat.FUSIL and sac.possede(_soldat.PRECISION, 1), "équipée, le fusil de précision au sac")
	sac.retirer(_soldat.PRECISION, 1)
	root.get_node("Debug").ligne_notee.disconnect(noter)
	_soldat.balles = 30
	await _physique(45)


func _tester_la_fragilite() -> void:
	print("-- Coups reçus --")
	var p: Personnage = _donnees.personnage
	_guerir()
	p.modifier_pv(-1)
	var avant := p.obtenir_pv()
	_combat.recevoir_degats(20)
	var soldat := avant - p.obtenir_pv()
	_soldat.basculer()
	_guerir()
	p.modifier_pv(-1)
	avant = p.obtenir_pv()
	_combat.recevoir_degats(20)
	_verifier(not _soldat.en_main and avant - p.obtenir_pv() == soldat, "fusil reposé juste avant le coup : encore fragile")
	await _physique(100)
	_verifier(_combat.facon == null, "puis plus du tout")
	_guerir()
	p.modifier_pv(-1)
	avant = p.obtenir_pv()
	_combat.recevoir_degats(20)
	var heros := avant - p.obtenir_pv()
	_verifier(absf(soldat - heros * 1.75) <= 1.0, "il prend 75 %% de plus : %d contre %d" % [soldat, heros])
	_soldat.basculer()
	await _images()
	_verifier(_soldat.en_main, "le fusil revient en main")
	await _physique(30)
	_guerir()
	_combat.recevoir_degats(1000000)
	var reste := ceili(p.obtenir_pv_max() * 0.1)
	_verifier(p.obtenir_pv() == reste, "un coup énorme à pleine vie laisse %d : %d" % [reste, p.obtenir_pv()])
	_combat.recevoir_degats(1000000)
	_combat.recevoir_part_de_vie(1.0)
	_combat.stats.blesser(1000000)
	_verifier(p.obtenir_pv() == reste, "ni un deuxième coup, ni les éclats de la même image")
	_guerir()
	await _physique(30)
	_combat.tuer(false, "essai")
	_verifier(p.obtenir_pv() == reste, "ni une attaque mortelle qui se pare")
	_guerir()


func _tester_l_or() -> void:
	print("-- Tir sur l'or --")
	var ennemi := await _poser_un_ennemi("squelette_chevalier")
	var coup: Node = ennemi.get_node_or_null("CoupAnnonce") if ennemi != null else null
	_verifier(coup != null and coup.fiche.get("parable", false), "le chevalier a un gros coup doré")
	if coup == null:
		return
	ennemi.set_physics_process(false)
	for essai: Array in [[0.8, true, false, "trop tôt"], [0.3, false, false, "dans une rafale"], [0.3, true, true, "au bon moment"]]:
		ennemi.fragilite = 1.0
		_lever_son_arme(ennemi, essai[0])
		_viser(ennemi.global_position + Vector3.UP * 0.9)
		_soldat._envoyer(_soldat.vue.global_position, -_soldat.vue.global_basis.z, essai[1])
		_verifier((coup.annonce == 0.0) == essai[2], "%s : le coup %s" % [essai[3], "éclate" if essai[2] else "continue"])
	_verifier(ennemi.fragilite == coup.fiche.get("ouvert_x", 1.0), "il reste ouvert, comme après une parade")
	_verifier(not coup.is_in_group("coups_annonces") and not coup.detourner(1.0), "une seule fois : il ne lève plus son arme")
	coup.fiche = coup.fiche.merged({"parable": false}, true)
	ennemi.personnage.definir_pv(ennemi.pv_max)  # les balles d'avant l'ont entamé : qu'il ne tombe pas de celle-ci
	_lever_son_arme(ennemi, 0.3)
	_soldat._envoyer(_soldat.vue.global_position, -_soldat.vue.global_basis.z, true)
	_verifier(coup.annonce > 0.0, "un coup rouge ne s'arrête pas d'une balle (%d PV sur %d)" % [ennemi.personnage.obtenir_pv(), ennemi.pv_max])
	coup.fiche = coup.fiche.merged({"parable": true}, true)
	_lever_son_arme(ennemi, 0.3)
	ennemi.personnage.definir_pv(1)
	_soldat._envoyer(_soldat.vue.global_position, -_soldat.vue.global_basis.z, true)
	_verifier(not ennemi.est_vivant() and coup.annonce == 0.0, "la même balle fait éclater le coup et tue l'ennemi")
	_soldat._envoyer(_soldat.vue.global_position, -_soldat.vue.global_basis.z, true)
	var simple := await _poser_un_ennemi("squelette_guerrier", 4.0)
	simple.set_physics_process(false)
	_viser(simple.global_position + Vector3.UP * 0.9)
	_soldat._envoyer(_soldat.vue.global_position, -_soldat.vue.global_basis.z, true)
	_verifier(simple.get_node_or_null("CoupAnnonce") == null and simple.est_vivant(), "un ennemi sans gros coup : une balle ordinaire")
	simple.queue_free()
	ennemi.queue_free()
	await _physique(2)


func _tester_la_roulade() -> void:
	print("-- Roulade --")
	_joueur.global_position = ICI
	await _physique(20)
	var depart := _joueur.global_position
	Input.action_press("pivoter_droite")
	_touche(KEY_1)
	await _physique(4)
	Input.action_release("pivoter_droite")
	await _physique(24)
	var pas := _joueur.global_position - depart
	pas.y = 0.0
	var cote: Vector3 = _joueur.devant().cross(Vector3.UP)
	_verifier(pas.length() > 4.0 and pas.normalized().dot(cote) > 0.8, "6 m là où il marche : %.1f m" % pas.length())
	_verifier(_combat.recharge_restante(_soldat.ROULADE) > 1.0 and not _combat.lancer(_soldat.ROULADE), "2 s d'attente")
	_soldat.balles = 3
	_combat.get_node("CoupEvite").evite.emit(_joueur, "gros coup", _soldat.ROULADE)
	_verifier(_soldat.balles == 30, "roulade parfaite : chargeur plein")


func _tester_la_grenade() -> void:
	print("-- Grenade --")
	_joueur.global_position = ICI  # la roulade a pu finir contre un arbre, qui arrête la grenade
	await _physique(20)
	_regarder_au_large()
	await _physique(5)
	var ennemi := await _poser_un_ennemi("squelette_guerrier", 9.0)
	if ennemi == null:
		return
	ennemi.set_physics_process(false)
	var avant: int = ennemi.personnage.obtenir_pv()
	_viser(ennemi.global_position + Vector3.UP * 0.3)
	_touche(KEY_G, true, false)
	await _images()
	_verifier(_soldat._apercu.visible and _soldat.grenades == 3, "tenue : l'arc se voit, rien ne part")
	_touche(KEY_G, false, true)
	_verifier(_soldat.grenades == 2 and not _soldat._apercu.visible, "lâchée : elle part")
	await _physique(150)
	_verifier(not is_instance_valid(ennemi) or ennemi.personnage.obtenir_pv() < avant, "elle blesse l'ennemi visé")
	_soldat._avant_grenade = 0.05
	await _physique(10)
	_verifier(_soldat.grenades == 3, "une grenade revient")
	if is_instance_valid(ennemi):
		ennemi.queue_free()
	await _physique(2)


func _tester_la_souris() -> void:
	print("-- Souris et fenêtres --")
	await _images()
	_verifier(_joueur.camera_rig.vue_libre and _souris.mouse_mode == Input.MOUSE_MODE_CAPTURED, "la souris est au regard")
	var balles: int = _soldat.balles
	_clic(MOUSE_BUTTON_LEFT, true)
	await _physique(3)
	_clic(MOUSE_BUTTON_LEFT, false)
	_verifier(_soldat.balles < balles and not _joueur.camera_rig.clic_gauche, "clic gauche : il tire, la caméra ne le prend pas")
	_clic(MOUSE_BUTTON_RIGHT, true)
	await _images(20)
	_verifier(_soldat.part_visee > 0.5 and not _joueur.camera_rig.clic_droit, "clic droit : il vise")
	_clic(MOUSE_BUTTON_RIGHT, false)
	var hud := _carte.get_node("Hud")
	for ouvrir: Array in [["sac", func() -> void: hud._basculer_panneau(hud.panneau_sac)], ["carte", _carte.get_node("Carte").basculer]]:
		_soldat.presser_la_gachette(true)
		ouvrir[1].call()
		await _images()
		_verifier(not _joueur.camera_rig.vue_libre and _souris.mouse_mode == Input.MOUSE_MODE_VISIBLE and not _soldat._gachette,
			"%s : la souris est rendue, il ne tire plus" % ouvrir[0])
		ouvrir[1].call()
		await _images()
		_verifier(_joueur.camera_rig.vue_libre, "%s fermé : elle revient au regard" % ouvrir[0])
	paused = true
	await _images()
	_verifier(_souris.mouse_mode == Input.MOUSE_MODE_VISIBLE, "en pause : la souris est rendue")
	paused = false
	await _images()


# Tout ce qui répond à F l'écoute ici ; ajouté en dernier, il passe avant les autres.
class Temoin extends Node:
	var vues := 0
	func _shortcut_input(evenement: InputEvent) -> void:
		vues += int(evenement.is_action_pressed("fouiller"))


func _tester_f() -> void:
	print("-- F : parler ou fouiller, jamais les deux --")
	var temoin := Temoin.new()
	_carte.add_child(temoin)
	var maelle: Node3D = _carte.get_node("Pnjs/Maelle")
	var dialogue := _carte.get_node("Dialogue")
	# D'abord loin de tout habitant : près d'un habitant qui a à dire pour une quête, F lui parle
	# même sans le regarder (bouton_special.gd), fusil en main ou non.
	_joueur.global_position = ICI
	_joueur.velocity = Vector3.ZERO
	await _physique(10)
	var plus_pres := INF
	for habitant: Node3D in get_nodes_in_group("pnj_amicaux"):
		plus_pres = minf(plus_pres, habitant.global_position.distance_to(_joueur.global_position))
	print("        l'habitant le plus proche : %.0f m" % plus_pres)
	_viser(_joueur.global_position + Vector3.UP * 30.0)
	_touche(KEY_F)
	await _images()
	_verifier(temoin.vues == 1 and not dialogue.est_ouvert(), "personne au milieu de l'écran : F reste à ce qui se fouille")
	_joueur.global_position = maelle.global_position + maelle.global_basis.z * 2.0 + Vector3.UP * 0.1
	_joueur.velocity = Vector3.ZERO
	await _physique(10)
	_viser(maelle.global_position + Vector3.UP * 1.2)
	await _images()
	_touche(KEY_F)
	await _images()
	_verifier(dialogue.est_ouvert() and temoin.vues == 1, "un habitant : F lui parle, et rien d'autre ne l'entend")
	_touche(KEY_ESCAPE)
	await _images()
	_verifier(not dialogue.est_ouvert(), "Échap ferme")
	temoin.queue_free()
	_joueur.global_position = ICI
	await _physique(10)


func _tester_ce_qui_le_baisse() -> void:
	print("-- Ce qui baisse le fusil --")
	_touche(KEY_T)
	await _images()
	_verifier(not _soldat.en_main and _soldat.voulu and _souris.mouse_mode == Input.MOUSE_MODE_VISIBLE, "T : reposé, souris rendue")
	_touche(KEY_T)
	await _images()
	_verifier(_soldat.en_main, "T : repris")
	_joueur.set_physics_process(false)
	await _images()
	_verifier(not _soldat.en_main and not _donnees.personnage.sorts.est_pretee(), "une scène qui retient le héros : baissé, sa barre revient")
	_joueur.set_physics_process(true)
	await _images()
	_verifier(_soldat.en_main, "la scène finie : relevé")
	var final := Node.new()
	final.add_to_group("punitions_boss_final")
	root.add_child(final)
	await _images()
	_verifier(not _soldat.en_main, "plateformes du boss final : baissé")
	final.free()
	await _images()
	_verifier(_soldat.en_main, "et relevé en sortant")


func _tester_la_partie() -> void:
	print("-- Partie enregistrée fusil en main --")
	var sorts: CarnetSorts = _donnees.personnage.sorts
	var vraie := sorts.barre_a_lui()
	var partie: Dictionary = JSON.parse_string(JSON.stringify(_donnees.vers_dictionnaire()))
	_verifier("soldat" not in JSON.stringify(partie), "rien de lui dans la partie")
	_verifier("fusil_du_futur" in JSON.stringify(partie), "le fusil, un objet, y est : à la place de l'arme")
	_donnees.charger_dictionnaire(partie)
	await _images()
	await _images()
	_verifier(_facons.en_cours == "soldat" and _soldat.en_main, "relue, le fusil équipé : le Soldat revient")
	_verifier(sorts.barre_a_lui() == vraie, "et la vraie barre est gardée")
	var souris := _souris
	await _ouvrir("essai")
	await _images()
	_verifier(_soldat.en_main and _donnees.personnage.sorts.barre_a_lui() == vraie,
		"carte rechargée fusil équipé : le Soldat revient, la vraie barre est gardée")
	_verifier(souris.mouse_mode == Input.MOUSE_MODE_VISIBLE, "la souris de l'ancienne carte est rendue")
	_facons.rendre()
	await _images()
	_verifier(_donnees.personnage.equipement.a_lui("arme") != "fusil_du_futur" and _donnees.inventaire.possede("fusil_du_futur", 1),
		"rendu : le fusil au sac")


func _tester_la_mort() -> void:
	print("-- Mort --")
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)
	_facons.prendre("soldat")
	await _images()
	_verifier(_soldat.en_main, "fusil en main")
	_donnees.personnage.immortel = false
	_combat.tuer(true, "essai")
	_verifier(_facons.en_cours == "" and not _soldat.en_main and not _donnees.personnage.sorts.est_pretee(), "une mort voulue tue, et rend le héros")
	_verifier(_souris.mouse_mode == Input.MOUSE_MODE_VISIBLE, "la souris est rendue")
