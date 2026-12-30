extends SceneTree
## =============================================================================
## test_soldat_du_futur.gd — Le fusil, ses coups, sa fragilité, et le héros rendu tel quel
## =============================================================================
##   godot --headless --path . -s res://scripts/test_soldat_du_futur.gd

const Calques := preload("res://scripts/calques.gd")
const Cartes := preload("res://scripts/cartes.gd")
const Commandes := preload("res://scripts/commandes_terminal.gd")
const Groupees := preload("res://scripts/commandes_groupees.gd")
const CHEMIN := "user://test_soldat.json"
const CARNET := "user://test_soldat_manches.cfg"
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
		await _tester_la_fragilite()
		await _tester_l_or()
		await _tester_la_roulade()
		await _tester_la_grenade()
		await _tester_la_souris()
		await _tester_f()
		await _tester_ce_qui_le_baisse()
		await _tester_l_avion()
		await _tester_un_vol_entier()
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
	var voulu := roundi(_soldat.attaque() * 0.32)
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
		_verifier(absf(recus[1][1] - recus[0][1] * 1.5) <= 2.0, "à la tête, une fois et demie")
	_verifier(_soldat.attaque() > 0 and voulu > 0, "attaque %d, balle %d" % [_soldat.attaque(), voulu])
	_donnees.coup_donne.disconnect(noter)
	ennemi.queue_free()
	await _physique(2)


# Au-delà de la portée, la balle ne fait rien, et le viseur le montre. La portée est
# raccourcie le temps du test : un vrai champ de 50 m dégagé n'est pas sûr sur la carte.
func _tester_la_portee() -> void:
	print("-- Portée --")
	var lignes: Array[String] = []
	var noter := func(ligne: String) -> void: lignes.append(ligne)
	root.get_node("Debug").ligne_notee.connect(noter)
	_verifier(is_equal_approx(_soldat.portee_du_tir(), 50.0), "portée : %.0f m" % _soldat.portee_du_tir())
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
	_lever_son_arme(ennemi, 0.3)
	_soldat._envoyer(_soldat.vue.global_position, -_soldat.vue.global_basis.z, true)
	_verifier(coup.annonce > 0.0, "un coup rouge ne s'arrête pas d'une balle")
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
	_joueur.global_position = maelle.global_position + maelle.global_basis.z * 2.0 + Vector3.UP * 0.1
	_joueur.velocity = Vector3.ZERO
	await _physique(10)
	_viser(maelle.global_position + Vector3.UP * 30.0)
	_touche(KEY_F)
	await _images()
	_verifier(temoin.vues == 1 and not dialogue.est_ouvert(), "personne au milieu de l'écran : F reste à ce qui se fouille")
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


