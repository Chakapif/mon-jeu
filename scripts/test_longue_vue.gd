extends SceneTree
## =============================================================================
## test_longue_vue.gd — La longue-vue de MJ : arme en main, vol, visée, message
## =============================================================================
##   godot --headless --path . -s res://scripts/test_longue_vue.gd

const Cartes := preload("res://scripts/cartes.gd")
const Joueur := preload("res://scripts/joueur.gd")
const Butin := preload("res://scripts/butin.gd")
const Bulle := preload("res://scripts/bulle_monde.gd")
const Calques := preload("res://scripts/calques.gd")
const FonduArbres := preload("res://scripts/fondu_arbres.gd")
const ToucheFouiller := preload("res://scripts/touche_fouiller.gd")
const OBJET := "longue_vue"
const CHEMIN := "user://test_longue_vue.json"
const CARNET := "user://test_longue_vue_manches.cfg"  # la mort y compte les manches
## Un endroit dégagé, hors du château, avec des arbres et des collines en vue.
const ICI := Vector3(0.0, 1.0, 12.0)

var _nb := 0
var _echecs := 0
var _donnees: Node
var _carte: Node3D
var _joueur: CharacterBody3D
var _combat: Node
var _vol: Node
var _vue: CanvasLayer
var _souris_du_jeu: FausseSouris


## Sans fenêtre, Godot n'a pas de curseur : retient ce que camera_rig.gd en fait.
class FausseSouris extends RefCounted:
	var changements := 0
	var mouse_mode := Input.MOUSE_MODE_VISIBLE:
		set(mode):
			changements += int(mode != mouse_mode)
			mouse_mode = mode

	func warp_mouse(_ou: Vector2) -> void:
		pass


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, intitule: String) -> void:
	_nb += 1
	if not condition:
		_echecs += 1
	print(("[OK]    " if condition else "[ECHEC] ") + intitule)


func _lancer() -> void:
	_donnees = root.get_node("Joueur")
	root.get_node("Sauvegarde").chemin_carnet = CARNET
	print("=== Longue-vue de MJ ===")
	await _ouvrir("jeu")
	_verifier(_exemplaires() == 0 and _vol == null and _vue == null
		and not _combat.longue_vue_en_main, "carte de jeu : pas de longue-vue, ni vol ni visée")
	_donnees.reinitialiser()

	await _ouvrir("essai")
	_verifier(Catalogue.lister_erreurs().is_empty(), "données sans faute : %s" % [Catalogue.lister_erreurs()])
	_tester_objet()
	_tester_force()
	await _tester_en_main()
	await _tester_souris()
	await _tester_mouvement()
	await _tester_clic_droit()
	await _tester_canon()
	await _tester_vol()
	await _tester_vol_decor()
	await _tester_ennemis()
	await _tester_visee()
	await _tester_releve_etale()
	await _tester_zoom()
	await _tester_regard_recule()
	await _tester_noms()
	await _tester_retour()
	await _tester_message()
	await _tester_mort_et_sac_plein()
	await _tester_sauvegarde()
	print("=== %d / %d ===" % [_nb - _echecs, _nb])
	quit(1 if _echecs > 0 else 0)


# --- Aides --------------------------------------------------------------------

func _ouvrir(carte: String) -> void:
	change_scene_to_file(Cartes.CARTES[carte]["scene"])
	for i in 600:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == Cartes.CARTES[carte]["scene"]:
			break
	_retrouver_la_carte()
	await _physique(10)


func _retrouver_la_carte() -> void:
	_carte = current_scene
	_joueur = _carte.get_node("Player")
	_combat = _joueur.get_node("CombatJoueur")
	_vol = _joueur.get_node_or_null("VolMJ")
	_vue = _carte.get_node_or_null("LongueVue")
	_souris_du_jeu = FausseSouris.new()
	_joueur.camera_rig.souris = _souris_du_jeu


func _physique(n: int) -> void:
	for i in n:
		await physics_frame


func _images(n := 2) -> void:
	for i in n:
		await process_frame


# Comme sa case de la barre d'objets : la prend en main, ou la range. Au sac, le premier clic
# la met à sa place.
func _utiliser() -> void:
	if _donnees.personnage.equipement.obtenir(OBJET) == "":
		_carte.get_node("Hud").objet_utilise.emit(OBJET)
	_carte.get_node("Hud").objet_utilise.emit(OBJET)


func _arme() -> String:
	return OBJET if _donnees.longue_vue_en_main else _donnees.personnage.equipement.obtenir("arme")


func _exemplaires() -> int:
	return _donnees.inventaire.compter(OBJET) + int(_donnees.personnage.equipement.obtenir(OBJET) == OBJET)


# Le suivi des quêtes est à gauche, à la même hauteur que les touches.
func _verifier_place_des_touches(quand: String) -> void:
	var large: float = _vol._touches.get_minimum_size().x
	var gauche: float = _vol._touches.get_global_rect().get_center().x - large / 2.0
	var suivi: Rect2 = _carte.get_node("SuiviQuetes").panneau.get_global_rect()
	_verifier(gauche > suivi.end.x, "touches %s : à droite du suivi des quêtes (%.0f px de large, de %.0f à %.0f ; suivi jusqu'à %.0f)" % [
		quand, large, gauche, gauche + large, suivi.end.x])


func _placer_le_joueur(ou: Vector3) -> void:
	_joueur.global_position = ou
	_joueur.velocity = Vector3.ZERO
	await _physique(20)


func _touche(code: Key, alt := false) -> void:
	for appui in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.alt_pressed = alt
		e.pressed = appui
		root.push_input(e)


func _clic(bouton: MouseButton) -> void:
	for appui in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = bouton
		e.pressed = appui
		e.position = Vector2(400, 300)
		root.push_input(e, true)


# Le clic droit tenu ou relâché, comme le système l'annonce.
func _droit(enfonce: bool, ou := Vector2(640, 300)) -> void:
	_bouton(MOUSE_BUTTON_RIGHT, enfonce, ou)


func _bouton(bouton: MouseButton, enfonce: bool, ou: Vector2) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = bouton
	e.pressed = enfonce
	e.position = root.get_final_transform() * ou
	Input.parse_input_event(e)
	Input.flush_buffered_events()


# Tient « sauter » jusqu'au décollage. Un appui bref n'est qu'un saut.
func _s_envoler() -> void:
	_touche(KEY_SPACE)
	Input.action_press("sauter")
	await _physique(ceili(float(_reglages_vol()["appui_envol"]) * Engine.physics_ticks_per_second) + 3)
	Input.action_release("sauter")
	await _physique(1)


func _reglages_vol() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://scripts/bdd/data/longue_vue.json"))


# Tient le clic droit jusqu'à la visée. Un clic bref est rendu au jeu.
func _tenir_le_droit(ou := Vector2(640, 300)) -> void:
	_droit(true, ou)
	for i in 120:
		await process_frame
		if _vue.est_ouverte():
			return


# Vise au grossissement demandé, et attend que la caméra soit arrivée.
func _viser(crans := 0.0) -> void:
	_vue._cran = crans
	_droit(true)
	for i in 600:
		await process_frame
		if _vue._part == 1.0 and _vue._a_relever.is_empty():
			return


func _lacher() -> void:
	_droit(false)
	await _attendre_la_camera_du_jeu()


func _attendre_la_camera_du_jeu() -> void:
	for i in 600:
		await process_frame
		if not _vue.camera.current:
			return


func _souris(relatif: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.relative = relatif
	root.push_input(e, true)  # sans la mise à l'échelle de la fenêtre des tests


# Oriente la longue-vue vers un point, depuis l'œil.
func _regarder(point: Vector3) -> void:
	var vers: Vector3 = (point - _vue._origine).normalized()
	_vue._lacet = atan2(-vers.x, -vers.z)
	_vue._tangage = asin(vers.y)
	_vue._placer()


# Le même rayon, lancé par le test depuis la caméra.
func _temoin() -> Dictionary:
	var c: Camera3D = _vue.camera
	var devant := -c.global_basis.z
	# De très près, un peu en arrière : la caméra touche presque la surface.
	var depuis := c.global_position - devant * 0.01
	return _joueur.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(
		depuis, depuis + devant * 5000.0, Calques.OBSTACLES | Calques.PERSONNAGES, _vue._exclus))


# Distance de la caméra au premier triangle d'un dessin ; d'un paquet, au premier
# triangle de ceux de ses arbres dont la boîte est sur la ligne de visée.
func _temoin_dessin(noeud: GeometryInstance3D) -> float:
	var depuis: Vector3 = _vue.camera.global_position
	var devant: Vector3 = -_vue.camera.global_basis.z
	var maillage: Mesh = noeud.mesh if noeud is MeshInstance3D else noeud.multimesh.mesh
	var reperes := [noeud.global_transform]
	if noeud is MultiMeshInstance3D:
		reperes = _vue._decor.filter(func(d: Dictionary) -> bool: return d["noeud"] == noeud).map(
			func(d: Dictionary) -> Transform3D: return d["repere"])
	var faces := maillage.get_faces()
	var distance := INF
	for repere: Transform3D in reperes:
		if noeud is MultiMeshInstance3D and (repere * maillage.get_aabb()).intersects_ray(depuis, devant) == null:
			continue
		for i in range(0, faces.size(), 3):
			var choc = Geometry3D.ray_intersects_triangle(depuis, devant,
				repere * faces[i], repere * faces[i + 1], repere * faces[i + 2])
			if choc != null:
				distance = minf(distance, depuis.distance_to(choc))
	return distance


