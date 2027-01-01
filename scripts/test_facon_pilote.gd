extends SceneTree
## =============================================================================
## test_facon_pilote.gd — Une façon de jouer, le pilotage : tout suit la souris
## =============================================================================
## Appel, virage vers la souris, piqué, remontée, roulis, gaz, tir, zoom, retour à pied, saut,
## la commande, changement de carte en vol, et le choc. Chaque étape
## a sa ligne au journal.
##   godot --headless --path . -s res://scripts/test_facon_pilote.gd

const Calques := preload("res://scripts/calques.gd")
const Cartes := preload("res://scripts/cartes.gd")
const Commandes := preload("res://scripts/commandes_terminal.gd")
const CARNET := "user://test_facon_pilote_manches.cfg"
const ICI := Vector3(0.0, 1.0, 12.0)

var _echecs := 0
var _nb := 0
var _donnees: Node
var _carte: Node
var _joueur: CharacterBody3D
var _combat: Node
var _facons: Node
var _soldat: Node
var _avion: Node
var _lignes: Array[String] = []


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
	_carte = current_scene
	_joueur = _carte.get_node("Player")
	_combat = _joueur.get_node("CombatJoueur")
	_facons = _carte.get_node_or_null("FaconsDeJouer")
	_soldat = _facons.get_node("SoldatDuFutur") if _facons != null else null
	_avion = _soldat.avion if _soldat != null else null
	_joueur.camera_rig.souris = FausseSouris.new()
	await _physique(10)


func _touche(code: Key) -> void:
	for enfonce: bool in [true, false]:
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


# Vrai si une ligne du journal depuis [param depuis] contient [param texte].
func _au_journal(texte: String, depuis := 0) -> bool:
	for i in range(depuis, _lignes.size()):
		if texte in _lignes[i]:
			return true
	return false


func _au_sol() -> void:
	_joueur.get_node("VolPlane").arreter()
	_joueur.global_position = ICI
	_joueur.velocity = Vector3.ZERO
	_donnees.personnage.restaurer_tout()
	await _physique(20)


# Le nez et le regard d'un coup dans cette direction, en radians.
func _orienter(tangage: float, cap: float) -> void:
	_avion._pilote.tangage = tangage
	_avion._pilote.cap = cap
	_avion._pilote.roulis = 0.0
	_regarder(tangage, cap)


func _regarder(tangage: float, cap: float) -> void:
	_soldat._rig.pitch_pivot.rotation.x = tangage
	_soldat._rig.rotation.y = cap


func _lancer() -> void:
	_donnees = root.get_node("Joueur")
	root.get_node("Sauvegarde").actif = false
	root.get_node("Sauvegarde").chemin_carnet = CARNET
	root.get_node("Debug").ligne_notee.connect(func(ligne: String) -> void: _lignes.append(ligne))
	root.size = Vector2i(1280, 720)
	await _ouvrir("essai")
	_verifier(_avion != null, "carte d'essai : le soldat et son avion sont là")
	if _avion != null:
		_facons.prendre("soldat")
		await _au_sol()
		await _tester_l_appel()
		if _avion.en_vol:
			await _tester_le_pilotage()
			await _tester_les_touches()
			await _tester_la_vue_libre()
			await _tester_le_tir()
			await _tester_le_retour()
			await _tester_la_commande()
			await _tester_le_changement_de_carte()
			await _tester_le_choc()
	print("=== %d / %d ===" % [_nb - _echecs, _nb])
	quit(1 if _echecs > 0 else 0)


func _tester_l_appel() -> void:
	print("-- L'appel --")
	var place := _joueur.global_position
	var refus: String = _avion.refus()
	_verifier(refus == "", "à découvert, il peut venir : « %s »" % refus)
	var depuis := _lignes.size()
	_touche(KEY_3)
	await _images(4)
	var vue: Camera3D = _soldat.vue
	var pilote: RefCounted = _avion._pilote
	_verifier(_avion.en_vol and vue.current, "touche 3 : à bord")
	if not _avion.en_vol:
		return
	var recul: Vector3 = vue.global_position - pilote.place
	_verifier(recul.dot(_avion.nez()) < -5.0 and recul.length() < 30.0, "la vue est derrière l'avion : %.0f m" % recul.length())
	_verifier(_avion._vue._appareil.visible and _avion._vue._appareil.global_position.distance_to(pilote.place) < 0.1, "l'avion se voit, là où il vole")
	_verifier(_joueur.global_position.distance_to(place) < 0.5 and not _joueur.knight.visible and _combat.intouchable, "le corps reste à sa place, caché et intouchable")
	_verifier(_au_journal("avion : à bord depuis", depuis), "au journal : la montée à bord")