func _tester_l_avion() -> void:
	print("-- L'avion --")
	var avion: Node = _soldat.avion
	_joueur.global_position = ICI
	_guerir()
	await _physique(20)
	var place := _joueur.global_position
	var refus: String = avion.refus()
	_verifier(refus == "" or refus.begins_with("Il faut le ciel"), "à découvert, il peut venir : « %s »" % refus)
	if refus != "":
		return
	var toit := StaticBody3D.new()
	var forme := CollisionShape3D.new()
	forme.shape = BoxShape3D.new()
	forme.shape.size = Vector3(6, 1, 6)
	toit.add_child(forme)
	toit.position = place + Vector3.UP * 8.0
	_carte.add_child(toit)
	await _physique(3)
	_touche(KEY_3)
	_verifier(not avion.en_vol and avion.attente == 0.0, "sous un toit : refusé, l'attente n'est pas dépensée")
	toit.free()
	var ennemi := await _poser_un_ennemi("squelette_guerrier", 8.0)
	ennemi.set_physics_process(false)
	await _physique(3)
	_touche(KEY_3)
	await _images()
	_verifier(avion.en_vol and _soldat.vue.global_position.y > place.y + 40.0 and _soldat.vue.current, "touche 3 : à bord, la vue est en haut")
	_verifier(not _joueur.camera_rig.a_d_de_cote, "à bord, A et D sont à l'avion")
	_verifier(_joueur.global_position.distance_to(place) < 0.5 and not _joueur.knight.visible and _combat.intouchable, "le corps reste à sa place, caché et intouchable")
	var pv: int = _donnees.personnage.obtenir_pv()
	_combat.recevoir_degats(500)
	_verifier(_donnees.personnage.obtenir_pv() == pv, "aucun coup ne le touche")
	_verifier(not _combat.lancer(_soldat.ROULADE), "ni roulade à bord")
	await _tester_le_pilotage(avion)
	await _tester_ses_touches(avion)
	await _tester_ses_armes(avion, ennemi)
	var partie := JSON.stringify(_donnees.vers_dictionnaire())
	_verifier("avion" not in partie, "rien de l'avion dans la partie")
	for essai: Node in get_nodes_in_group("essai_en_cours"):
		essai.arreter("test")
	await _physique(5)
	_verifier(not avion.en_vol and _joueur.global_position.distance_to(place) < 1.0 and _joueur.knight.visible and not _combat.intouchable
		and _joueur.is_physics_processing(), "/stop : au sol, à sa place, visible et vulnérable")
	_verifier(_soldat.en_main and avion.attente > 60.0 and not avion.appeler(), "le fusil revient ; l'avion se fait attendre")
	avion.attente = 0.0
	avion.appeler()
	await _images()
	avion.reste = 0.02
	await _physique(5)
	_verifier(not avion.en_vol and _joueur.get_node("VolPlane").actif() and _joueur.global_position.y > place.y + 30.0, "le temps écoulé : il saute en vol plané")
	_verifier(Vector2(_joueur.global_position.x - place.x, _joueur.global_position.z - place.z).length() <= float(avion.fiche["retour_max_m"]) + 2.0, "et pas trop loin du combat")
	_verifier(not _soldat.en_main and not _donnees.personnage.sorts.est_pretee(), "en l'air, sa barre normale")
	_joueur.get_node("VolPlane").arreter()
	_joueur.global_position = ICI
	_joueur.velocity = Vector3.ZERO
	_guerir()
	await _physique(20)
	_verifier(_soldat.en_main, "au sol, le fusil revient")
	avion.attente = 0.0
	avion.appeler()
	avion.vie = 0.0
	await _physique(3)
	_verifier(not avion.en_vol and _joueur.get_node("VolPlane").actif(), "abattu : il saute plus tôt")
	_joueur.get_node("VolPlane").arreter()
	_joueur.global_position = ICI
	_joueur.velocity = Vector3.ZERO
	await _physique(20)
	avion.attente = 0.0
	avion.appeler()
	await _tester_l_ecrasement(avion)
	avion.attente = 0.0
	avion.appeler()
	_facons.rendre()
	await _physique(3)
	_verifier(not avion.en_vol and _joueur.global_position.distance_to(ICI) < 2.0 and _joueur.knight.visible and not _combat.intouchable, "façon rendue en plein vol : le héros est au sol, entier")
	_facons.prendre("soldat")
	avion.attente = 0.0
	if is_instance_valid(ennemi):
		ennemi.queue_free()
	await _images()


# Le nez et le regard d'un coup dans cette direction : [param tangage] et [param cap] en radians.
func _orienter(avion: Node, tangage: float, cap: float) -> void:
	avion._pilote.tangage = tangage
	avion._pilote.cap = cap
	_regarder_du_bord(tangage, cap)


func _regarder_du_bord(tangage: float, cap: float) -> void:
	_soldat._rig.pitch_pivot.rotation.x = tangage
	_soldat._rig.rotation.y = cap