# Image, dans la vue de la caméra, du point visé : (0, 0) au centre de l'écran.
func _ecart_au_centre(point: Vector3) -> float:
	var local: Vector3 = _vue.camera.global_transform.affine_inverse() * point
	return Vector2(local.x, local.y).length() / maxf(-local.z, 1.0e-9) / tan(deg_to_rad(_vue.camera.fov) / 2.0)


func _valide() -> bool:
	var c: Camera3D = _vue.camera
	return c.global_transform.is_finite() and is_finite(c.fov) and c.fov >= 0.999 and c.fov <= 179.0 \
		and c.near > 0.0 and c.near < c.far and is_finite(c.far) and is_finite(_vue.zoom())


# Ce qui doit revenir à l'identique en fermant la longue-vue.
func _etat_du_jeu() -> Dictionary:
	var rig: Node3D = _joueur.camera_rig
	var environnement: Environment = _carte.get_node("WorldEnvironment").environment
	return {
		"camera": root.get_camera_3d().get_path(), "fov": root.get_camera_3d().fov,
		"far": root.get_camera_3d().far, "near": root.get_camera_3d().near,
		"bras": rig.spring_arm.spring_length,
		"position": _joueur.global_position, "pause": paused,
		"chevalier": _joueur.knight.visible, "intouchable": _combat.intouchable,
		"environnement": environnement, "brouillard": environnement.fog_enabled,
		"calques": _carte.find_children("*", "CanvasLayer", true, false).map(func(c): return [c.get_path(), c.visible]),
		"portees": _carte.find_children("*", "GeometryInstance3D", true, false).filter(
			func(g): return g.visibility_range_end > 0.0 or (g.visibility_range_begin > 0.0 and g.visibility_range_begin < 100000.0)
			).map(func(g): return [g.get_path(), g.visibility_range_begin, g.visibility_range_end]),
		"fondus": _joueur.get_node("FonduArbres").materiaux.map(
			func(m): return [m.distance_fade_mode if m is BaseMaterial3D else null, FonduArbres.bornes(m)]),
		"souris": _souris_du_jeu.mouse_mode, "vue_libre": rig.vue_libre,
	}


# --- L'objet ------------------------------------------------------------------

func _tester_objet() -> void:
	var fiche := Catalogue.obtenir_objet(OBJET)
	_verifier(_donnees.inventaire.compter(OBJET) == 1, "donnée d'emblée, un exemplaire")
	_verifier(ResourceLoader.exists(fiche["icone"]) and fiche["emplacement"] == OBJET
		and fiche["degats"] == 0 and fiche["armure"] == 0, "a son emplacement, sans dégât ni armure")
	var pieces: int = _donnees.inventaire.pieces
	_verifier(_donnees.marchand.vendre(OBJET, _donnees.inventaire) != "" and _donnees.inventaire.possede(OBJET)
		and _donnees.inventaire.pieces == pieces, "ne se vend pas")
	var tires := {}
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in 3000:
		tires[Butin.butin_de(Catalogue.obtenir_pnj("squelette_guerrier"), rng).get("id", "")] = true
		tires[Butin.butin_de_coffre(rng).get("id", "")] = true
	_verifier(tires.size() > 4 and not tires.has(OBJET), "jamais dans le butin ni les coffres (%d sortes)" % tires.size())
	var equipements := Catalogue.lister_equipements().map(func(o): return o["id"])
	_verifier(equipements.size() > 10 and not equipements.has(OBJET),
		"ni chez les marchands, ni en récompense de quête : absente de la liste de tout ce qui s'équipe (%d)" % equipements.size())
	var etal := Marchand.new()
	etal.renouveler_si_besoin(_donnees.quetes, rng)
	_verifier(etal.stock.size() > 10 and not etal.stock.keys().any(func(c: String) -> bool: return c.get_slice(":", 0) == OBJET), "et de l'étal du jour (%d lignes)" % etal.stock.size())


# Elle a sa place : l'arme reste équipée, avec tout ce qu'elle donne.
func _tester_force() -> void:
	var joueur := Joueur.new()
	_verifier(joueur.equiper("arme", "epee") or _donner(joueur, "epee"), "témoin : une épée en main")
	var bonus: int = joueur.personnage.bonus_de_degats()
	joueur.inventaire.ajouter(OBJET)
	_verifier(joueur.equiper("arme", OBJET) and joueur.personnage.equipement.obtenir("arme") == "epee"
		and joueur.personnage.equipement.obtenir(OBJET) == OBJET and not joueur.inventaire.possede(OBJET),
		"équipée, même en visant l'arme : elle va à sa place, l'épée reste")
	_verifier(bonus > 0 and joueur.personnage.bonus_de_degats() == bonus, "la force reste celle de l'épée (+%d)" % bonus)
	_verifier(joueur.tenir_la_longue_vue(true) and joueur.longue_vue_en_main and joueur.personnage.bonus_de_degats() == bonus,
		"en main : l'épée est toujours équipée")
	joueur.desequiper(OBJET)
	_verifier(not joueur.longue_vue_en_main and joueur.inventaire.possede(OBJET) and not joueur.tenir_la_longue_vue(true),
		"enlevée de sa place : elle n'est plus en main, et ne s'y prend plus")
	joueur.free()


func _donner(joueur: Node, cle: String) -> bool:
	joueur.inventaire.ajouter(cle)
	return joueur.equiper("arme", cle)


func _tester_en_main() -> void:
	var hud: Node = _carte.get_node("Hud")
	if _arme() == "":
		_donner(_donnees, "epee")
	var avant := _arme()
	await _s_envoler()
	_droit(true)
	await _images(30)
	_verifier(not _vol.actif() and not _vue.est_ouverte() and not _vol._touches.is_visible_in_tree(),
		"arme en main : ni vol ni visée, pas de touches affichées")
	_droit(false)
	hud.bouton_sac.pressed.emit()
	await _images()
	var case: Control
	for c in hud.grille_objets.get_children():
		if c.get("cle") == OBJET:
			case = c
	var clic := InputEventMouseButton.new()
	clic.button_index = MOUSE_BUTTON_RIGHT
	clic.pressed = true
	case._gui_input(clic)
	_verifier(_arme() == avant and _donnees.personnage.equipement.obtenir(OBJET) == OBJET and _exemplaires() == 1,
		"clic droit dans le sac : à sa place, l'arme (%s) reste en main" % avant)
	_utiliser()
	_verifier(_arme() == OBJET, "un clic sur elle : en main")
	hud._fermer_tous_les_panneaux()
	_donnees.poser_dans_barre(2, OBJET)
	await _images()
	var texte: String = _vol._touches.text
	_verifier(_vol._touches.is_visible_in_tree() and ["Espace", "1 / 2", "Maintenir clic droit : viser", "Molette", "Relâcher V"].all(
		func(t): return texte.contains(t)), "ses touches sont à l'écran : %s" % texte.replace("\n", " | "))
	_verifier(hud.barre_sorts.modulate.a == 1.0, "au sol, les sorts restent clairs : l'arme est prête")
	_verifier_place_des_touches("au sol")
	_verifier(Butin.nom(OBJET) == Catalogue.obtenir_objet(OBJET)["nom"], "son nom, sans niveau : « %s »" % Butin.nom(OBJET))
	_verifier(Butin.force(avant) > 0 and _donnees.meilleure_force("arme") >= Butin.force(avant),
		"le butin se mesure toujours à l'arme rangée (force %d)" % _donnees.meilleure_force("arme"))
	_touche(KEY_3, true)
	_verifier(_arme() == avant and _exemplaires() == 1 and hud.barre_sorts.modulate.a == 1.0
		and not _vol._touches.is_visible_in_tree(), "Alt + 3 : l'arme d'avant revient")
	_touche(KEY_3, true)
	_verifier(_arme() == OBJET, "Alt + 3 encore : la longue-vue")
	# La boutique ouverte : l'arme qui passe dans le sac ne doit pas partir à la vente.
	_utiliser()
	var boutique: Node = _carte.get_node("Boutique")
	boutique.ouvrir(get_nodes_in_group("pnj_amicaux").filter(
		func(p): return Catalogue.obtenir_pnj(p.id_pnj).get("marchand", false))[0])
	var ouverte: bool = boutique.est_ouvert()
	_utiliser()
	_verifier(ouverte and not boutique.est_ouvert() and _arme() == OBJET, "la prendre en main ferme la boutique")
	# Au contact d'un mannequin : ni coup automatique ni sort.
	var cible: Node3D = get_nodes_in_group("ennemis").filter(func(e): return String(e.name).begins_with("Mannequin"))[0]
	await _placer_le_joueur(cible.global_position + Vector3(0.0, 0.3, 1.6))
	_joueur.get_node("Ciblage").attaquer(cible)  # clic droit : l'arme est engagée
	_joueur.cap = PI  # face au mannequin
	var coups := []
	_combat.get_node("CoupAutomatique").frappe.connect(func(_c, d): coups.append(d))
	await _physique(150)
	_verifier(coups.is_empty() and _arme() == OBJET, "longue-vue en main : l'arme ne frappe pas seule")
	_combat.lancer("coup_puissant")
	_verifier(_arme() != OBJET and not _vol.tenue and not _combat._en_cours.is_empty(), "un sort : elle est lâchée, et le coup part tout de suite")
	await _physique(150)
	_verifier(not coups.is_empty(), "témoin : avec l'arme, le mannequin est frappé (%s)" % [coups])
	_touche(KEY_3, true)
	await _placer_le_joueur(ICI)