func _tester_le_pilotage() -> void:
	print("-- Le pilotage --")
	var pilote: RefCounted = _avion._pilote
	var vol: Dictionary = _avion.fiche["vol"]
	pilote.place = pilote.centre + Vector3.UP * 100.0
	_orienter(0.0, 0.0)
	await _images()
	var cap: float = pilote.cap
	var reste: float = _avion.reste
	_regarder(0.0, cap + 0.8)
	await _physique(40)
	var tourne := rad_to_deg(angle_difference(cap, pilote.cap))
	var permis: float = float(vol["virage_deg_s"]) * (reste - _avion.reste)
	_verifier(tourne > permis * 0.5 and tourne < permis * 1.3 + 2.0 and pilote.roulis > 0.1,
		"il vire vers la souris, sans dépasser %.0f°/s : %.1f° pour %.1f° permis, couché dans le virage" % [vol["virage_deg_s"], tourne, permis])
	pilote.place = pilote.centre + Vector3.UP * 120.0
	_orienter(-0.9, 0.0)
	var haut: float = pilote.place.y
	await _physique(50)
	var vite: float = pilote.allure
	_verifier(vite > float(vol["vitesse_combat"]) + 8.0 and pilote.place.y < haut - 20.0, "piqué : il descend et prend de la vitesse, %.0f m/s" % vite)
	haut = pilote.place.y
	_orienter(0.6, 0.0)
	await _physique(50)
	_verifier(pilote.place.y > haut + 10.0 and pilote.allure < vite - 5.0 and pilote.allure > float(vol["vitesse_combat"]) * 0.6,
		"remontée : %.0f m de plus, la vitesse y passe, %.0f m/s" % [pilote.place.y - haut, pilote.allure])
	var depuis := _lignes.size()
	_avion._avant_note = 0.0
	await _physique(3)
	_verifier(_au_journal("avion : gaz", depuis) and _au_journal("au-dessus du sol", depuis), "au journal : les gaz et la hauteur, de temps en temps")


func _tester_les_touches() -> void:
	print("-- Les touches --")
	var pilote: RefCounted = _avion._pilote
	pilote.place = pilote.centre + Vector3.UP * 100.0
	_orienter(0.0, 0.0)
	await _images(2)
	var cap: float = pilote.cap
	Input.action_press("pivoter_gauche")
	await _physique(30)
	var roulis: float = pilote.roulis
	var vire := angle_difference(cap, pilote.cap)
	Input.action_release("pivoter_gauche")
	await _physique(2)
	_verifier(roulis > 0.8 and vire > 0.15, "A : il roule à gauche (%.0f°) et vire (%.0f°)" % [rad_to_deg(roulis), rad_to_deg(vire)])
	var garde: float = pilote.cap
	await _physique(40)
	_verifier(absf(angle_difference(garde, pilote.cap)) < 0.12 and absf(pilote.roulis) < roulis * 0.6,
		"lâchée : il se remet à plat et garde ce cap (%.1f° de plus)" % rad_to_deg(angle_difference(garde, pilote.cap)))
	_orienter(0.0, 0.0)
	Input.action_press("pivoter_droite")
	await _physique(30)
	_verifier(pilote.roulis < -0.8 and angle_difference(0.0, pilote.cap) < -0.15, "D : à droite")
	Input.action_release("pivoter_droite")
	_orienter(0.0, 0.0)
	pilote.gaz = 1.0
	Input.action_press("avancer")
	await _physique(60)
	Input.action_release("avancer")
	var plein: float = pilote.gaz
	await _physique(30)
	_verifier(plein > 1.25 and absf(pilote.gaz - plein) < 0.01, "W monte les gaz (%d %%), ils y restent" % roundi(plein * 100.0))
	var vite: float = pilote.allure
	Input.action_press("reculer")
	await _physique(90)
	Input.action_release("reculer")
	_verifier(pilote.gaz < 0.8 and pilote.allure < vite * 0.85, "S les baisse : %d %%, %.0f m/s" % [roundi(pilote.gaz * 100.0), pilote.allure])
	pilote.gaz = 1.0
	var champ: float = _avion.champ
	_clic(MOUSE_BUTTON_WHEEL_UP, true)
	_clic(MOUSE_BUTTON_WHEEL_UP, false)
	await _images(2)
	_verifier(_avion.champ < champ, "molette : le zoom")
	_avion.champ = champ
	var aide: String = _avion.aide_des_touches()
	_verifier("rouler" in aide and "gaz" in aide, "le rappel des touches : « %s »" % aide)