func _tester_le_pilotage(avion: Node) -> void:
	var pilote: RefCounted = avion._pilote
	var vol: Dictionary = avion.fiche["vol"]
	pilote.place = pilote.centre + Vector3.UP * 100.0
	_orienter(avion, 0.0, 0.0)
	await _images()
	var cap: float = pilote.cap
	var reste: float = avion.reste
	_regarder_du_bord(0.0, cap + 0.8)
	await _physique(40)
	var tourne := rad_to_deg(angle_difference(cap, pilote.cap))
	var permis: float = float(vol["virage_deg_s"]) * (reste - avion.reste)
	_verifier(tourne > permis * 0.5 and tourne < permis * 1.3 + 2.0 and pilote.roulis > 0.1,
		"le nez suit le regard, sans tourner plus vite que %.0f°/s : %.1f° pour %.1f° permis, couché dans le virage" % [vol["virage_deg_s"], tourne, permis])
	pilote.place = pilote.centre + Vector3.UP * 120.0
	_orienter(avion, -0.9, 0.0)
	await _physique(50)
	var vite: float = pilote.allure
	_verifier(vite > float(vol["vitesse_combat"]) + 8.0 and pilote.place.y < pilote.centre.y + 100.0, "piquer donne de la vitesse : %.0f m/s" % vite)
	_orienter(avion, 0.6, 0.0)
	await _physique(50)
	_verifier(pilote.allure < vite - 5.0 and pilote.allure > float(vol["vitesse_combat"]) * 0.8, "monter en coûte, sans jamais s'arrêter : %.0f m/s" % pilote.allure)
	pilote.place = pilote.centre + Vector3(float(vol["loin_max_m"]) + 20.0, 90.0, 0.0)
	_orienter(avion, 0.0, -PI / 2.0)
	var loin := Vector2(pilote.place.x - pilote.centre.x, pilote.place.z - pilote.centre.z).length()
	for i in 500:
		await physics_frame
		_soldat._rig.pitch_pivot.rotation.x = 0.0
	_verifier(avion.en_vol and Vector2(pilote.place.x - pilote.centre.x, pilote.place.z - pilote.centre.z).length() < loin, "trop loin : il revient vers le combat")


# Le rond de visée est droit devant : ce qui tourne ne vient que du clavier.
func _tester_ses_touches(avion: Node) -> void:
	var pilote: RefCounted = avion._pilote
	var vol: Dictionary = avion.fiche["vol"]
	var tours := {}
	for action: String in ["pivoter_gauche", "pivoter_droite", "pas_gauche", "avancer", "reculer"]:
		pilote.place = pilote.centre + Vector3.UP * 100.0
		pilote.roulis = 0.0
		avion._vif.allure = vol["vitesse_combat"]
		_orienter(avion, 0.0, 0.0)
		await _images(2)
		var cap: float = pilote.cap
		var reste: float = avion.reste
		Input.action_press(action)
		await _physique(30)
		tours[action] = [rad_to_deg(angle_difference(cap, pilote.cap)) / maxf(reste - avion.reste, 0.01), pilote.roulis, pilote.allure]
		Input.action_release(action)
		await _physique(2)
	var serre := float(vol["virage_deg_s"]) * float(vol["serre_fois"])
	_verifier(tours["pivoter_gauche"][0] > serre * 0.7 and tours["pivoter_droite"][0] < -serre * 0.7
		and tours["pivoter_gauche"][1] > 0.8 and tours["pivoter_droite"][1] < -0.8,
		"A et D le couchent et serrent le virage : %.0f et %.0f degrés par seconde" % [tours["pivoter_gauche"][0], tours["pivoter_droite"][0]])
	_verifier(tours["pas_gauche"][0] > 6.0 and absf(tours["pas_gauche"][1]) < 0.15, "Q pousse le nez à plat : %.0f degrés par seconde" % tours["pas_gauche"][0])
	_verifier(tours["avancer"][2] > tours["reculer"][2] * 1.5, "W et S règlent les gaz : %.0f et %.0f m/s" % [tours["avancer"][2], tours["reculer"][2]])
	_verifier("W" in avion.aide_des_touches() and "D" in avion.aide_des_touches(), "le rappel : « %s »" % avion.aide_des_touches())