# --- La souris ----------------------------------------------------------------

# Longue-vue en main, la souris fait comme avec une arme ; en vol, le clic gauche dirige.
func _tester_souris() -> void:
	var rig: Node3D = _joueur.camera_rig
	var hud: Node = _carte.get_node("Hud")
	await _placer_le_joueur(ICI)
	await _images()
	_verifier(not _curseur_cache() and not rig.vue_libre, "longue-vue en main : le curseur se voit")
	var lacet := rig.rotation.y
	_souris(Vector2(100.0, 0.0))
	_verifier(rig.rotation.y == lacet, "sans rien maintenir, la souris ne tourne pas la vue")
	for en_vol: bool in [false, true]:
		if en_vol:
			await _s_envoler()
			await _images()
		rig.aligner_le_heros()
		var cap: float = _joueur.cap
		lacet = rig.rotation.y
		var coin := Vector2(420, 260)
		_bouton(MOUSE_BUTTON_LEFT, true, coin)
		await _images()
		_souris(Vector2(100.0, 0.0))
		var tourne := angle_difference(lacet, rig.rotation.y)
		_verifier(tourne < -0.2 and _curseur_cache(), "%sclic gauche maintenu : la vue tourne" % ("en vol, " if en_vol else ""))
		if en_vol:
			_verifier(absf(angle_difference(_joueur.cap, rig.rotation.y + PI)) < 0.001, "et le héros avec : on va où l'on regarde")
		else:
			_verifier(_joueur.cap == cap, "à pied, le héros garde son cap")
		_bouton(MOUSE_BUTTON_LEFT, false, coin)
		await _images()
		_verifier(not _curseur_cache() and rig.position_curseur.distance_to(coin) < 1.0, "relâché : le curseur revient au même endroit")
	_vol.eteindre()
	await _physique(60)
	await _placer_le_joueur(ICI)
	await _images()
	# En visant, il se cache ; ensuite il revient où il était.
	var ou := Vector2(500, 280)
	await _tenir_le_droit(ou)
	lacet = _vue._lacet
	_souris(Vector2(50.0, 0.0))
	_verifier(_vue.est_ouverte() and _curseur_cache() and _vue._lacet != lacet, "en visant : le curseur est caché, la souris tourne la vue")
	_droit(false, ou)
	await _attendre_la_camera_du_jeu()
	await _images()
	_verifier(not _curseur_cache() and not rig.vue_libre and rig.position_curseur.distance_to(ou) < 1.0,
		"visée finie : il revient au même endroit (%s)" % rig.position_curseur)
	var terminal := get_first_node_in_group("terminal")
	var fenetres := {
		"le sac": [hud.bouton_sac.pressed.emit, hud._fermer_tous_les_panneaux],
		"la carte": [_carte.get_node("Carte").basculer, _carte.get_node("Carte").fermer],
		"le menu": [_carte.get_node("MenuPause").ouvrir, _carte.get_node("MenuPause").fermer],
		"le chat": [terminal.ouvrir, terminal.fermer],
		"les essais (F2)": [_touche.bind(KEY_F2), _touche.bind(KEY_F2)],
		"le coffre": [_carte.get_node("Essais/CoffrePersonnel").fenetre.ouvrir, _carte.get_node("Essais/CoffrePersonnel").fenetre.fermer],
	}
	for nom: String in fenetres:
		if nom == "le coffre":  # il se ferme seul de loin
			await _placer_le_joueur(_carte.get_node("Essais/CoffrePersonnel").global_position + Vector3(0.0, 0.3, 1.4))
		fenetres[nom][0].call()
		await _images()
		var rendu := not _curseur_cache()
		fenetres[nom][1].call()
		await _images()
		_verifier(rendu and not _curseur_cache(), "%s : le curseur reste visible" % nom)
	var ciblage: Node = _joueur.get_node("Ciblage")
	ciblage.perdre()
	await _placer_le_joueur(ICI)
	_clic(MOUSE_BUTTON_LEFT)
	await _images(5)
	_verifier(not terminal.est_ouvert() and not _vue.est_ouverte() and ciblage.cible_actuelle() == null,
		"clic gauche bref sans viser : rien")
	_utiliser()
	await _images()
	lacet = rig.rotation.y
	_souris(Vector2(100.0, 0.0))
	_verifier(not _curseur_cache() and rig.rotation.y == lacet, "l'arme reprise : pareil")
	_utiliser()


func _curseur_cache() -> bool:
	return _souris_du_jeu.mouse_mode == Input.MOUSE_MODE_CAPTURED


# Clic droit maintenu : la caméra va à la visée en 0,2 s, et revient au relâchement.
func _tester_mouvement() -> void:
	await _placer_le_joueur(ICI)
	await _images()
	var jeu := root.get_camera_3d()
	var changements := _souris_du_jeu.changements
	var debut := Time.get_ticks_usec()
	_vue._cran = _vue.reglages["crans_au_depart"]
	_droit(true)
	_vue.ouvrir()  # sans l'attente du clic tenu, pour la voir partir
	print("        ouverture en %.1f ms" % [(Time.get_ticks_usec() - debut) / 1000.0])
	var ecart: float = _vue.camera.global_position.distance_to(jeu.get_global_transform_interpolated().origin)
	_verifier(_vue.est_ouverte() and root.get_camera_3d() == _vue.camera and ecart < 0.01
		and is_equal_approx(_vue.camera.fov, jeu.fov), "clic droit tenu : la visée part de la vue du jeu (%s, %s, à %.3f m, %.2f et %.2f degrés)" % [
		_vue.est_ouverte(), root.get_camera_3d(), ecart, _vue.camera.fov, jeu.fov])
	var duree := 0.0
	var milieu := false
	var saccade := 0.0
	var total: float = jeu.global_position.distance_to(_vue._pose.origin)
	while _vue._part < 1.0 and duree < 2.0:
		var avant: Vector3 = _vue.camera.global_position
		var part: float = _vue._part
		await process_frame
		duree += minf(root.get_process_delta_time(), _vue.PAS_MAX)
		milieu = milieu or _vue.camera.fov < jeu.fov - 1.0 and _vue.camera.fov > _vue._angle + 1.0
		# Une course en douceur ne dépasse jamais 1,5 fois sa vitesse moyenne.
		if _vue._part > part:
			saccade = maxf(saccade, _vue.camera.global_position.distance_to(avant) / total / (_vue._part - part))
	_verifier(milieu and saccade > 1.0 and saccade < 1.6 and duree >= 0.17 and duree < 0.27,
		"elle avance en douceur et arrive en %.2f s (au plus %.2f fois la vitesse moyenne)" % [duree, saccade])
	_verifier(_vue.camera.global_transform.is_equal_approx(_vue._pose) and absf(_vue.zoom() - 2.07) < 0.01,
		"la vue s'est rapprochée : zoom ×%.2f la première fois" % _vue.zoom())
	_verifier(_vue._texte.text.contains("Clic gauche : envoyer une remarque"), "l'aide : %s" % _vue._texte.text.get_slice("\n", 1))
	for i in 5:
		_clic(MOUSE_BUTTON_WHEEL_UP)
	_souris(Vector2(80.0, -20.0))
	var regard := Vector2(_vue._lacet, _vue._tangage)
	_droit(false)
	await _images(1)
	_verifier(not _vue.est_ouverte() and not paused and _joueur.can_process(),
		"relâché : on sort tout de suite, le héros répond")
	await _attendre_la_camera_du_jeu()
	var rig: Node3D = _joueur.camera_rig
	_verifier(root.get_camera_3d() == jeu and absf(angle_difference(rig.rotation.y, regard.x)) < 0.001
		and absf(rig.pitch_pivot.rotation.x - regard.y) < 0.001 and not _curseur_cache(),
		"retour à la vue du jeu, tournée vers ce qu'on visait")
	_verifier(_souris_du_jeu.changements == changements + 2, "le curseur se cache une fois et revient une fois, sans clignoter")
	await _tenir_le_droit()
	_verifier(is_equal_approx(_vue.zoom(), pow(1.2, 9)), "le zoom choisi est gardé : ×%.1f" % _vue.zoom())
	for i in 20:
		_clic(MOUSE_BUTTON_WHEEL_DOWN)
	await _lacher()
	await _tenir_le_droit()
	_verifier(is_equal_approx(_vue.zoom(), pow(1.2, -11)) and _valide()
		and _vue._pose.origin.distance_to(_vue._pivot) > _vue._recul, "en vue reculée aussi : ×%.2f" % _vue.zoom())
	# Un nouvel appui pendant que la vue revient.
	_droit(false)
	await _images()
	_droit(true)
	_vue.ouvrir()
	await _images()
	_verifier(_vue.est_ouverte() and _vue._jeu == jeu, "viser de nouveau avant la fin du retour")
	_touche(KEY_ESCAPE)
	await _images()
	_verifier(not _vue.est_ouverte() and not paused and not _carte.get_node("MenuPause").est_ouvert(),
		"Échap sort de la visée, sans ouvrir le menu")
	await _images(20)
	_verifier(not _vue.est_ouverte(), "le clic droit encore tenu ne la rouvre pas")
	await _lacher()


