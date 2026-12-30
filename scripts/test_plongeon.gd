extends SceneTree
## =============================================================================
## test_plongeon.gd — Du vol plané, s'écraser sur l'ennemi, et rebondir
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_plongeon.gd
## Il ouvre la carte de jeu et Jeanzantest (rien ne doit y être), puis la carte
## d'essai : au-dessus d'une plate-forme, avec de vraies touches.

const ARENE := Vector3(-180.0, 60.0, -180.0)
const Chute := preload("res://scripts/degats_de_chute.gd")
const Commandes := preload("res://scripts/commandes_terminal.gd")
const Etourdissement := preload("res://scripts/etourdissement.gd")

var _echecs := 0
var _au_bout := false  # une erreur de script arrête une étape sans compter d'échec
var _scene: Node
var _joueur: CharacterBody3D
var _vol: Node3D
var _combat: Node
var _perso: Personnage
var _plongeon: Node3D
var _reglages: Dictionary
var _carnet: Node
var _chocs: Array = []


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Le plongeon ===")
	for carte in ["jeu", "jeanzantest", "essai"]:
		var chemin: String = load("res://scripts/cartes.gd").CARTES[carte]["scene"]
		change_scene_to_file(chemin)
		while current_scene == null or current_scene.scene_file_path != chemin:
			await process_frame
		await _images(10)
		var la := get_nodes_in_group("plongeon").size() == 1
		_verifier(la == (carte == "essai") and Catalogue.systeme_actif("plongeon") == la
				and ("/plongeon " in " ".join(Commandes.lister())) == la, "carte %s : %s" % [carte, "là" if carte == "essai" else "ni plongeon, ni commande"])
		if carte != "essai":
			await _touche_1_ailleurs()
	_verifier(current_scene.scene_file_path == "res://scenes/essai.tscn", "la suite se joue sur la carte d'essai")
	_prendre_la_scene()
	_ouvrir_le_journal()

	await _au_sol()
	await _rate()
	await _bulle_et_etourdi()
	await _sur_un_ennemi()
	await _plus_haut_plus_fort()
	await _un_colosse()
	await _le_rebond()
	await _trop_tot()
	await _la_mort_en_route()
	await _la_commande()
	_verifier(_au_bout, "le test est allé jusqu'au bout")

	DirAccess.remove_absolute(_carnet._chemin_fichier)
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


# Sur les deux autres cartes, la touche 1 en vol plané ne change rien au vol.
func _touche_1_ailleurs() -> void:
	var joueur: CharacterBody3D = current_scene.get_node("Player")
	var vol: Node3D = joueur.get_node("VolPlane")
	vol.decoller({}, false, "test")
	for i in 240:
		await physics_frame
		if vol.etat == vol.Etat.PLANE:
			break
	await _presser("objet_1")
	await _images(20)
	_verifier(vol.etat == vol.Etat.PLANE and joueur.is_physics_processing(), "  en vol, la touche 1 n'y fait pas plonger")
	vol.arreter("test")


func _au_sol() -> void:
	await _poser(ARENE)
	_verifier(not _plongeon.peut_plonger(), "au sol : pas de plongeon")
	await _en_l_air(ARENE, 4.0)
	_verifier(not _plongeon.peut_plonger(), "trop bas (4 m) : pas de plongeon")
	_vol.arreter("test")


func _rate() -> void:
	await _en_l_air(ARENE, 16.0)
	_regarder_en_bas()
	var pv := _perso.obtenir_pv()
	await _presser("objet_1")
	_verifier(_plongeon.en_cours() and not _vol.actif(), "touche 1 en vol plané : la voile se ferme, il plonge")
	var images := await _jusqu_au_choc()
	_verifier(images > 0 and images < 70, "il touche le sol en %.1f s" % (images / 60.0))
	_verifier(_chocs.size() == 1 and _chocs[0][1].is_empty() and _chocs[0][0] > 0.3, "personne dessous : choc dans le vide")
	_verifier("[plongeon] choc en (" in _journal(), "le journal garde le choc")
	await _images(3)
	var clip := String(_joueur.animation_player.current_animation)
	_verifier(clip == "plongeon/" + _reglages["choc_geste"] and not _joueur.get_node("ArbreAnimation").active, "au choc, un genou à terre (%s)" % clip)
	_verifier("[plongeon] un genou à terre (plongeon/" in _journal(), "le journal garde le genou à terre")
	await _images(15)
	var ici := _joueur.global_position
	Input.action_press("avancer")
	await _images(20)
	_verifier(_joueur.global_position.distance_to(ici) < 0.2 and _plongeon.en_cours(), "raté : il reste planté, sans pouvoir bouger")
	await _images(60)
	Input.action_release("avancer")
	_verifier(not _plongeon.en_cours() and _joueur.global_position.distance_to(ici) > 2.0, "puis il repart")
	_verifier(absf(_joueur.knight.rotation.x) < 0.01 and _joueur.get_node("ArbreAnimation").active, "debout")
	# La règle de la carte, comptée depuis le départ du plongeon (au mètre près).
	var perdu := pv - _perso.obtenir_pv()
	_verifier(perdu >= Chute.degats(14.5, pv) and perdu <= Chute.degats(16.5, pv) and perdu > 0,
			"raté, sa chute le blesse comme toute autre : %d sur %d" % [perdu, pv])
	_verifier("la chute lui coûte %d" % perdu in _journal(), "le journal le dit")