# C tenue trois secondes : la vue tourne autour de lui, il garde son cap et son inclinaison,
# le canon tire dans son axe ; relâchée, la vue revient derrière lui.
func _tester_la_vue_libre() -> void:
	print("-- Vue libre (C) --")
	var pilote: RefCounted = _avion._pilote
	var vue: Camera3D = _soldat.vue
	# Vers le point d'appel : quatre secondes tout droit ne le mènent pas à « loin_max_m », où il ferait demi-tour.
	pilote.place = pilote.centre + Vector3(0.0, 110.0, 160.0)
	_orienter(0.05, 0.0)
	pilote.roulis = 0.4
	await _images(2)
	var depuis := _lignes.size()
	_verifier(InputMap.has_action("vue_libre") and InputMap.action_get_events("vue_libre").any(func(e: InputEvent) -> bool:
		return e is InputEventKey and e.physical_keycode == KEY_C), "l'action « vue_libre » est sur C")
	Input.action_press("vue_libre")
	await _images(2)
	var cap: float = pilote.cap
	var roulis: float = pilote.roulis
	var tangage: float = pilote.tangage
	_regarder(0.3, cap + 2.1)  # la souris tourne la vue
	var tirs: int = _avion._bilan.get("obus", 0)
	_clic(MOUSE_BUTTON_LEFT, true)
	await _physique(178)
	var axe: float = (_avion.point_vise() - pilote.place).normalized().dot(_avion.nez())
	var de_lui: Vector3 = vue.global_position - pilote.place
	var tourne := Vector2(de_lui.x, de_lui.z).angle_to(Vector2(-_avion.nez().x, -_avion.nez().z))
	var regarde: float = (-vue.global_basis.z).dot((pilote.place - vue.global_position).normalized())
	_clic(MOUSE_BUTTON_LEFT, false)
	_verifier(_avion.vue_libre() and absf(angle_difference(cap, pilote.cap)) < 0.01 and absf(angle_difference(roulis, pilote.roulis)) < 0.01
		and absf(tangage - pilote.tangage) < 0.01, "trois secondes de vue libre : même cap, même inclinaison (%.1f° et %.1f° d'écart)" % [
		rad_to_deg(angle_difference(cap, pilote.cap)), rad_to_deg(angle_difference(roulis, pilote.roulis))])
	_verifier(absf(tourne) > 1.5 and regarde > 0.9, "la vue a tourné autour de lui (%.0f°) et le regarde" % rad_to_deg(absf(tourne)))
	_verifier(_avion._bilan.get("obus", 0) > tirs and axe > 0.999, "le canon tire dans l'axe de l'avion, pas du regard")
	Input.action_release("vue_libre")
	await _physique(90)
	var recul: Vector3 = vue.global_position - pilote.place
	_verifier(not _avion.vue_libre() and not _avion._retour and absf(angle_difference(_soldat._rig.rotation.y, pilote.cap)) < 0.03
		and recul.dot(_avion.nez()) < -5.0, "relâchée : la vue est revenue derrière lui")
	_verifier(absf(angle_difference(cap, pilote.cap)) < 0.03, "et il n'a pas tourné pour autant (%.1f°)" % rad_to_deg(angle_difference(cap, pilote.cap)))
	_verifier(_au_journal("avion : vue libre,", depuis) and _au_journal("vue libre finie (relâchée)", depuis), "au journal : la vue libre, son début et sa fin")
	_verifier("vue libre" in _avion.aide_des_touches(), "le rappel des touches la dit")


func _tester_le_tir() -> void:
	print("-- Le tir --")
	var ennemi: Node3D = load("res://scenes/ennemi.tscn").instantiate()
	ennemi.id_pnj = "squelette_guerrier"
	ennemi.position = _joueur.global_position + _joueur.devant() * 8.0
	_carte.add_child(ennemi)
	await _physique(3)
	ennemi.set_physics_process(false)
	var pilote: RefCounted = _avion._pilote
	var but := ennemi.global_position + Vector3.UP * 0.8
	for cote in 48:  # le premier côté d'où rien ne cache l'ennemi
		var de := but + Vector3(sin(TAU * cote / 48.0) * 90.0, 70.0, cos(TAU * cote / 48.0) * 90.0)
		var rayon := PhysicsRayQueryParameters3D.create(de, but, Calques.OBSTACLES, [_joueur.get_rid(), ennemi.get_rid()])
		if _avion._espace().intersect_ray(rayon).is_empty():
			pilote.place = de
			break
	var vers: Vector3 = (but - pilote.place).normalized()
	_orienter(asin(vers.y), atan2(-vers.x, -vers.z))
	await _images(1)
	var vie: int = ennemi.personnage.obtenir_pv()
	var depuis := _lignes.size()
	_clic(MOUSE_BUTTON_LEFT, true)
	await _physique(20)
	_clic(MOUSE_BUTTON_LEFT, false)
	_orienter(0.3, pilote.cap)
	var tirs: int = _avion._bilan.get("obus", 0)
	await _physique(40)
	_verifier(tirs >= 2 and (not is_instance_valid(ennemi) or ennemi.personnage.obtenir_pv() < vie), "clic gauche : le canon tire, %d obus, l'ennemi est touché" % tirs)
	_verifier(_avion._bilan.get("obus", 0) == tirs, "clic lâché : plus rien ne part")
	_verifier(_au_journal("avion : rafale de", depuis), "au journal : la rafale")
	if is_instance_valid(ennemi):
		ennemi.queue_free()