# Le même clic droit : tenu, longue-vue en main ; bref, longue-vue puis arme en main.
func _tester_clic_droit() -> void:
	var coffre: Node3D = _carte.get_node("Essais/CoffrePersonnel")
	var ciblage: Node = _joueur.get_node("Ciblage")
	await _placer_le_joueur(coffre.global_position + Vector3(0.0, 0.3, 1.6))
	await _regarder_en_jeu(coffre)
	await _tenir_le_droit()
	await _lacher()
	_verifier(not coffre.fenetre.est_ouverte(), "clic droit tenu devant le coffre, longue-vue en main : on vise, il reste fermé")
	await _regarder_en_jeu(coffre)
	_joueur.camera_rig.tourner(0.3, 0.0, false)  # il n'est plus au centre de l'écran
	await _physique(5)
	await _images()
	await _clic_droit_bref(_a_l_ecran(coffre.global_position + Vector3.UP * 0.4))
	_verifier(not _vue_ouverte_au_clic and coffre.fenetre.est_ouverte(), "clic droit bref : on ne vise pas, le coffre sous le curseur s'ouvre")
	coffre.fenetre.fermer()
	await _images()
	_utiliser()
	await _images()
	await _clic_droit_bref(_a_l_ecran(coffre.global_position + Vector3.UP * 0.4))
	_verifier(not _vue_ouverte_au_clic and coffre.fenetre.est_ouverte(), "témoin : arme en main, le même clic l'ouvre")
	coffre.fenetre.fermer()

	var poste: Dictionary = _carte.get_node("BulleEnnemis").obtenir_postes().filter(
		func(p): return p["vivant"] and String(p["id_pnj"]).begins_with("squelette"))[0]
	var la: Vector3 = poste["position"]
	_combat.intouchable = true
	await _placer_le_joueur(Vector3(la.x + 5.0, _sol_sous(la) + 0.3, la.z))
	await _physique(60)
	var proches := get_nodes_in_group("ennemis").filter(func(e): return str(e.get("id_pnj")).begins_with("squelette"))
	proches.sort_custom(func(a, b): return a.global_position.distance_to(_joueur.global_position) \
		< b.global_position.distance_to(_joueur.global_position))
	var squelette: Node3D = proches[0]
	for e in proches:
		e.set_physics_process(false)
	for main in ["longue-vue", "arme"]:
		_utiliser()
		await _regarder_en_jeu(squelette)
		ciblage.perdre()
		if main == "longue-vue":
			await _tenir_le_droit()
			_verifier(_vue.est_ouverte() and ciblage.cible_actuelle() == null, "clic droit tenu, longue-vue en main : on vise, rien n'est ciblé")
			await _lacher()
			await _regarder_en_jeu(squelette)
		await _clic_droit_bref(_a_l_ecran(squelette.global_position + Vector3.UP * 1.0))
		if main == "longue-vue":
			# Deux contrôles : l'ancien échouait parfois sans qu'on sache lequel manque (#407).
			_verifier(not _vue_ouverte_au_clic, "clic droit bref, longue-vue en main : on ne vise pas"
				+ (" (%s)" % _etat_au_clic if _vue_ouverte_au_clic else ""))
			var cible: Node3D = ciblage.cible_actuelle()
			_verifier(cible == squelette, "et le squelette au centre est ciblé" + ("" if cible == squelette else " (%s ; %s)" % [cible, _etat_au_clic]))
		else:
			_verifier(not _vue_ouverte_au_clic and ciblage.cible_actuelle() == squelette, "témoin : arme en main, le même clic le cible")
	ciblage.perdre()
	for e in proches:
		e.set_physics_process(true)
	_combat.intouchable = false
	_utiliser()
	await _placer_le_joueur(ICI)


var _vue_ouverte_au_clic := false
var _etat_au_clic := ""


# Ce qui peut empêcher longue_vue.gd de s'ouvrir, juste avant l'appui.
func _noter_l_etat(ou: Vector2) -> void:
	var devant := root.find_children("*", "Control", true, false).filter(func(c: Control) -> bool:
		return c.mouse_filter == Control.MOUSE_FILTER_STOP and c.is_visible_in_tree() and c.get_global_rect().has_point(ou))
	_etat_au_clic = "clic en %s, en main %s, vie %d, retour au départ %s, physique du héros %s, pause %s, devant le clic %s" % [
		ou, _arme(), _joueur.get_node("StatsVitales").pv_courants, _joueur.get_node("RetourAuSpawn").en_cours(),
		_joueur.is_physics_processing(), paused, devant.map(func(c: Control) -> String: return str(c.get_path()))]


func _clic_droit_bref(ou: Vector2) -> void:
	_noter_l_etat(ou)
	_droit(true, ou)
	_etat_au_clic += ", ouverte dès l'appui %s" % _vue.est_ouverte()
	await _images(1)
	_vue_ouverte_au_clic = _vue.est_ouverte()
	_droit(false, ou)
	await _images()
	await _attendre_la_camera_du_jeu()


# Tourne la caméra du jeu vers une cible, comme le ferait la souris.
func _regarder_en_jeu(cible: Node3D) -> void:
	var rig: Node3D = _joueur.camera_rig
	var vers := cible.global_position - _joueur.global_position
	rig.rotation.y = atan2(vers.x, vers.z) + PI
	rig.pitch_pivot.rotation.x = deg_to_rad(-35.0)
	rig.aligner_le_heros()
	await _physique(5)
	await _images()


func _a_l_ecran(point: Vector3) -> Vector2:
	return root.get_camera_3d().unproject_position(point)


# Dans le canon, tout est au canon : ni visée, ni vol. Après le tir, elle sert de nouveau.
func _tester_canon() -> void:
	var canon: Node3D = _carte.get_node("Essais/Canon")
	canon._joueur = _joueur
	_joueur.global_position = canon._place_libre()
	_joueur.velocity = Vector3.ZERO
	await _physique(5)
	canon.entrer()
	await _images()
	_droit(true)
	await _s_envoler()
	await _images(30)
	_verifier(canon.occupe and not _vue.est_ouverte() and not _vol.actif() and not _joueur.camera_rig.vue_libre,
		"dans le canon : ni visée, ni vol")
	_vue.ouvrir()
	_verifier(not _vue.est_ouverte(), "même demandée autrement")
	_droit(false)
	canon.angle = 60.0
	canon._orienter()
	await _physique(3)
	canon.tirer()
	_verifier(not canon.occupe and _joueur.get_node("VolPlane").actif(), "témoin : le canon l'a tiré")
	await _physique(20)
	await _s_envoler()
	var haut := _joueur.global_position.y
	await _physique(60)
	_verifier(_vol.actif() and not _joueur.get_node("VolPlane").actif() and absf(_joueur.global_position.y - haut) < 0.5,
		"Espace tenu pendant le vol du canon : elle prend le relais")
	await _placer_le_joueur(ICI + Vector3.UP * 5.0)
	_utiliser()
	await _attendre_le_sol()
	_verifier(_joueur.is_on_floor() and _joueur.global_position.distance_to(ICI) < 4.0,
		"et il se pose où on le lâche (%s)" % _joueur.global_position)
	_utiliser()


# --- Le vol -------------------------------------------------------------------

func _tester_vol() -> void:
	await _placer_le_joueur(ICI)
	var pv: int = _joueur.get_node("StatsVitales").pv_courants
	var couches := [_joueur.collision_layer, _joueur.collision_mask, _joueur.motion_mode]
	var depart := _joueur.global_position
	_touche(KEY_SPACE)
	Input.action_press("sauter")
	await _physique(5)
	Input.action_release("sauter")
	await _physique(3)
	_verifier(not _vol.actif() and _joueur.global_position.y > depart.y + 0.2, "Espace bref : il saute, comme avec une arme")
	await _physique(90)
	_verifier(_joueur.is_on_floor() and not _vol.actif(), "et retombe sur ses pieds")
	await _s_envoler()
	_verifier(_vol.actif() and _vol.point_de_depart.distance_to(depart) < 0.1, "Espace tenu : il s'envole")
	depart = _joueur.global_position
	_verifier_place_des_touches("en vol")
	await _physique(60)
	_verifier(_joueur.global_position.distance_to(depart) < 0.01, "sans rien toucher, il reste en l'air")
	Input.action_press("sauter")
	await _physique(300)
	Input.action_release("sauter")
	var haut := _joueur.global_position.y
	_verifier(absf(haut - depart.y - 5.0 * _vol.vitesse) < 2.0, "Espace monte sans limite : %.0f m en 5 s" % (haut - depart.y))
	Input.action_press("marcher")
	await _physique(60)
	Input.action_release("marcher")
	_verifier(absf(haut - _joueur.global_position.y - _vol.vitesse) < 1.0 and _vol.etat == _vol.Etat.VOL, "Maj descend")
	var avant: float = _vol.vitesse
	_touche(KEY_2)
	_touche(KEY_2)
	_touche(KEY_1)
	_verifier(is_equal_approx(_vol.vitesse, avant * 1.5), "2 : plus vite, 1 : moins vite (%d m/s)" % roundi(_vol.vitesse))
	var bras: float = _joueur.camera_rig.spring_arm.spring_length
	_clic(MOUSE_BUTTON_WHEEL_DOWN)
	await _images()
	_verifier(_joueur.camera_rig.spring_arm.spring_length > bras and is_equal_approx(_vol.vitesse, avant * 1.5),
		"en vol, la molette zoome et ne change pas la vitesse")
	_clic(MOUSE_BUTTON_WHEEL_UP)
	var ici := _joueur.global_position
	Input.action_press("avancer")
	await _physique(60)
	Input.action_release("avancer")
	var fait := _joueur.global_position - ici
	_verifier(absf(fait.length() - _vol.vitesse) < 1.5 and fait.normalized().dot(_joueur.devant()) > 0.99,
		"les touches de course avancent : %.0f m/s" % fait.length())
	for i in 100:
		_touche(KEY_2)
	_verifier(_vol.vitesse == 400.0, "vitesse au plus : 400 m/s")
	for i in 100:
		_touche(KEY_1)
	_verifier(_vol.vitesse == 2.0, "vitesse au moins : 2 m/s")
	_vol.vitesse = 20.0

	await _placer_le_joueur(ICI + Vector3.UP * 80.0)
	_utiliser()
	_verifier(_arme() != OBJET and _vol.etat == _vol.Etat.CHUTE and _joueur.is_physics_processing(),
		"changer d'arme en l'air : il retombe, encore protégé")
	await _attendre_le_sol()
	_verifier(not _vol.actif() and _joueur.is_on_floor(), "il touche le sol")
	_verifier(_joueur.get_node("StatsVitales").pv_courants == pv, "sans dégât")
	_verifier([_joueur.collision_layer, _joueur.collision_mask, _joueur.motion_mode] == couches
		and not _combat.intouchable and _combat.est_vivant() and _joueur.camera_rig.pitch_min_deg == -60.0
		and _joueur.camera_rig.pitch_max_deg == 20.0 and _joueur.get_node("VolPlane").is_physics_processing(),
		"tout est remis après le vol")
	await _s_envoler()
	_verifier(not _vol.actif(), "sans la longue-vue, Espace tenu ne fait plus voler")
	_utiliser()
	await _s_envoler()
	await _placer_le_joueur(ICI + Vector3.UP * 4.0)
	Input.action_press("marcher")
	await _physique(60)
	Input.action_release("marcher")
	_verifier(not _vol.actif() and _joueur.is_on_floor() and _arme() == OBJET,
		"descendre jusqu'au sol : il se pose, longue-vue en main")