# La règle de la bulle (test_bulle.gd) vaut aussi pour lui : même chute que _rate, sans blessure.
func _bulle_et_etourdi() -> void:
	await _en_l_air(ARENE, 16.0)
	_regarder_en_bas()
	_perso.protege = true
	await _presser("objet_1")
	await _jusqu_au_choc()
	await _finir()
	_verifier(_perso.protege and _chocs.size() == 1 and _perso.obtenir_pv() == _perso.obtenir_pv_max(), "sous la bulle, raté, sa chute ne le blesse pas")
	_perso.protege = false
	await _en_l_air(ARENE, 16.0)
	Etourdissement.appliquer(_joueur, 1.0)
	await _presser("objet_1")
	_verifier(Etourdissement.est_etourdi(_joueur) and not _plongeon.en_cours(), "étourdi en vol, la touche 1 ne le fait pas plonger")
	Etourdissement.lever(_joueur)
	await _presser("objet_1")
	_verifier(_plongeon.en_cours(), "relevé, elle repart")
	Etourdissement.appliquer(_joueur, 3.0)
	await _quand_ca_brille()
	await _presser("sauter")
	await _jusqu_au_choc()
	await _images(12)
	_verifier(Etourdissement.est_etourdi(_joueur) and not _vol.actif(), "étourdi pendant la chute, il ne rebondit pas")
	Etourdissement.lever(_joueur)
	await _finir()


func _sur_un_ennemi() -> void:
	var ennemi := _ennemi(ARENE + Vector3(0.0, 0.1, 14.0))
	await _en_l_air(ARENE + Vector3(0.0, 0.0, -6.0), 20.0)
	_joueur.get_node("Ciblage").choisir(ennemi)
	_regarder_en_bas()
	await _presser("objet_1")
	await _jusqu_au_choc()
	_verifier(_chocs.size() == 1 and _chocs[0][1] == [ennemi], "il fond sur l'ennemi visé, à 20 m de là")
	var perte: float = 1.0 - float(ennemi.personnage.obtenir_pv()) / ennemi.personnage.obtenir_pv_max()
	_verifier(perte > 0.4, "qui perd %d %% de sa vie" % roundi(perte * 100.0))
	await _images(25)
	_verifier(not _plongeon.en_cours(), "réussi, il se relève aussitôt")
	var perdu := _perso.obtenir_pv_max() - _perso.obtenir_pv()
	var entiere := Chute.degats(20.0, _perso.obtenir_pv_max())
	_verifier(perdu > 0 and perdu < entiere * 0.35, "l'ennemi amortit sa chute : %d au lieu de %d" % [perdu, entiere])
	await _images(20)
	_verifier(ennemi.global_position.distance_to(ARENE + Vector3(0.0, 0.0, 14.0)) > 1.5 or not ennemi.est_vivant(), "l'ennemi est repoussé")
	ennemi.queue_free()


func _plus_haut_plus_fort() -> void:
	var forces: Array = []
	_perso.immortel = true  # de si haut, sans rebond, il en mourrait
	for hauteur in [8.0, 18.0, 32.0]:
		await _en_l_air(ARENE, hauteur)
		_regarder_en_bas()
		await _presser("objet_1")
		await _jusqu_au_choc()
		forces.append(_chocs[0][0])
		_perso.restaurer_tout()
		await _finir()
	_perso.immortel = false
	_verifier(forces[0] < forces[1] and forces[1] < forces[2] and forces[2] > 0.9, "de 8, 18 et 32 m : force %s" % [forces.map(func(f: float) -> float: return snappedf(f, 0.01))])


