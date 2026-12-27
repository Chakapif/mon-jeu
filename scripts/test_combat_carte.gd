extends SceneTree
## =============================================================================
## test_combat_carte.gd — Le combat de la carte de jeu, règle par règle (#90)
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_combat_carte.gd
##
## De vraies touches, dans la vraie scène, sur un terrain plat et vide. Les
## ennemis sont posés à la main ; leur coup est déclenché quand il le faut. Finit
## par la carte d'essai, qui doit garder l'ancien combat.

const EnnemiAnnonce := preload("res://scripts/ennemi_annonce.gd")
const CombatAction := preload("res://scripts/combat_action.gd")
const LIEU := Vector3(-95.0, 0.1, 45.0)
const CAP := 0.0  # vers +Z

var _echecs := 0
var _scene: Node
var _joueur: CharacterBody3D
var _combat: Node
var _personnage: Personnage
var _hud: Node


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Combat de la carte de jeu ===")
	await _ouvrir("res://scenes/main.tscn")
	_tester_la_barre()
	await _tester_rien_tout_seul()
	await _tester_l_epee()
	await _tester_la_charge()
	await _tester_le_contre()
	await _tester_les_poignards()
	await _tester_le_bouclier()
	await _tester_le_blocage()
	await _tester_l_esquive()
	await _tester_le_saut()
	await _tester_les_appuis_en_avance()
	await _tester_le_coup_annonce()
	await _tester_le_groupe()
	await _tester_la_mort_d_un_ennemi()
	await _tester_la_carte_d_essai()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


# --- Outils --------------------------------------------------------------------