func _attendre_le_sol() -> void:
	for i in 900:
		await physics_frame
		if not _vol.actif():
			return


func _tester_vol_decor() -> void:
	# À travers un mur du château, puis lâché dedans.
	var mur: Node3D = _carte.get_node("Chateau/Mur_Nord_1")
	await _s_envoler()
	await _placer_le_joueur(mur.global_position + Vector3(0.0, 1.0, 8.0))
	_joueur.cap = PI  # vers -Z, face au mur
	Input.action_press("avancer")
	await _physique(48)
	Input.action_release("avancer")
	_verifier(_joueur.global_position.z < mur.global_position.z - 5.0, "il traverse les murs")
	await _placer_le_joueur(ICI + Vector3.UP * 5.0)
	Input.action_press("marcher")
	await _physique(120)
	Input.action_release("marcher")
	_verifier(absf(_joueur.global_position.y - _sol_sous(ICI)) < 0.3, "le terrain, lui, l'arrête")
	await _s_envoler()
	await _placer_le_joueur(mur.global_position + Vector3(0.0, 1.0, 0.0))
	_utiliser()
	await _attendre_le_sol()
	var place := PhysicsShapeQueryParameters3D.new()
	place.shape = _joueur.get_node("Collision").shape
	place.transform = Transform3D(Basis.IDENTITY, _joueur.global_position + Vector3.UP * 0.95)
	place.exclude = [_joueur.get_rid()]
	place.collision_mask = Calques.OBSTACLES
	_verifier(not _vol.actif() and _joueur.get_world_3d().direct_space_state.intersect_shape(place).is_empty(),
		"lâché dans un mur : il en ressort (%s)" % _joueur.global_position)
	# Hors de la carte.
	_utiliser()
	await _placer_le_joueur(ICI)
	var depart := _joueur.global_position
	await _s_envoler()
	await _placer_le_joueur(Vector3(900.0, 50.0, 0.0))
	_utiliser()
	await _attendre_le_sol()
	_verifier(_joueur.global_position.distance_to(depart) < 2.0, "lâché hors de la carte : retour au départ du vol")
	_utiliser()


func _sol_sous(ou: Vector3) -> float:
	var r := _joueur.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(
		ou + Vector3.UP * 200.0, ou + Vector3.DOWN * 200.0, Calques.SOL))
	return r.position.y


func _tester_ennemis() -> void:
	var poste: Dictionary = _carte.get_node("BulleEnnemis").obtenir_postes().filter(
		func(p): return p["vivant"] and String(p["id_pnj"]).begins_with("squelette"))[0]
	var la: Vector3 = poste["position"]
	await _placer_le_joueur(Vector3(la.x + 4.0, _sol_sous(la) + 0.3, la.z))
	var ennemi: Node3D
	for i in 600:
		await physics_frame
		for e in get_nodes_in_group("ennemis"):
			# Un squelette du poste, pas un garde des feux d'alarme : son grand coup dure plus longtemps.
			if e.global_position.distance_to(_joueur.global_position) < 20.0 and "etat" in e and String(e.id_pnj).begins_with("squelette"):
				ennemi = e
		if ennemi != null and ennemi.etat in [ennemi.Etat.POURSUITE, ennemi.Etat.ATTAQUE]:
			break
	_verifier(ennemi.etat in [ennemi.Etat.POURSUITE, ennemi.Etat.ATTAQUE], "témoin : il attaque un joueur à pied")
	await _s_envoler()
	var pv: int = _joueur.get_node("StatsVitales").pv_courants
	# Il finit d'abord le pas ou le coup qu'il a commencé : moins d'une seconde.
	var attente := 0
	while attente < 60 and not ennemi.etat in [ennemi.Etat.RETOUR, ennemi.Etat.REPOS]:
		await _physique(1)
		attente += 1
	_verifier(ennemi.etat in [ennemi.Etat.RETOUR, ennemi.Etat.REPOS], "le joueur s'envole, il renonce (en %d images)" % attente)
	_combat.recevoir_degats(50)
	_combat.tuer(true)
	_verifier(_joueur.get_node("StatsVitales").pv_courants >= pv, "aucun coup ne porte pendant ce vol")
	# Le vol normal, lui, garde ses règles.
	var evenement: Node = _carte.get_node("Essais/EvenementManche")
	var lac: Array = evenement._lac.get("centre", [0.0, 0.0])
	_joueur.global_position = Vector3(lac[0], 40.0, lac[1])
	_verifier(not evenement._scene_prete({"pres_du_lac_m": 30.0, "delai_ideal_s": 0.0}, 1.0),
		"survoler le lac avec la longue-vue ne lance pas l'évènement")
	await _placer_le_joueur(ICI + Vector3.UP)
	Input.action_press("marcher")
	await _attendre_le_sol()
	Input.action_release("marcher")
	_verifier(_combat.est_vivant() and not _combat.ignore_des_ennemis, "posé : les ennemis le voient de nouveau")


# --- La longue-vue ------------------------------------------------------------

# Le décor se relève un peu par image ; à la fin, c'est le même que relevé d'un coup.
func _tester_releve_etale() -> void:
	var ordinaire: float = _vue.reglages["releve_ms_par_image"]
	_vue.reglages["releve_ms_par_image"] = 0.5
	_vue._cran = 0.0
	_droit(true)
	for i in 120:
		await process_frame
		if _vue.est_ouverte():
			break
	var au_debut: int = _vue._decor.size()
	_verifier(_vue.est_ouverte() and not _vue._a_relever.is_empty(), "la visée est ouverte avant la fin du relevé (%d dessins)" % au_debut)
	await _viser()
	var centres: PackedVector3Array = _vue._centres.duplicate()
	_vue._relever_le_decor(_carte)
	_vue._poursuivre_le_releve(true)
	_verifier(centres.size() > au_debut and centres == _vue._centres, "relevé par morceaux ou d'un coup : les mêmes %d dessins" % centres.size())
	await _lacher()
	_verifier(_vue._a_relever.is_empty() and _vue._decor.is_empty(), "fermée : plus rien à relever")
	_vue.reglages["releve_ms_par_image"] = ordinaire