func _un_colosse() -> void:
	var ennemi := _ennemi(ARENE + Vector3(0.0, 0.1, 3.0))
	ennemi.inebranlable = true
	await _en_l_air(ARENE, 32.0)
	_joueur.get_node("Ciblage").choisir(ennemi)
	_regarder_en_bas()
	await _presser("objet_1")
	await _jusqu_au_choc()
	var perte: float = 1.0 - float(ennemi.personnage.obtenir_pv()) / ennemi.personnage.obtenir_pv_max()
	_verifier(perte > 0.03 and perte < 0.2, "un colosse ne perd que %d %%, du plus haut" % roundi(perte * 100.0))
	ennemi.queue_free()
	await _finir()


func _le_rebond() -> void:
	await _en_l_air(ARENE, 28.0)
	_regarder_en_bas()
	await _presser("objet_1")
	var depuis := _joueur.global_position.y
	await _quand_ca_brille()
	await _presser("sauter")
	await _jusqu_au_choc()
	await _images(3)
	_verifier(_vol.actif() and _vol._origine == "rebond", "l'épée brille, il saute : il rebondit")
	var vide := await _sommet()
	_verifier(_vol.etat == _vol.Etat.PLANE and vide > 6.0 and vide < (depuis - ARENE.y) * 0.6, "dans le vide : il remonte de %.0f m, et la voile se rouvre" % vide)
	_verifier(_perso.obtenir_pv() == _perso.obtenir_pv_max(), "et cette chute de 28 m ne lui coûte rien")
	_verifier("rebond n° 1" in _journal(), "le journal compte les rebonds")
	_regarder_en_bas()
	await _presser("objet_1")
	_verifier(_plongeon.en_cours() and _plongeon.rebonds == 1, "et il peut replonger")
	await _jusqu_au_choc()
	await _finir()
	# Sur un ennemi, il rend bien plus.
	var ennemi := _ennemi(ARENE + Vector3(0.0, 0.1, 3.0))
	await _en_l_air(ARENE, 28.0)
	_joueur.get_node("Ciblage").choisir(ennemi)
	_regarder_en_bas()
	await _presser("objet_1")
	await _quand_ca_brille()
	await _presser("sauter")
	await _jusqu_au_choc()
	await _images(3)
	var touche := await _sommet()
	_verifier(touche > vide * 1.5, "sur un ennemi, il remonte de %.0f m" % touche)
	ennemi.queue_free()
	_vol.arreter("test")
	_joueur.global_position = ARENE + Vector3.UP * 0.1


func _trop_tot() -> void:
	_perso.immortel = true
	await _en_l_air(ARENE, 28.0)
	_regarder_en_bas()
	await _presser("objet_1")
	await _images(8)
	await _presser("sauter")
	await _quand_ca_brille()
	await _presser("sauter")
	await _jusqu_au_choc()
	await _images(12)
	_verifier(not _vol.actif() and _plongeon.en_cours(), "marteler la touche ne sert à rien : la première compte seule")
	_verifier(_perso.obtenir_pv() == 1, "et de 28 m, sans rebond, la chute l'aurait tué")
	await _finir()
	_perso.immortel = false


func _la_mort_en_route() -> void:
	await _en_l_air(ARENE, 28.0)
	_regarder_en_bas()
	await _presser("objet_1")
	await _images(16)
	_perso.modifier_pv(-_perso.obtenir_pv_max() * 2)
	await _images(5)
	_verifier(not _plongeon.en_cours() and _plongeon.etat == 0, "mort en route : le plongeon s'arrête")
	for i in 900:  # la carte se recharge après une mort
		await process_frame
		if not is_instance_valid(_scene) and current_scene != null and current_scene.is_node_ready():
			break
	await _images(20)
	_prendre_la_scene()
	_perso.restaurer_tout()
	_verifier(_joueur.is_physics_processing() and _combat.est_vivant(), "et le héros revient, libre de ses gestes")


func _la_commande() -> void:
	await _poser(ARENE)
	var reponse := Commandes.executer("/plongeon")
	_verifier(reponse.begins_with("En haut") and _vol.actif(), "/plongeon : %s" % reponse)
	var haut := await _sommet()
	_verifier(haut > 17.0 and _plongeon.peut_plonger(), "il est à %.0f m, prêt à plonger" % haut)
	var la := Vector2(_joueur.global_position.x - float(_reglages["essai_x"]), _joueur.global_position.z - float(_reglages["essai_z"]))
	_verifier(la.length() < 35.0, "au-dessus de la plaine, à %.0f m du point choisi" % la.length())
	var proche: Node3D
	for ennemi: Node3D in get_nodes_in_group("ennemis"):
		if ennemi.est_vivant() and (proche == null or ennemi.global_position.distance_to(_joueur.global_position) < proche.global_position.distance_to(_joueur.global_position)):
			proche = ennemi
	_joueur.get_node("Ciblage").choisir(proche)
	await _presser("objet_1")
	await _jusqu_au_choc()
	_verifier(_chocs.size() == 1 and not _chocs[0][1].is_empty(), "et le plongeon suivant touche %d ennemi(s) du groupe" % (_chocs[0][1].size() if not _chocs.is_empty() else 0))
	await _finir()
	_au_bout = true