func _tester_le_retour() -> void:
	print("-- Retour à pied --")
	var place: Vector3 = _avion._pilote.centre
	var depuis := _lignes.size()
	Input.action_press("vue_libre")
	await _physique(3)
	for essai: Node in get_nodes_in_group("essai_en_cours"):
		essai.arreter("test")
	await _physique(5)
	_verifier(not _avion.vue_libre() and _au_journal("vue libre finie (arrêté)", depuis), "sortie pendant C tenue : la vue libre finit avec le vol")
	Input.action_release("vue_libre")
	await _physique(2)
	var accroupi: bool = _soldat.accroupi
	_touche(KEY_C)
	await _physique(2)
	_verifier(_soldat.accroupi != accroupi and InputMap.action_get_events("profil").any(func(e: InputEvent) -> bool:
		return e is InputEventKey and e.physical_keycode == KEY_C), "à pied, C garde ce qu'elle fait")
	_touche(KEY_C)
	await _physique(2)
	_verifier(not _avion.en_vol and _joueur.global_position.distance_to(place) < 1.0 and _joueur.knight.visible and not _combat.intouchable
		and _joueur.is_physics_processing() and not _avion._vue._appareil.visible, "/stop : au sol, à pied, visible et vulnérable ; l'avion disparaît")
	_verifier(_au_journal("avion : fini", depuis), "au journal : la descente")
	_verifier(_soldat.en_main and _avion.attente > 60.0, "le fusil revient, l'avion se fait attendre")
	_avion.attente = 0.0
	_avion.appeler()
	await _images()
	_touche(KEY_3)
	await _physique(5)
	_verifier(not _avion.en_vol and _joueur.get_node("VolPlane").actif(), "3 à bord : il saute, en vol plané")
	_verifier(_au_journal("avion : il saute", depuis), "au journal : le saut")
	await _au_sol()


func _tester_la_commande() -> void:
	print("-- /avion --")
	_facons.rendre()
	await _images()
	var depuis := _lignes.size()
	var dit := Commandes.executer("/avion")
	for i in 60:
		await process_frame
		if _avion.en_vol:
			break
	_verifier(_avion.en_vol and _facons.en_cours == "soldat", "/avion depuis le héros : soldat, et à bord tout de suite (« %s »)" % dit)
	_verifier(_au_journal("avion : commande /avion", depuis), "au journal : la commande")


func _tester_le_changement_de_carte() -> void:
	print("-- Changement de carte en vol --")
	_verifier(_avion.en_vol, "en vol")
	await _ouvrir("essai")
	_verifier(_avion != null and not _avion.en_vol and _joueur.knight.visible and not _combat.intouchable and _joueur.is_physics_processing(),
		"carte rouverte : à pied, entier")
	_verifier(Commandes.a_une_fonction("avion"), "et /avion y est encore")
	_facons.prendre("soldat")
	await _au_sol()


func _tester_le_choc() -> void:
	print("-- Le choc --")
	_avion.attente = 0.0
	_avion.appeler()
	await _images()
	_donnees.personnage.immortel = false
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)
	var place: Vector3 = _avion._pilote.centre
	_avion._pilote.place = place + Vector3.UP * 35.0
	_orienter(-1.1, _avion._pilote.cap)
	var depuis := _lignes.size()
	Input.action_press("vue_libre")  # le choc pendant la vue libre
	for i in 180:
		await physics_frame
		if not _avion.en_vol:
			break
	await _physique(3)
	Input.action_release("vue_libre")
	_verifier(_au_journal("vue libre finie (écrasé contre", depuis), "écrasé pendant C tenue : la vue libre finit avec lui")
	_verifier(not _avion.en_vol and not _avion._vue._appareil.visible, "piqué dans le sol : l'avion est détruit")
	_verifier(_donnees.personnage.obtenir_pv() <= 0 and _facons.en_cours == "", "et le pilote meurt : %d points de vie" % _donnees.personnage.obtenir_pv())
	_verifier(_au_journal("écrasé contre", depuis) and _au_journal("le pilote meurt", depuis), "au journal : le choc et sa cause")
	for ligne in _lignes.slice(depuis):
		if "écrasé contre" in ligne:
			print("        " + ligne)