func _tester_visee() -> void:
	await _placer_le_joueur(ICI)
	await _viser()
	_verifier(root.get_camera_3d() == _vue.camera and not _joueur.knight.visible, "première personne")
	_verifier(_carte.find_children("*", "CanvasLayer", true, false).filter(
		func(c): return c.visible).map(func(c): return c.name) == [&"LongueVue"], "l'interface est cachée, sauf le bandeau")
	var point: Control = _vue.get_node("PointRouge")
	_verifier(point.is_visible_in_tree() and point.get_global_rect().position.distance_to(
		root.get_visible_rect().get_center()) < 1.0, "le point rouge est au centre : %s" % point.get_global_rect().position)
	# Dans 60 directions, le test lance son propre rayon : sur les corps physiques,
	# ou triangle par triangle quand c'est un dessin qui est devant.
	var pire := 0.0
	var corps := 0
	var dessins := 0
	for i in 60:
		_vue._lacet = TAU * i / 60.0
		_vue._tangage = deg_to_rad(-25.0 + (i % 7) * 5.0)
		_vue._placer()
		if _vue.vise.is_empty():
			continue
		var temoin := _temoin()
		var noeud: Node3D = _vue.vise["noeud"]
		if noeud is CollisionObject3D:
			corps += 1
			pire = maxf(pire, _vue.vise["position"].distance_to(temoin["position"]) if noeud == temoin.get("collider") else INF)
		elif noeud is GeometryInstance3D:
			dessins += 1
			var distance := _temoin_dessin(noeud)
			pire = maxf(pire, absf(distance - _vue.vise["distance"]))
			if not temoin.is_empty() and _vue.camera.global_position.distance_to(temoin["position"]) < distance - 0.01:
				pire = INF
	var debut := Time.get_ticks_usec()
	for i in 60:
		_vue._lacet = TAU * i / 60.0
		_vue._placer()
	print("        %d dessins relevés, %.2f ms par visée" % [_vue._decor.size(), (Time.get_ticks_usec() - debut) / 60000.0])
	_verifier(corps > 20 and dessins > 3 and pire < 0.01,
		"point visé : %d corps et %d dessins, écart au plus %.4f m" % [corps, dessins, pire])
	var avant := _joueur.global_position
	Input.action_press("avancer")
	Input.action_press("sauter")
	await _physique(30)
	Input.action_release("avancer")
	Input.action_release("sauter")
	_verifier(_joueur.global_position == avant, "le personnage ne bouge pas")
	var pv: int = _joueur.get_node("StatsVitales").pv_courants
	_combat.recevoir_degats(10)
	_verifier(not _combat.lancer("coup_rapide") and _joueur.get_node("StatsVitales").pv_courants == pv,
		"il n'attaque pas et ne prend pas de coup")
	var sorts := []
	var noter := func(i): sorts.append(i)
	_carte.get_node("Hud").sort_demande.connect(noter)
	_touche(KEY_1)
	_touche(KEY_B)
	_carte.get_node("Hud").sort_demande.disconnect(noter)
	_verifier(sorts.is_empty() and _carte.get_node("Hud").panneau_ouvert == null, "les touches du jeu ne répondent plus")
	await _lacher()


func _tester_zoom() -> void:
	await _placer_le_joueur(ICI)
	await _viser()
	for but in [["le terrain", ICI + Vector3(3.0, -1.0, 6.0)], ["le donjon", _carte.get_node("Chateau/Donjon").global_position + Vector3.UP * 3.0]]:
		_vue._cran = 0.0
		if but[0] == "le donjon":  # de plus haut, sans arbre devant
			_vue._origine = but[1] + Vector3(-40.0, 35.0, 0.0)
		_regarder(but[1])
		var origine: Vector3 = _vue.camera.global_position
		var vise: Vector3 = _vue.vise["position"]
		var distance: float = _vue.vise["distance"]
		# En avant : la taille à l'écran grandit du même facteur à chaque cran.
		var ok := true
		var au_centre := 0.0
		var ecart := 0.0
		var facteurs := []
		var taille := _taille_apparente(vise)
		for i in 45:
			_clic(MOUSE_BUTTON_WHEEL_UP)
			ok = ok and _valide()
			var nouvelle := _taille_apparente(vise)
			facteurs.append(nouvelle / taille)
			taille = nouvelle
			au_centre = maxf(au_centre, _ecart_au_centre(vise))
			ecart = maxf(ecart, _vue.vise["position"].distance_to(vise))
		_verifier(ok, "%s : 45 crans en avant, aucune valeur invalide (à %.0f m)" % [but[0], distance])
		_verifier(facteurs.all(func(f): return absf(f - 1.2) < 0.02),
			"%s : chaque cran grossit de 1,2, sans butée (de %.3f à %.3f)" % [but[0], facteurs.min(), facteurs.max()])
		_verifier(ecart < 0.01 and au_centre < 0.05, "%s : le point visé ne bouge pas (%.4f m) et reste au centre (%.4f)" % [but[0], ecart, au_centre])
		_verifier(_vue.camera.near < _vue.camera.global_position.distance_to(vise)
			and _vue.camera.far > distance, "%s : le point visé est dans ce que la caméra affiche" % but[0])
		var temoin := _temoin()
		_verifier(not temoin.is_empty() and temoin.position.distance_to(_vue.vise["position"]) < 0.01,
			"%s : au plus près aussi, exact à 1 cm (%s, %s)" % [but[0], temoin, _vue.vise])
		for i in 45:
			_clic(MOUSE_BUTTON_WHEEL_DOWN)
		_verifier(is_equal_approx(_vue.zoom(), 1.0) and _vue.camera.global_position.distance_to(origine) < 0.01,
			"%s : 45 crans en arrière : la vue de départ" % but[0])
		# Puis plus loin que l'œil nu.
		var recul := 0.0
		ok = true
		au_centre = 0.0
		var recule := true
		var sous_terre := 0
		for i in 45:
			_clic(MOUSE_BUTTON_WHEEL_DOWN)
			ok = ok and _valide()
			var d: float = _vue.camera.global_position.distance_to(vise)
			recule = recule and d > recul * 1.15
			recul = d
			au_centre = maxf(au_centre, _ecart_au_centre(vise))
			if d < 300.0 and _vue.camera.global_position.y < _sol_sous_ou(_vue.camera.global_position):
				sous_terre += 1
		_verifier(ok and recule, "%s : 45 crans en arrière de plus, sans butée : %.0f km" % [but[0], recul / 1000.0])
		_verifier(au_centre < 0.05, "%s : toujours au centre (%.4f)" % [but[0], au_centre])
		_verifier(sous_terre == 0, "%s : la caméra ne passe pas sous le terrain" % but[0])
		_verifier(_toute_la_carte(), "%s : toute la carte est dans l'image" % but[0])
		for i in 45:
			_clic(MOUSE_BUTTON_WHEEL_UP)
		_verifier(_vue.camera.global_position.distance_to(origine) < 0.05, "%s : et retour à l'œil" % but[0])
	# Le ciel : rien à toucher, le zoom marche quand même.
	_vue._cran = 0.0
	_vue._origine = ICI + Vector3.UP * 80.0  # au-dessus des arbres
	_vue._tangage = deg_to_rad(80.0)
	_vue._lacet = 0.0
	_vue._placer()
	_verifier(_vue.vise.is_empty(), "rien à viser dans le ciel : %s" % [_vue.vise])
	var valide := true
	for i in 45:
		_vue.zoomer(1.0)
		valide = valide and _valide()
	for i in 90:
		_vue.zoomer(-1.0)
		valide = valide and _valide()
	_verifier(valide and _toute_la_carte(), "vers le ciel : 45 crans dans chaque sens, valeurs valides (%s, %s)" % [
		valide, _vue.camera.global_transform])
	for i in 400:
		_vue.zoomer(-1.0)
	valide = _valide()
	for i in 900:
		_vue.zoomer(1.0)
	_verifier(valide and _valide(), "des centaines de crans : toujours valide")
	await _lacher()


# Combien de fois la hauteur de l'écran un objet d'un mètre au point visé.
func _taille_apparente(point: Vector3) -> float:
	var c: Camera3D = _vue.camera
	return 0.5 / (c.global_position.distance_to(point) * tan(deg_to_rad(c.fov) / 2.0))


func _sol_sous_ou(ou: Vector3) -> float:
	var r := _joueur.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(
		Vector3(ou.x, 500.0, ou.z), Vector3(ou.x, -500.0, ou.z), Calques.SOL))
	return r.position.y if not r.is_empty() else -INF


func _toute_la_carte() -> bool:
	for coin in [Vector3(-240, 0, -240), Vector3(240, 0, -240), Vector3(240, 0, 240), Vector3(-240, 0, 240)]:
		var local: Vector3 = _vue.camera.global_transform.affine_inverse() * coin
		if local.z > 0.0 or -local.z > _vue.camera.far \
				or maxf(absf(local.x), absf(local.y)) > -local.z * tan(deg_to_rad(_vue.camera.fov) / 2.0):
			return false
	return true


func _tester_regard_recule() -> void:
	await _placer_le_joueur(ICI)
	await _viser()
	_regarder(ICI + Vector3(3.0, -1.0, 6.0))
	var fov_deux := _angle_pour_100_pixels(0)
	_verifier(absf(_angle_pour_100_pixels(12) * pow(1.2, 12) / fov_deux - 1.0) < 0.05,
		"la sensibilité de la souris suit le zoom")
	_vue._cran = 0.0
	_vue._placer()
	for i in 25:
		_vue.zoomer(-1.0)
	var camera: Vector3 = _vue.camera.global_position
	var ancien: Vector3 = _vue.vise["position"]
	_souris(Vector2(60.0, -40.0))
	var nouveau: Vector3 = _vue.vise["position"]
	_verifier(_vue.camera.global_position.distance_to(camera) < 0.05 and nouveau.distance_to(ancien) > 5.0,
		"en vue reculée, la souris choisit un autre point sans déplacer la caméra")
	for i in 40:
		_vue.zoomer(1.0)
	_verifier(_vue.vise["position"].distance_to(nouveau) < 0.05 and _vue.zoom() > 10.0,
		"zoomer descend vers ce point (%.3f m d'écart)" % _vue.vise["position"].distance_to(nouveau))
	await _lacher()


func _angle_pour_100_pixels(crans: int) -> float:
	_vue._cran = float(crans)
	_vue._placer()
	var avant: float = _vue._lacet
	_souris(Vector2(100.0, 0.0))
	var angle := absf(angle_difference(_vue._lacet, avant))
	_vue._lacet = avant
	return angle