# La carte ouverte, son héros, et un grand sol nu très haut, loin de tout.
func _prendre_la_scene() -> void:
	_scene = current_scene
	_joueur = _scene.get_node("Player")
	_vol = _joueur.get_node("VolPlane")
	_combat = _joueur.get_node("CombatJoueur")
	_perso = root.get_node("Joueur").personnage
	_plongeon = _scene.get_node("Essais/Plongeon")
	_reglages = Catalogue.reglages_plongeon()
	_plongeon.choc.connect(func(_p: Vector3, _n: Vector3, force: float, touches: Array) -> void: _chocs.append([force, touches]))
	_bloc(ARENE + Vector3(0.0, -0.5, 0.0), Vector3(200.0, 1.0, 200.0))


# --- Aides ---------------------------------------------------------------------

# En vol plané, à cette hauteur au-dessus de ce point, le regard droit devant (+Z).
func _en_l_air(point: Vector3, hauteur: float) -> void:
	await _poser(point)
	_vol.decoller({"hauteur_saut": 8.0}, false, "test")
	for i in 240:
		await physics_frame
		if _vol.etat == _vol.Etat.PLANE:
			break
	_joueur.global_position = point + Vector3.UP * hauteur
	_vol._derniere_position = _joueur.global_position
	await physics_frame
	_chocs.clear()


func _regarder_en_bas() -> void:
	_joueur.camera_rig.pitch_pivot.rotation.x = deg_to_rad(-55.0)


func _presser(action: String) -> void:
	var touche := InputEventAction.new()
	touche.action = action
	touche.pressed = true
	Input.parse_input_event(touche)
	await _images(2)
	var lache := touche.duplicate()
	lache.pressed = false
	Input.parse_input_event(lache)
	await physics_frame


func _quand_ca_brille() -> void:
	for i in 200:
		if _plongeon.avant_le_choc() <= float(_reglages["fenetre_avant_s"]) - 0.02 or not _chocs.is_empty():
			return
		await physics_frame


func _jusqu_au_choc() -> int:
	for i in 260:
		if not _chocs.is_empty():
			return i + 3
		await physics_frame
	return -1


# La hauteur montée depuis ici, jusqu'à l'ouverture de la voile.
func _sommet() -> float:
	var depart := _joueur.global_position.y
	for i in 300:
		await physics_frame
		if _vol.etat == _vol.Etat.PLANE:
			break
	return _joueur.global_position.y - depart


func _finir() -> void:
	for i in 200:
		if not _plongeon.en_cours():
			return
		await physics_frame


func _poser(point: Vector3) -> void:
	await _finir()
	_vol.arreter("test")
	_joueur.global_position = point + Vector3.UP * 0.05
	_joueur.velocity = Vector3.ZERO
	_joueur.cap = 0.0
	await _images(10)
	_perso.restaurer_tout()


func _ennemi(point: Vector3) -> Node3D:
	var ennemi: Node3D = load("res://scenes/ennemi.tscn").instantiate()
	ennemi.id_pnj = "squelette_guerrier"
	ennemi.position = point
	_scene.add_child(ennemi)
	ennemi.distance_detection = 0.0
	ennemi.vitesse = 0.0
	return ennemi


func _ouvrir_le_journal() -> void:
	_carnet = load("res://scripts/debug_log.gd").new()
	_carnet.nb_logs_a_conserver = 0  # n'efface aucun ancien fichier
	_carnet.verbosite = "minimal"
	root.add_child(_carnet)
	root.get_node("Debug")._modules["log"] = _carnet


func _journal() -> String:
	return FileAccess.get_file_as_string(_carnet._chemin_fichier)


func _bloc(centre: Vector3, taille: Vector3) -> StaticBody3D:
	var corps := StaticBody3D.new()
	var collision := CollisionShape3D.new()
	var forme := BoxShape3D.new()
	forme.size = taille
	collision.shape = forme
	corps.add_child(collision)
	corps.position = centre
	_scene.add_child(corps)
	return corps


func _images(n: int) -> void:
	for i in n:
		await physics_frame


func _verifier(condition: bool, texte: String) -> void:
	if not condition:
		_echecs += 1
	print(("[OK]    " if condition else "[ECHEC] ") + texte)