func _verifier(ok: bool, texte: String) -> void:
	print("[OK] " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _ouvrir(chemin: String) -> void:
	change_scene_to_file(chemin)
	for i in 600:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == chemin:
			break
	_scene = current_scene
	_joueur = _scene.get_node("Player")
	_combat = _joueur.get_node("CombatJoueur")
	_hud = _scene.get_node("Hud")
	_personnage = root.get_node("Joueur").personnage
	await _images(5)


func _images(nombre: int) -> void:
	for i in nombre:
		await physics_frame


func _secondes(duree: float) -> void:
	await _images(roundi(duree * 60.0))


func _touche(code: Key, enfoncee: bool) -> void:
	var evenement := InputEventKey.new()
	evenement.physical_keycode = code
	evenement.pressed = enfoncee
	Input.parse_input_event(evenement)


func _taper(code: Key) -> void:
	_touche(code, true)
	await _images(2)
	_touche(code, false)
	await _images(1)


## Remet le héros à neuf, seul, au milieu du terrain.
func _place_nette() -> void:
	for poste in _scene.get_node("BulleEnnemis")._postes:
		if is_instance_valid(poste.noeud):
			poste.noeud.free()
	_scene.get_node("BulleEnnemis").set_physics_process(false)
	for ennemi in get_nodes_in_group("ennemis"):
		ennemi.free()
	for code in [KEY_W, KEY_A, KEY_S, KEY_D, KEY_Q, KEY_E, KEY_R, KEY_SHIFT, KEY_SPACE]:
		_touche(code, false)
	await _images(2)
	_combat.interrompre()
	_combat._recharges.clear()
	_combat._demandes.clear()
	_combat._charger(0)
	_combat.souffle = 100.0
	_combat._invulnerable = 0.0
	_personnage.restaurer_tout()
	_joueur.global_position = LIEU
	_joueur.velocity = Vector3.ZERO
	_joueur.cap = CAP
	_joueur.get_node("Knight").rotation.y = CAP
	await _images(4)


## Un squelette immobile à cet angle (degrés, 0 = devant) et cette distance.
func _poser(angle: float, distance: float, id := "squelette_guerrier") -> Node3D:
	var ennemi: Node3D = load("res://scenes/ennemi.tscn").instantiate()
	ennemi.set_script(EnnemiAnnonce)
	ennemi.id_pnj = id
	ennemi.position = _joueur.global_position + _vers(angle) * distance
	_scene.add_child(ennemi)
	ennemi.set_physics_process(false)
	return ennemi


func _vers(angle: float) -> Vector3:
	return Vector3(sin(deg_to_rad(angle)), 0.0, cos(deg_to_rad(angle)))


func _pv(ennemi: Node3D) -> int:
	return ennemi.personnage.obtenir_pv()


## Le joueur reçoit un coup de 20 venu de cet angle. Renvoie les PV perdus.
func _recevoir(angle: float) -> int:
	var avant := _personnage.obtenir_pv()
	_combat.recevoir_degats(20, _vers(angle))
	return avant - _personnage.obtenir_pv()


# --- Règles --------------------------------------------------------------------

func _tester_la_barre() -> void:
	print("\n-- La barre --")
	_verifier(_combat is CombatAction, "la carte de jeu a le nouveau combat")
	var cases: Dictionary = _combat.get_node("BarreCombat").cases
	var touches := {}
	for id in cases:
		touches[id] = cases[id].etiquette_numero.text
	_verifier(touches == {"coup_rapide": "1", "coup_puissant": "2", "lancer_poignards": "3",
		"coup_bouclier": "R", "blocage": "R", "esquive": "Maj"},
		"chaque action a sa case et sa vraie touche : %s" % touches)
	_verifier(cases.values().all(func(c): return c.image_icone.texture != null and c.is_visible_in_tree()),
		"chaque case a son icône")
	var barre: Control = _hud.barre_sorts
	var boutons: Control = _hud.barre_actions
	_verifier(barre.get_global_rect().end.x <= boutons.get_global_rect().position.x
		and barre.get_global_rect().position.x >= 0.0,
		"la barre ne touche pas les boutons (%s, %s)" % [barre.get_global_rect(), boutons.get_global_rect()])
	_verifier(_hud.etiquette_mana.text == "Souffle", "la barre bleue montre le souffle")


func _tester_rien_tout_seul() -> void:
	print("\n-- Rien ne part tout seul --")
	await _place_nette()
	var ennemi := _poser(0.0, 1.5)
	await _secondes(2.5)
	_verifier(_pv(ennemi) == ennemi.pv_max, "sans appui, le héros ne frappe jamais")
	Catalogue.systemes_forces["attaque_automatique"] = true
	await _secondes(1.5)
	_verifier(_pv(ennemi) < ennemi.pv_max, "avec « attaque_automatique », l'épée part seule")
	Catalogue.systemes_forces.erase("attaque_automatique")
	for code in [KEY_4, KEY_5, KEY_6]:
		await _taper(code)
	await _secondes(1.0)
	_verifier(get_nodes_in_group("projectiles_joueur").is_empty(), "les touches 4, 5 et 6 ne font rien")


func _tester_l_epee() -> void:
	print("\n-- Épée (1) --")
	await _place_nette()
	var devant := _poser(0.0, 2.0)
	var cote := _poser(50.0, 2.0)
	var dos := _poser(180.0, 2.0)
	var avant := _pv(devant)
	_touche(KEY_1, true)
	_touche(KEY_1, false)
	var delai := 0
	while _pv(devant) == avant and delai < 60:
		await physics_frame
		delai += 1
	_verifier(delai / 60.0 <= 0.32, "le coup porte %.2f s après l'appui" % (delai / 60.0))
	_verifier(avant - _pv(devant) == 25 and _pv(cote) == avant - 25 and _pv(dos) == avant,
		"25 dégâts à tous ceux de l'arc, pas derrière")
	await _taper(KEY_1)
	_verifier(_combat.recharge_restante("coup_rapide") > 0.5 and _pv(devant) == avant - 25,
		"recharge de 1 s (reste %.2f s)" % _combat.recharge_restante("coup_rapide"))
	await _place_nette()
	_touche(KEY_W, true)
	await _images(10)
	var a_droite := _poser(90.0, 2.0)
	var x: float = _joueur.global_position.x
	await _taper(KEY_1)
	await _images(20)
	_verifier(_pv(a_droite) < a_droite.pv_max and absf(_joueur.global_position.x - x) < 0.05,
		"en courant : touche sur le côté sans changer de route")
	await _place_nette()
	await _taper(KEY_1)
	_verifier(_combat.geste.occupe() and _combat.recharge_restante("coup_rapide") > 0.8,
		"dans le vide : le geste et la recharge partent quand même")


func _tester_la_charge() -> void:
	print("\n-- Coup puissant (2) : chargé par l'épée --")
	await _place_nette()
	var a := _poser(-20.0, 1.8)
	var b := _poser(20.0, 1.8)
	for ennemi in [a, b]:
		ennemi.personnage.definir_pv_max(1000)
		ennemi.personnage.definir_pv(1000)
	await _taper(KEY_2)
	await _secondes(0.5)
	_verifier(_pv(a) == 1000, "vide : il ne part pas")
	for i in 4:
		_verifier(_combat._charge == i, "%d coup(s) d'épée : %d cran(s)" % [i, _combat._charge])
		_combat._recharges.clear()
		await _taper(KEY_1)
		await _secondes(0.5)
	_verifier(_combat._charge == 4, "deux ennemis touchés à la fois comptent pour un")
	await _secondes(4.0)
	_verifier(_combat._charge == 4, "la charge ne se perd pas avec le temps")
	var loin := _poser(60.0, 2.6)
	var derriere := _poser(150.0, 2.0)
	for ennemi in [loin, derriere]:
		ennemi.personnage.definir_pv_max(1000)
		ennemi.personnage.definir_pv(1000)
	var avant := _pv(a)
	_joueur.get_node("Knight").rotation.y = CAP
	await _taper(KEY_2)
	await _secondes(0.4)
	var degats: int = Catalogue.obtenir_capacite("coup_puissant")["degats"]
	_verifier(avant - _pv(a) == degats and 1000 - _pv(loin) == degats and _pv(derriere) == 1000,
		"%d dégâts dans un demi-cercle devant, rien derrière" % degats)
	_verifier(_combat._charge == 0, "la charge est dépensée")


func _tester_le_contre() -> void:
	print("\n-- Contre --")
	await _place_nette()
	var ennemi := _poser(0.0, 1.8)
	ennemi.personnage.definir_pv_max(1000)
	ennemi.personnage.definir_pv(1000)
	ennemi._joueur = _joueur
	ennemi._changer_etat(ennemi.Etat.ATTAQUE)
	ennemi._commencer_un_coup()
	_combat._charger(4)
	await _images(1)
	await _taper(KEY_2)
	_combat.recevoir_degats(15, _vers(0.0), ennemi)
	_verifier(_personnage.obtenir_pv() == _personnage.obtenir_pv_max(), "appuyé à temps, son coup ne touche plus")
	await _secondes(0.4)
	var degats: int = Catalogue.obtenir_capacite("coup_puissant")["degats"]
	_verifier(1000 - _pv(ennemi) == degats * 2, "dégâts doublés (%d)" % (1000 - _pv(ennemi)))
	_verifier(ennemi.etat == ennemi.Etat.TOUCHE and ennemi._reaction > 1.0, "étourdi")


func _tester_les_poignards() -> void:
	print("\n-- Poignards (3) --")
	await _place_nette()
	var ennemi := _poser(0.0, 8.0)
	await _taper(KEY_3)
	await _secondes(1.2)
	_verifier(ennemi.pv_max - _pv(ennemi) == 15, "15 dégâts à 8 m, sans mana")
	_verifier(_combat.recharge_restante("lancer_poignards") > 0.0, "recharge en cours")


func _tester_le_bouclier() -> void:
	print("\n-- Coup de bouclier (R bref) --")
	await _place_nette()
	var a := _poser(-15.0, 1.5)
	var b := _poser(15.0, 1.6)
	var c := _poser(0.0, 1.9)
	a._joueur = _joueur
	a._changer_etat(a.Etat.ATTAQUE)
	a._commencer_un_coup()
	a._temps = 0.6
	_verifier(a.va_frapper(), "son coup est au rouge")
	await _taper(KEY_R)
	await _secondes(0.3)
	_verifier(not a.prepare_un_coup() and a.etat == a.Etat.TOUCHE and a._reaction > 0.7,
		"interrompu même au rouge, étourdi")
	_verifier(_pv(a) == a.pv_max - 12 and _pv(b) == b.pv_max - 12 and _pv(c) == c.pv_max,
		"12 dégâts, deux ennemis au plus")
	_verifier(_combat.recharge_restante("coup_bouclier") > 4.0, "recharge de 5 s")


func _tester_le_blocage() -> void:
	print("\n-- Blocage (R maintenu) --")
	await _place_nette()
	_touche(KEY_R, true)
	await _images(2)
	_verifier(_combat.bloque(), "il part tout de suite")
	await _secondes(0.4)
	_verifier([0.0, 55.0, -55.0].all(func(angle): return _recevoir(angle) == 0),
		"rien ne passe dans les 120 degrés devant")
	_verifier(_recevoir(70.0) == 13 and _recevoir(180.0) == 13, "35 % de moins sur les côtés et dans le dos")
	_joueur.cap = CAP + PI
	_verifier(_recevoir(180.0) == 0 and _recevoir(0.0) == 13, "le bouclier suit le cap du héros")
	_joueur.cap = CAP
	var tir: Node3D = load("res://scripts/projectile.gd").new()
	tir.direction = _vers(180.0)
	tir.vitesse = 16.0
	tir.portee = 15.0
	tir.degats = 20
	tir.masque = tir.MASQUE_ENNEMI
	tir.position = _joueur.global_position + Vector3(0.0, 1.0, 4.0)
	_scene.add_child(tir)
	var avant := _personnage.obtenir_pv()
	await _secondes(0.6)
	_verifier(not is_instance_valid(tir) and _personnage.obtenir_pv() == avant, "un carreau s'arrête dessus")
	var ennemi := _poser(0.0, 1.5)
	_touche(KEY_W, true)
	await _images(5)
	var allure := Vector2(_joueur.velocity.x, _joueur.velocity.z).length()
	_verifier(absf(allure - _joueur.vitesse * 0.4) < 0.1 or allure < 0.1, "avance à 40 %% (%.1f m/s)" % allure)
	_touche(KEY_W, false)
	await _secondes(1.0)
	_verifier(_pv(ennemi) == ennemi.pv_max, "aucun coup ne part pendant qu'il bloque")
	_verifier(_combat.souffle == 100.0, "bloquer ne coûte pas de souffle")
	await _taper(KEY_SHIFT)
	_verifier(not _combat.bloque() and _combat._esquive_reste > 0.0, "l'esquive en sort aussitôt")
	await _secondes(0.5)
	_verifier(_combat.bloque(), "il reprend si la touche est toujours tenue")
	_touche(KEY_SPACE, true)
	await _images(3)
	_touche(KEY_SPACE, false)
	_verifier(not _combat.bloque() and not _joueur.is_on_floor(), "le saut en sort aussitôt")
	_touche(KEY_R, false)
	await _secondes(1.2)
	_verifier(_pv(ennemi) == ennemi.pv_max, "relâcher après un long blocage n'est pas un coup de bouclier")

	# Avec une grosse armure, le plafond commun tient toujours.
	_touche(KEY_R, true)
	await _images(3)
	var plafond := float(Catalogue.reglages_butin()["reduction_armure_max"])
	_verifier(_combat.reduction_armure() <= plafond, "armure et blocage : jamais plus de %d %%" % roundi(plafond * 100.0))
	_touche(KEY_R, false)


func _tester_l_esquive() -> void:
	print("\n-- Esquive (Maj) --")
	for cas in [[0, 0.0, "en avant"], [KEY_A, 90.0, "à gauche"], [KEY_D, -90.0, "à droite"], [KEY_S, 180.0, "en arrière"]]:
		await _place_nette()
		_poser(cas[1], 1.5)  # il la traverse
		if cas[0] != 0:
			_touche(cas[0], true)
			await _images(1)
		var depart: Vector3 = _joueur.global_position
		var cap: float = _joueur.cap
		_touche(KEY_SHIFT, true)
		_touche(KEY_SHIFT, false)
		await _images(10)
		var pv := _personnage.obtenir_pv()
		_combat.recevoir_degats(20, _vers(0.0))
		var indemne := _personnage.obtenir_pv() == pv
		if cas[0] != 0:
			_touche(cas[0], false)
		await _images(12)
		var trajet: Vector3 = _joueur.global_position - depart
		_verifier(absf(Vector2(trajet.x, trajet.z).length() - 4.0) < 0.4
			and trajet.normalized().dot(_vers(cas[1])) > 0.95 and indemne and absf(_joueur.cap - cap) < 0.12,
			"%s : %.1f m, invulnérable, à travers un ennemi, garde son cap" % [cas[2], trajet.length()])
	await _place_nette()
	for i in 3:
		await _taper(KEY_SHIFT)
		await _images(21)
	var position_avant := _joueur.global_position
	await _taper(KEY_SHIFT)
	await _images(5)
	_verifier(_joueur.global_position.distance_to(position_avant) < 0.1, "trois de suite, puis à bout de souffle")
	await _secondes(2.8)
	_verifier(_combat.souffle == 100.0, "le souffle remonte")


func _tester_le_saut() -> void:
	print("\n-- Saut de survie (Espace) --")
	await _place_nette()
	for angle in [0.0, 60.0, 120.0, 180.0, 240.0, 300.0]:
		_poser(angle, 0.95)
	_touche(KEY_W, true)
	await _secondes(0.5)
	_verifier(_joueur.global_position.distance_to(LIEU) < 0.6, "encerclé, il ne sort pas en marchant")
	_touche(KEY_SPACE, true)
	await _images(2)
	_touche(KEY_SPACE, false)
	await _secondes(1.2)
	_touche(KEY_W, false)
	_verifier(_joueur.global_position.z - LIEU.z > 2.0, "un saut en sort (%.1f m)" % (_joueur.global_position.z - LIEU.z))
	await _place_nette()
	var ennemi := _poser(0.0, 1.2)
	_joueur.global_position = ennemi.global_position + Vector3(0.1, 2.5, 0.0)
	await _secondes(1.5)
	var ecart := _joueur.global_position - ennemi.global_position
	_verifier(ecart.y < 0.3 and Vector2(ecart.x, ecart.z).length() > 0.65, "retombé sur une tête, il glisse à côté")
	await _place_nette()
	ennemi = _poser(0.0, 1.5)
	ennemi._joueur = _joueur
	ennemi._regarder(_vers(180.0))
	_joueur.global_position.y = ennemi.global_position.y + 1.2
	ennemi._frapper()
	var haut := _personnage.obtenir_pv()
	_verifier(haut == _personnage.obtenir_pv_max(), "assez haut, un coup de mêlée passe dessous")
	_combat.recevoir_degats(20, _vers(0.0))
	_verifier(_personnage.obtenir_pv() < haut, "un tir touche toujours")


func _tester_les_appuis_en_avance() -> void:
	print("\n-- Appuis en avance --")
	await _place_nette()
	_combat._recharges["coup_rapide"] = 0.28
	await _taper(KEY_1)
	await _secondes(0.4)
	_verifier(_combat.recharge_restante("coup_rapide") > 0.7, "1, à 0,28 s de la fin : gardé")
	await _place_nette()
	_combat._recharges["coup_rapide"] = 0.8
	await _taper(KEY_1)
	await _secondes(1.0)
	_verifier(_combat.recharge_restante("coup_rapide") == 0.0, "1, bien trop tôt : refusé")
	await _place_nette()
	await _taper(KEY_SHIFT)
	await _taper(KEY_3)
	await _secondes(0.6)
	_verifier(_combat.recharge_restante("lancer_poignards") > 0.0, "3 pendant une esquive : part après")
	await _place_nette()
	_combat.souffle = 20.0
	_combat._pause_souffle = 0.0
	await _taper(KEY_SHIFT)
	await _secondes(0.35)
	_verifier(_combat._esquive_reste > 0.0 or _combat.souffle < 20.0, "Maj, juste avant d'avoir assez de souffle : gardé")


func _tester_le_coup_annonce() -> void:
	print("\n-- Coup annoncé --")
	await _place_nette()
	var ennemi := _poser(0.0, 1.8)
	_verifier(ennemi.get_node_or_null("BarreVie") == null, "pas de barre de vie")
	ennemi.set_physics_process(true)
	while not ennemi.prepare_un_coup():
		await physics_frame
	var duree := 0
	var rouge := -1
	var pv := _personnage.obtenir_pv()
	while ennemi.prepare_un_coup():
		if rouge < 0 and ennemi.va_frapper():
			rouge = duree
		await physics_frame
		duree += 1
	_verifier(absf(duree / 60.0 - 0.75) < 0.05 and absf(rouge / 60.0 - 0.375) < 0.05,
		"préparation de %.2f s, au rouge après %.2f s" % [duree / 60.0, rouge / 60.0])
	_verifier(pv - _personnage.obtenir_pv() == 15, "15 PV à qui ne bouge pas")
	while not ennemi.va_frapper():
		await physics_frame
	pv = _personnage.obtenir_pv()
	_joueur.global_position += _vers(90.0) * 2.0
	while ennemi.prepare_un_coup():
		await physics_frame
	_verifier(_personnage.obtenir_pv() == pv, "au rouge, un pas de côté suffit")
	while not ennemi.prepare_un_coup():
		await physics_frame
	ennemi.encaisser(5, _vers(0.0))
	_verifier(ennemi.prepare_un_coup(), "l'épée ne l'interrompt pas")
	var tireur := _poser(0.0, 8.0, "squelette_arbaletrier")
	tireur.set_physics_process(true)
	var annonce := 0
	for i in 400:
		await physics_frame
		annonce += 1 if tireur.prepare_un_coup() else 0
		if annonce > 0 and not tireur.prepare_un_coup():
			break
	_verifier(absf(annonce / 60.0 - 0.75) < 0.06, "un tireur annonce aussi son tir (%.2f s)" % (annonce / 60.0))


func _tester_le_groupe() -> void:
	print("\n-- Contre un groupe --")
	await _place_nette()
	var ennemis := []
	for i in 6:
		ennemis.append(_poser(-50.0 + i * 20.0, 5.0 + i * 0.5))
	for ennemi in ennemis:
		ennemi.set_physics_process(true)
	var maximum := 0
	for i in 60 * 6:
		await physics_frame
		_personnage.restaurer_tout()
		maximum = maxi(maximum, ennemis.filter(func(e): return e.prepare_un_coup()).size())
	_verifier(maximum <= 3 and maximum >= 2, "%d préparent un coup à la fois, 3 au plus" % maximum)
	var angles := ennemis.map(func(e): return rad_to_deg(atan2(e.global_position.x - _joueur.global_position.x,
		e.global_position.z - _joueur.global_position.z)))
	angles.sort()
	var trou: float = 360.0 - angles[-1] + angles[0]
	for i in 5:
		trou = maxf(trou, angles[i + 1] - angles[i])
	_verifier(trou < 130.0, "ils l'entourent (plus grand vide : %d degrés)" % trou)
	_verifier(_scene.get_node("MeleeEnnemis").en_combat(), "l'écran sait qu'on se bat")


func _tester_la_mort_d_un_ennemi() -> void:
	print("\n-- Un ennemi s'abîme, puis meurt --")
	await _place_nette()
	var ennemi := _poser(0.0, 2.0)
	ennemi._joueur = _joueur
	ennemi._changer_etat(ennemi.Etat.POURSUITE)
	var casque: Node = ennemi.modele_racine.find_child("*Helmet*", true, false)
	var bras: Node = ennemi.modele_racine.find_child("*ArmLeft*", true, false)
	ennemi.encaisser(25, _vers(0.0) * 3.0)
	_verifier(not casque.visible and bras.visible, "aux deux tiers de sa vie, il perd son casque")
	ennemi.encaisser(25, _vers(0.0) * 3.0)
	_verifier(not bras.visible, "au dernier tiers, il perd un bras")
	var niveau := _personnage.obtenir_niveau()
	EnnemiAnnonce.tirage.seed = 7
	ennemi.encaisser(25, _vers(0.0) * 3.0)
	_verifier(not ennemi.est_vivant() and not ennemi.modele_racine.visible
		and ennemi.get_node_or_null("TasDOs") != null, "il éclate et laisse un tas d'os")
	_verifier(_personnage.obtenir_niveau() > niveau, "l'expérience est donnée")
	_verifier(not ennemi.butin.is_empty(), "le tas garde son butin")
	await _taper(KEY_F)
	_verifier(ennemi.butin.is_empty(), "il se fouille avec F")


func _tester_la_carte_d_essai() -> void:
	print("\n-- La carte d'essai n'a pas bougé --")
	await _ouvrir("res://scenes/essai.tscn")
	_verifier(not _combat is CombatAction and _hud.emplacements_sorts.size() == 6, "l'ancien combat, six cases")
	var attendu := {"coup_rapide": [25, 10, 0.8, 0.6], "coup_puissant": [50, 25, 4.0, 0.8],
		"dash": [null, 15, 3.0, 0.0], "lancer_poignards": [15, 20, 2.0, 0.7],
		"boule_de_feu": [30, 30, 5.0, 0.5], "foudre": [40, 35, 6.0, 0.5]}
	var barre: Array = _personnage.sorts.obtenir_barre()
	_verifier(barre == attendu.keys(), "la même barre : %s" % [barre])
	for id in attendu:
		var c := Catalogue.obtenir_capacite(id)
		var lu := [c.get("degats"), c["cout_mana"], c["delai_recharge"], c["delai_impact"]]
		_verifier(lu == attendu[id], "%s : dégâts, mana, recharge, délai %s" % [id, lu])
	_verifier(Catalogue.obtenir_pnj("squelette_guerrier")["degats"] == 6, "squelettes à 6 dégâts")
	var ennemi: Node = _scene.get_node("Ennemis").get_child(0)
	_verifier(not ennemi is EnnemiAnnonce and ennemi.get_node_or_null("BarreVie") != null,
		"squelettes d'avant, avec leur barre de vie")
	_verifier(_hud.etiquette_mana.text != "Souffle", "la barre bleue montre la mana")