func _tester_noms() -> void:
	await _placer_le_joueur(ICI)
	await _viser()
	_regarder(ICI + Vector3(1.0, -1.0, 3.0))
	_verifier(_vue.vise["nom"] == "terrain" and _vue.vise["chemin"] == "Terrain", "terrain : %s" % [_vue.vise])
	var cas := {
		"arbre": _carte.get_node("DecorsForest/Tree_01"), "rocher": _carte.get_node("Decors/Rock_1_A"),
		"buisson": _carte.get_node("Decors/Bush_1_A"), "mur du château": _carte.get_node("Chateau/Mur_Ouest"),
		"grande tour du château": _carte.get_node("Chateau/Donjon"),
	}
	for nom in cas:
		var chemin := String(_carte.get_path_to(cas[nom]))
		_viser_de_pres(cas[nom].global_position + Vector3.UP * (0.3 if nom in ["rocher", "buisson"] else 1.0), chemin)
		_verifier(_vue.vise.get("nom") == nom and (_vue.vise["chemin"] + "/").begins_with(chemin + "/"),
			"%s : %s" % [nom, _vue.vise])
	# Dans le donjon ouvert, une dalle (« Sol5 ») n'est pas le terrain.
	var dalle: Vector3 = _carte.get_node("Chateau/Donjon/DonjonOuvert/Salle/Sol5").global_position
	_vue._origine = dalle + Vector3(0.0, 1.5, 0.0)
	_vue._tangage = deg_to_rad(-89.0)
	_vue._placer()
	_verifier(_vue.vise.get("nom") == "grande tour du château", "dalle du donjon : %s" % [_vue.vise])
	# Ce qui n'a pas de corps physique : feuillage, rocher des collines, eau.
	var loin: Node3D = _carte.get_node("ForestFar").find_children("TreeFar_*", "StaticBody3D", false, false)[3]
	# À côté du tronc, qui a un corps, lui : les branches seules.
	for i in 48:
		_viser_de_pres(loin.global_position + Vector3(cos(TAU * i / 8.0), 4.0 + floorf(i / 8.0) * 0.6, sin(TAU * i / 8.0)),
			String(_carte.get_path_to(loin)))
		if _vue.vise.get("noeud") is MultiMeshInstance3D and _vue.vise["chemin"] == String(_carte.get_path_to(loin)):
			break
	_verifier(_vue.vise.get("nom") == "arbre" and _vue.vise["chemin"] == String(_carte.get_path_to(loin))
		and _vue.vise["noeud"] is MultiMeshInstance3D, "feuillage : le bon arbre (%s)" % [_vue.vise])
	# Assez gros pour être dessiné de loin (nature.gd, « petits ») : les autres n'y sont plus.
	var paquet: MultiMeshInstance3D = _carte.get_node("DecorsCollines/Rochers_Rock_3_A")
	var attendu := ""
	for i in paquet.multimesh.instance_count:
		var repere: Transform3D = paquet.global_transform * load("res://scripts/arbres.gd")._lire(paquet.multimesh, i)
		attendu = "DecorsCollines/Rochers_Rock_3_A[%d]" % i
		_viser_de_pres(repere * paquet.multimesh.mesh.get_aabb().get_center(), attendu)
		if _vue.vise.get("chemin") == attendu:
			break
	_verifier(_vue.vise.get("nom") == "rocher" and _vue.vise["chemin"] == attendu,
		"rocher des collines (%s) : %s" % [attendu, _vue.vise])
	var lac: Array = _carte.get_node("Essais/EvenementManche")._lac["centre"]
	_vue._origine = Vector3(lac[0], 12.0, lac[1])
	_vue._tangage = deg_to_rad(-89.0)
	_vue._placer()
	_verifier(_vue.vise.get("nom") == "eau", "eau du lac : %s" % [_vue.vise])
	await _lacher()
	# Un ennemi loin du joueur apparaît quand on le vise.
	var poste: Dictionary = {}
	for p in _carte.get_node("BulleEnnemis").obtenir_postes():
		if not p["charge"] and p["vivant"] and Bulle.distance_a_plat(p["position"], ICI) > Bulle.RAYON_SORTIE_ENNEMIS:
			poste = p
			break
	await _viser()
	_viser_de_pres(poste["position"] + Vector3.UP * 0.2)
	for i in 120:
		await physics_frame
		_viser_de_pres(poste["position"] + Vector3.UP * 0.9)
	_verifier(_vue.vise.get("nom") == Catalogue.obtenir_pnj(poste["id_pnj"])["nom"], "ennemi au loin : %s" % [_vue.vise])
	_verifier(paused and _vue.vise["noeud"].find_children("*", "GeometryInstance3D", true, false).all(
		func(g): return g.transparency == 0.0), "le jeu est en pause, on le voit quand même tout de suite")
	await _lacher()
	await _physique(5)
	_verifier(not _carte.get_node("BulleEnnemis").obtenir_postes().any(
		func(p): return p["charge"] and p["position"].distance_to(poste["position"]) < 1.0),
		"fermée, elle ne garde plus d'ennemis au loin")


# Pose l'œil à quelques mètres, dans une direction dégagée, et vise. [param chemin] : ce
# qu'on veut toucher, quand autre chose peut se trouver devant.
func _viser_de_pres(point: Vector3, chemin := "") -> void:
	for i in 16:
		var depuis := point + Vector3(cos(TAU * i / 16.0) * 6.0, 1.5, sin(TAU * i / 16.0) * 6.0)
		_vue._origine = depuis
		_regarder(point)
		if not _vue.vise.is_empty() and _vue.vise["position"].distance_to(point) < 3.0 and _vue.vise["nom"] != "terrain" \
				and (_vue.vise["chemin"] + "/").begins_with(chemin + "/" if chemin != "" else ""):
			return


func _tester_retour() -> void:
	await _placer_le_joueur(ICI)
	await _images(5)
	var avant := _etat_du_jeu()
	_verifier(avant["portees"].size() > 0 and avant["fondus"].size() > 0, "témoin : distances d'affichage et fondus à remettre")
	await _viser()
	for i in 30:
		_vue.zoomer(1.0)
	await _images(5)
	_souris(Vector2(300.0, 40.0))
	for i in 60:
		_vue.zoomer(-1.0)
	await _images(5)
	_verifier(_joueur.knight.visible, "de loin, on voit le chevalier")
	var pendant := _etat_du_jeu()
	_verifier(pendant["portees"].is_empty() and pendant["calques"] != avant["calques"], "témoin : la visée change bien le jeu")
	await _lacher()
	var apres := _etat_du_jeu()
	for cle in avant:
		_verifier(apres[cle] == avant[cle], "tout revient en place : %s" % cle)
	await _images(5)
	Input.action_press("avancer")
	await _physique(30)
	Input.action_release("avancer")
	_verifier(_joueur.global_position.distance_to(avant["position"]) > 1.0,
		"le joueur marche de nouveau (%s)" % (_joueur.global_position - avant["position"]))
	# Pendant le vol : la visée le suspend, puis il reprend.
	await _s_envoler()
	await _placer_le_joueur(ICI + Vector3.UP * 30.0)
	var ici := _joueur.global_position
	await _viser()
	Input.action_press("sauter")
	await _physique(30)
	_verifier(_joueur.global_position == ici, "longue-vue en plein vol : il reste sur place")
	await _lacher()
	await _physique(30)
	Input.action_release("sauter")
	_verifier(_vol.actif() and _combat.intouchable and _joueur.global_position.y > ici.y + 5.0, "le vol reprend ensuite")
	# Désarmé en pleine visée (un autre système) : tout se referme.
	await _viser()
	_donnees.tenir_la_longue_vue(false)
	_verifier(not _vue.est_ouverte() and not paused
		and _vol.etat == _vol.Etat.CHUTE, "arme changée pendant la visée : elle se ferme et le vol s'arrête")
	await _lacher()
	await _images()
	_verifier(root.get_camera_3d() == _vue._jeu and not _curseur_cache() and not _vue.is_processing(),
		"et la vue du jeu revient, curseur visible (%s, %s, %s)" % [root.get_camera_3d(), _curseur_cache(), _vue.is_processing()])
	await _attendre_le_sol()
	_utiliser()


# --- Le message ---------------------------------------------------------------