# Un pilote qui n'a que la souris et les touches : il prend l'air, vise, tire, largue, et revient.
func _tester_un_vol_entier() -> void:
	print("-- Un vol entier, par un pilote simulé --")
	_facons.prendre("soldat")
	_joueur.global_position = ICI
	_joueur.velocity = Vector3.ZERO
	_guerir()
	await _physique(20)
	var avion: Node = _soldat.avion
	avion.attente = 0.0
	avion.fiche["riposte"]["chance"] = 0.0
	var ennemis: Array = []
	for i in 3:
		var ennemi := await _poser_un_ennemi("squelette_chevalier", 8.0 + i * 3.0)
		ennemi.set_physics_process(false)
		ennemis.append(ennemi)
	var but: Vector3 = ennemis[1].global_position + Vector3.UP
	var vie := 0
	for ennemi: Node3D in ennemis:
		vie += ennemi.personnage.obtenir_pv()
	_touche(KEY_3)
	await _images()
	_verifier(avion.en_vol, "touche 3 : il prend l'air")
	var degage := 0
	var au_but := INF
	var passages := 0
	var au_plus_bas := INF
	var largue := Vector3.INF
	while avion.en_vol:
		await physics_frame
		if not avion.en_vol:
			break
		var place: Vector3 = avion.place()
		var vers := but - place
		au_plus_bas = minf(au_plus_bas, place.y - but.y)
		var axe: float = avion.nez().angle_to(vers)
		if degage > 0:
			degage -= 1
			if degage == 0:
				Input.action_press("pivoter_gauche")
			_viser_a_la_souris(place + Vector3(avion.nez().x, 0.45, avion.nez().z) * 100.0)
		else:
			# Demi-tour aux touches, puis la souris pour viser.
			var a_plat := Vector2(avion.nez().x, avion.nez().z).angle_to(Vector2(vers.x, vers.z))
			if absf(a_plat) < 0.7 or Vector2(vers.x, vers.z).length() < 90.0:
				Input.action_release("pivoter_gauche")
			if not Input.is_action_pressed("pivoter_gauche"):
				_viser_a_la_souris(but)
			if vers.length() < 75.0 or place.y - but.y < 32.0:
				passages += 1
				degage = 150
		au_but = minf(au_but, axe)
		_clic(MOUSE_BUTTON_LEFT, axe < 0.04 and vers.length() < 260.0)
		var tombe: Variant = avion.point_de_la_bombe()
		if tombe != null and avion.bombes > 0 and tombe.distance_to(but) < 9.0 and avion._bilan.get("obus", 0) > 5:
			largue = tombe
			_touche(KEY_G)
	_clic(MOUSE_BUTTON_LEFT, false)
	Input.action_release("pivoter_gauche")
	var obus: int = avion._bilan.get("obus", 0)
	print("        %d passages, %d obus, au plus près de l'axe %.1f degrés, au plus bas %.0f m" % [passages, obus, rad_to_deg(au_but), au_plus_bas])
	_verifier(avion.reste <= 0.0, "trente secondes sans s'écraser")
	_verifier(passages >= 2 and obus >= 8, "il vise et tire à chaque passage")
	_verifier(largue != Vector3.INF, "la bombe part quand le losange est sur eux")
	var reste := 0
	for ennemi: Variant in ennemis:
		if is_instance_valid(ennemi):
			reste += ennemi.personnage.obtenir_pv()
	_verifier(reste < vie, "ils le paient : %d points de vie sur %d" % [vie - reste, vie])
	_verifier(_joueur.get_node("VolPlane").actif(), "le temps écoulé, il saute")
	for i in 3600:
		await physics_frame
		if _soldat.en_main and _joueur.is_on_floor():
			break
	print("        posé en %s, à %.0f m d'où il était parti, le fusil : « %s »" % [_joueur.global_position, _joueur.global_position.distance_to(ICI), _soldat._empeche()])
	_verifier(_soldat.en_main and _joueur.is_on_floor() and _combat.est_vivant(), "et revient au sol, vivant, fusil en main")
	for ennemi: Variant in ennemis:
		if is_instance_valid(ennemi):
			ennemi.queue_free()
	avion.fiche["riposte"]["chance"] = 0.4
	await _physique(2)