func _tester_message() -> void:
	var terminal := get_first_node_in_group("terminal")
	_verifier(terminal != null, "le terminal se trouve par son groupe")
	if terminal == null:
		return
	var dossier := OS.get_cache_dir().path_join("test_longue_vue_%d" % OS.get_process_id())
	terminal.dossier = dossier
	terminal._numero = -1
	terminal.prendre_image = func() -> Image: return Image.create(64, 36, false, Image.FORMAT_RGB8)
	await _placer_le_joueur(ICI)
	await _viser()
	var donjon: Vector3 = _carte.get_node("Chateau/Donjon").global_position + Vector3.UP * 3.0
	_vue._origine = donjon + Vector3(-40.0, 35.0, 0.0)  # sans arbre devant
	_regarder(donjon)
	for i in 5:
		_clic(MOUSE_BUTTON_WHEEL_UP)
	var vise: Dictionary = _vue.vise.duplicate()
	var camera: Vector3 = _vue.camera.global_position
	_clic(MOUSE_BUTTON_LEFT)
	for i in 60:
		await process_frame
		if terminal.est_ouvert():
			break
	await _images(1)
	_verifier(terminal.est_ouvert() and _vue.est_ouverte() and not _curseur_cache(),
		"clic gauche : la saisie s'ouvre, le curseur revient")
	_droit(false)
	_souris(Vector2(200.0, 0.0))
	_clic(MOUSE_BUTTON_WHEEL_UP)
	await _images(5)
	_verifier(_vue.est_ouverte() and is_equal_approx(_vue.zoom(), pow(1.2, 5)) and _vue.vise["position"] == vise["position"]
		and _vue.camera.global_position == camera, "clic droit relâché, la vue reste sur le point pendant la saisie")
	terminal._ligne.text = "ce mur est trop haut"
	_touche(KEY_ENTER)
	await _images(20)
	_verifier(not terminal.est_ouvert() and not _vue.est_ouverte() and not _curseur_cache(),
		"Entrée : envoyé, on retrouve le jeu")
	var ligne := _derniere_ligne(dossier)
	print("        ", JSON.stringify(ligne))
	_verifier(ligne.get("texte") == "ce mur est trop haut" and ligne.get("carte") == "essai" \
		and ligne.get("position") is Array and ligne.get("version") != null, "le message garde ce qui existait")
	_verifier(ligne.get("image") is String and FileAccess.file_exists(ligne["image"]), "il a son image")
	_verifier(ligne.get("point_vise") is Array and _vecteur(ligne["point_vise"]).distance_to(vise["position"]) < 0.01,
		"point_vise : %s" % [ligne.get("point_vise")])
	var objet: Dictionary = ligne.get("objet_vise", {})
	_verifier(objet.get("nom") == "grande tour du château" and String(objet.get("chemin", "")).begins_with("Chateau/Donjon"),
		"objet_vise : %s" % [ligne.get("objet_vise")])
	_verifier(ligne.get("position_camera") is Array and _vecteur(ligne["position_camera"]).distance_to(camera) < 0.01,
		"position_camera : %s" % [ligne.get("position_camera")])
	_verifier(ligne.get("zoom") is float and absf(ligne["zoom"] - pow(1.2, 5)) < 0.001, "zoom : %s" % [ligne.get("zoom")])
	# Échap annule tout ; le clic droit toujours tenu, on vise encore.
	var fichiers := DirAccess.get_files_at(dossier).size()
	var envoyees := _lignes(dossier)
	await _attendre_la_camera_du_jeu()
	await _viser()
	_clic(MOUSE_BUTTON_LEFT)
	for i in 60:
		await process_frame
		if terminal.est_ouvert():
			break
	terminal._ligne.text = "non, rien"
	_verifier(terminal.est_ouvert(), "témoin : une deuxième remarque")
	_touche(KEY_ESCAPE)
	await _images(20)
	_verifier(not terminal.est_ouvert() and _lignes(dossier) == envoyees and DirAccess.get_files_at(dossier).size() == fichiers,
		"Échap : rien n'est envoyé, ni gardé")
	_verifier(_vue.est_ouverte() and _curseur_cache(), "clic droit toujours tenu : on vise encore")
	_vue._origine += Vector3.UP * 40.0  # au-dessus des arbres
	_vue._tangage = deg_to_rad(80.0)
	_vue._placer()
	terminal.envoyer("le ciel")
	ligne = _derniere_ligne(dossier)
	_verifier(ligne["texte"] == "le ciel" and ligne["point_vise"] == null and ligne["objet_vise"] == null,
		"un message tapé en visant part aussi avec la visée ; vers le ciel, point nul")
	_verifier(ligne["numero"] == envoyees + 1, "les numéros se suivent malgré l'annulation (%d)" % ligne["numero"])
	await _lacher()
	terminal.envoyer("sans longue-vue")
	_verifier(not _derniere_ligne(dossier).has("point_vise"), "longue-vue fermée : message ordinaire")
	for fichier in DirAccess.get_files_at(dossier):
		DirAccess.remove_absolute(dossier.path_join(fichier))
	DirAccess.remove_absolute(dossier)


func _lignes(dossier: String) -> int:
	return FileAccess.get_file_as_string(dossier.path_join("du_joueur.jsonl")).count("\n")


func _derniere_ligne(dossier: String) -> Dictionary:
	var lignes := FileAccess.get_file_as_string(dossier.path_join("du_joueur.jsonl")).split("\n", false)
	return JSON.parse_string(lignes[-1]) if not lignes.is_empty() else {}


func _vecteur(liste: Array) -> Vector3:
	return Vector3(liste[0], liste[1], liste[2])


# --- Toujours là --------------------------------------------------------------

func _tester_mort_et_sac_plein() -> void:
	_verifier(_arme() == OBJET, "témoin : elle est en main")
	_donnees.inventaire.ajouter("epee:rare:1:force")
	# La mort de la carte d'essai : partie neuve, carte rechargée.
	var ancienne := _carte
	_combat.tuer(true)
	for i in 1800:
		await physics_frame
		if not is_instance_valid(ancienne) and current_scene != null and current_scene.is_node_ready() \
				and not current_scene.get_node("Player/RetourAuSpawn").en_cours():
			break
	_verifier(not is_instance_valid(ancienne) and not _donnees.inventaire.possede("epee:rare:1:force"),
		"témoin : la mort fait perdre la partie")
	_retrouver_la_carte()
	await _physique(10)
	var neuf := Joueur.new()
	var arme_neuve: String = neuf.personnage.equipement.obtenir("arme")
	neuf.free()
	_verifier(_exemplaires() == 1 and _donnees.inventaire.possede(OBJET), "la partie neuve en donne une, dans le sac")
	_verifier(_arme() == arme_neuve and not _vol.tenue and not _combat.longue_vue_en_main,
		"et le joueur a l'arme de départ (%s)" % _arme())
	# La mort qui ne coûte que l'équipement (interrupteur de F1).
	_donnees.poser_dans_barre(2, OBJET)
	_utiliser()
	_donnees.inventaire.ajouter("epee:rare:1:force")
	_verifier(_arme() == OBJET, "témoin : de nouveau en main")
	_donnees.perdre_l_equipement()
	_verifier(not _donnees.inventaire.possede("epee:rare:1:force") and _donnees.inventaire.compter(OBJET) == 1
		and _arme() == arme_neuve and _donnees.barre_objets[2] == OBJET,
		"équipement perdu : elle est dans le sac et garde sa case dans la barre")
	# Sac plein : elle va droit à sa place. Les autres cadeaux, eux, attendent.
	_donnees.reinitialiser()
	_donnees.inventaire.ajouter("epee:rare:1:force", int(Catalogue.reglages_butin()["cases_sac"]))
	await _ouvrir("essai")
	_verifier(_exemplaires() == 1 and _donnees.longue_vue_portee() == OBJET and _donnees.inventaire.compter("epee:rare:1:force") == int(Catalogue.reglages_butin()["cases_sac"]),
		"sac plein : elle est à sa place, et rien n'a bougé dans le sac")
	_donnees.inventaire.retirer("epee:rare:1:force", Catalogue.reglages_butin()["fournis"].values().map(
		func(objets: Array) -> int: return objets.size()).reduce(func(a: int, b: int) -> int: return a + b) - 1)
	await _ouvrir("essai")
	_verifier(_exemplaires() == 1, "de la place pour les autres cadeaux : toujours une seule longue-vue")
	_verifier(not _donnees.inventaire.peut_recevoir("bouclier_rond"), "témoin : le sac est de nouveau plein")
	var epees: int = _donnees.inventaire.compter("epee:rare:1:force")
	_donner(_donnees, "epee:rare:1:force")
	_utiliser()
	_utiliser()
	_verifier(_arme() == "epee:rare:1:force" and _donnees.inventaire.compter("epee:rare:1:force") == epees and _exemplaires() == 1,
		"sac plein : l'arme échangée n'est pas perdue")


func _tester_sauvegarde() -> void:
	var sauvegarde: Node = root.get_node("Sauvegarde")
	var ancien: String = sauvegarde.chemin
	sauvegarde.chemin = CHEMIN
	_donnees.poser_dans_barre(0, OBJET)
	_utiliser()
	await _placer_le_joueur(ICI)
	var depart := _joueur.global_position
	await _s_envoler()
	_joueur.global_position = ICI + Vector3.UP * 200.0
	sauvegarde.actif = true
	sauvegarde._corps = _joueur
	_verifier(_vol.actif() and sauvegarde._sauvegarder_partie(), "sauvegarde en plein vol")
	sauvegarde.actif = false
	sauvegarde._corps = null
	var relu := Joueur.new()
	var resultat: Dictionary = sauvegarde.charger(relu)
	_verifier(resultat["reussite"] and relu.personnage.equipement.obtenir(OBJET) == OBJET and not relu.longue_vue_en_main
		and relu.barre_objets[0] == OBJET, "relue : à sa place, rangée, et dans la barre")
	_verifier(resultat["position"].distance_to(depart) < 0.1, "on reprendra au départ du vol, pas en plein ciel")
	_verifier(relu.personnage.equipement.obtenir("arme") == "epee:rare:1:force", "relue : l'arme en main")
	relu.free()
	# Rechargée avec elle en main : pas de deuxième, et elle marche tout de suite.
	await _ouvrir("essai")
	_verifier(_exemplaires() == 1 and _arme() != OBJET and not _vol.tenue and not _combat.longue_vue_en_main,
		"carte rechargée : une seule, à sa place, l'arme en main")
	_utiliser()
	await _s_envoler()
	_verifier(_vol.actif(), "et elle fait voler")
	await _ouvrir("jeu")
	_verifier(not _donnees.longue_vue_en_main and _exemplaires() == 1, "partie sur la carte de jeu avec elle en main : l'arme en main, elle n'est pas perdue")
	for fichier in [CHEMIN, CHEMIN + ".precedent", CARNET]:
		DirAccess.remove_absolute(fichier)
	sauvegarde.chemin = ancien