func _tester_ses_armes(avion: Node, ennemi: Node3D) -> void:
	var pilote: RefCounted = avion._pilote
	var but := ennemi.global_position + Vector3.UP * 0.8
	# Le premier côté d'où aucun arbre ne cache l'ennemi, ni un peu plus loin sur la route.
	for cote in 48:
		var de := but + Vector3(sin(TAU * cote / 48.0) * 90.0, 70.0, cos(TAU * cote / 48.0) * 90.0)
		var rayon := PhysicsRayQueryParameters3D.create(de, but, Calques.OBSTACLES, [_joueur.get_rid(), ennemi.get_rid()])
		if avion._espace().intersect_ray(rayon).is_empty():
			pilote.place = de
			break
	var vers: Vector3 = (but - pilote.place).normalized()
	_orienter(avion, asin(vers.y), atan2(-vers.x, -vers.z))
	await _images(1)
	var axe := rad_to_deg(avion.nez().angle_to(but - pilote.place))
	var vie: int = ennemi.personnage.obtenir_pv()
	_clic(MOUSE_BUTTON_LEFT, true)
	await _physique(12)
	_clic(MOUSE_BUTTON_LEFT, false)
	_orienter(avion, 0.3, pilote.cap)
	var tirs: int = avion._bilan.get("obus", 0)
	await _physique(40)
	_verifier(axe < 1.5 and tirs >= 1 and (not is_instance_valid(ennemi) or ennemi.personnage.obtenir_pv() < vie), "le canon tire dans l'axe du nez : %d obus, l'ennemi est blessé" % tirs)
	_verifier(avion._bilan.get("obus", 0) == tirs, "gâchette lâchée : plus rien ne part")
	pilote.place = pilote.centre + Vector3.UP * 90.0
	_orienter(avion, 0.0, pilote.cap)
	await _images(1)
	_touche(KEY_G)
	var annonce: Vector3 = avion._chutes[-1]["point"] if not avion._chutes.is_empty() else Vector3.INF
	var devant := Vector2(annonce.x - pilote.place.x, annonce.z - pilote.place.z).length()
	_touche(KEY_G)
	_verifier(avion._bilan.get("bombe", 0) == 1 and avion.bombes == 0, "une seule bombe par vol")
	_orienter(avion, 0.1, pilote.cap)
	await _physique(260)
	var trou := _carte.get_node_or_null("TrouDeBombe") as Node3D
	_verifier(devant > 60.0 and trou != null and trou.global_position.distance_to(annonce) < 0.5, "la bombe garde la vitesse de l'avion : elle tombe %.0f m plus loin, là où l'écran le disait" % devant)


func _tester_l_ecrasement(avion: Node) -> void:
	_guerir()
	var plein: int = _donnees.personnage.obtenir_pv()
	var place := _joueur.global_position
	avion._pilote.place = avion._pilote.centre + Vector3.UP * 35.0
	_orienter(avion, -1.1, avion._pilote.cap)
	for i in 180:
		await physics_frame
		if not avion.en_vol:
			break
	await _physique(3)
	var perdu := plein - int(_donnees.personnage.obtenir_pv())
	_verifier(not avion.en_vol and _joueur.global_position.distance_to(place) < 1.0 and _joueur.knight.visible and not _joueur.get_node("VolPlane").actif(),
		"écrasé : de retour au sol, à sa place")
	_verifier(absf(perdu - plein * float(avion.fiche["ecrasement"]["part_de_vie"])) <= 2.0, "et il le paie : %d points de vie sur %d" % [perdu, plein])
	_verifier(_soldat.en_main and avion.attente > 60.0, "le fusil revient, l'avion se fait attendre")
	_guerir()


func _tester_la_partie() -> void:
	print("-- Partie enregistrée fusil en main --")
	var sorts: CarnetSorts = _donnees.personnage.sorts
	var vraie := sorts.barre_a_lui()
	var partie: Dictionary = JSON.parse_string(JSON.stringify(_donnees.vers_dictionnaire()))
	_verifier("soldat" not in JSON.stringify(partie), "rien de lui dans la partie")
	_donnees.charger_dictionnaire(partie)
	await _images()
	_verifier(_facons.en_cours == "" and not _soldat.en_main and _souris.mouse_mode == Input.MOUSE_MODE_VISIBLE, "relue : le héros normal, souris rendue")
	_verifier(sorts.obtenir_barre() == vraie, "avec sa barre")
	_facons.prendre("soldat")
	await _images()
	var souris := _souris
	await _ouvrir("essai")
	_verifier(not _soldat.en_main and _donnees.personnage.sorts.obtenir_barre() == vraie and not _donnees.personnage.sorts.est_pretee(),
		"carte rechargée fusil en main : sa barre est là")
	_verifier(souris.mouse_mode == Input.MOUSE_MODE_VISIBLE, "et la souris est rendue")


func _tester_la_mort() -> void:
	print("-- Mort --")
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	_facons.prendre("soldat")
	await _images()
	_verifier(_soldat.en_main, "fusil en main")
	_donnees.personnage.immortel = false
	_combat.tuer(true, "essai")
	_verifier(_facons.en_cours == "" and not _soldat.en_main and not _donnees.personnage.sorts.est_pretee(), "une mort voulue tue, et rend le héros")
	_verifier(_souris.mouse_mode == Input.MOUSE_MODE_VISIBLE, "la souris est rendue")
