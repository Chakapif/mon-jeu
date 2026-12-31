extends SceneTree
## =============================================================================
## test_vieille_bete.gd — L'éléphant géant : sa route, ses pieds, son dos, ses lances
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_vieille_bete.gd
## Il ouvre la carte de jeu et Jeanzantest (rien ne doit y être), puis la carte
## d'essai. Trois minutes de marche sont suivies pas à pas sur le vrai terrain.

const Commandes := preload("res://scripts/commandes_terminal.gd")
const Arbres := preload("res://scripts/arbres.gd")
const Lance := preload("res://scripts/vieille_bete_lance.gd")
const Butin := preload("res://scripts/butin.gd")
const Corde := preload("res://scripts/vieille_bete_corde.gd")

var _echecs := 0
var _au_bout := false  # une erreur de script arrête une étape sans compter d'échec
var _scene: Node
var _joueur: CharacterBody3D
var _perso: Personnage
var _bete: Node3D
var _reglages: Dictionary
var _carnet: Node
var _pas: Array = []
var _grimpe_s := 0.0  # le temps de la corde, pour la durée du combat


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== La vieille bête ===")
	for carte in ["jeu", "jeanzantest", "essai"]:
		var chemin: String = load("res://scripts/cartes.gd").CARTES[carte]["scene"]
		change_scene_to_file(chemin)
		while current_scene == null or current_scene.scene_file_path != chemin:
			await process_frame
		await _images(10)
		var la := get_nodes_in_group("vieille_bete").size() == 1
		_verifier(la == (carte == "essai") and Catalogue.systeme_actif("vieille_bete") == la
				and ("/bete " in " ".join(Commandes.lister())) == la, "carte %s : %s" % [carte, "là" if la else "ni bête, ni commande"])
	_verifier(current_scene.scene_file_path == "res://scenes/essai.tscn", "la suite se joue sur la carte d'essai")
	_scene = current_scene
	_joueur = _scene.get_node("Player")
	_perso = root.get_node("Joueur").personnage
	_bete = _scene.get_node("Essais/VieilleBete")
	_reglages = Catalogue.reglages_vieille_bete()
	_bete.pas.connect(func(point: Vector3, touches: Array) -> void: _pas.append([point, touches]))
	_ouvrir_le_journal()
	await _images(int(float(_reglages["attente_s"]) * 60.0) + 10)
	_verifier(_bete.mailles.size() == 2 and _bete.mailles.all(func(m: MeshInstance3D) -> bool: return m.material_override != null), "sa peau et ses yeux ont leur matière")
	_verifier(_bete.ombre != null and _bete.ombre.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY, "son ombre simple est là, en ombre seule")
	_verifier(_bete.dos != null and _bete.corde != null, "son corps est là : quatre jambes, un dos, une corde")

	await _ses_pas()
	await _sous_son_pied()
	await _sur_son_dos()
	await _il_obeit()
	await _la_corde()
	await _elle_se_secoue()
	await _arracher()
	await _enfoncer("epee")
	await _enfoncer("arc")
	await _son_tour()
	_verifier(_au_bout, "le test est allé jusqu'au bout")

	DirAccess.remove_absolute(_carnet._chemin_fichier)
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _ses_pas() -> void:
	_pas.clear()
	var depart := _bete.global_position
	await _images(600)
	var fait := _bete.global_position.distance_to(depart)
	_verifier(fait > 0.8 * 10.0 * float(_reglages["vitesse"]), "en dix secondes, il avance de %.0f m" % fait)
	# Quatre pieds par tour de son geste de marche, joué au rythme de sa vitesse.
	var tours := 10.0 * float(_reglages["vitesse"]) / (float(_reglages["foulee_m_s"]) * _bete.echelle
			* _bete._lecteur.get_animation(_reglages["gestes"]["marche"]).length)
	_verifier(_pas.size() >= 0.5 * 4.0 * tours and _pas.size() <= 1.2 * 4.0 * tours, "et pose %d pieds (%.0f attendus)" % [_pas.size(), 4.0 * tours])
	var justes := _pas.all(func(p: Array) -> bool: return absf(p[0].y - _bete.sol(p[0])) < 0.05)
	_verifier(justes, "chacun sur le sol")


func _sous_son_pied() -> void:
	_bete.remettre(Lance.Etat.PLANTEE)
	var ennemi := _ennemi(_bete.global_position + _bete.avant() * 60.0)
	var ecrase := false
	for i in 1500:
		# Il se tient là où le prochain pied avant va tomber.
		var pied: Vector3 = _bete._os("manus_L").origin + _bete.avant() * 1.0
		if ennemi.est_vivant():
			ennemi.global_position = Vector3(pied.x, _bete.sol(pied) + 0.05, pied.z)
		await physics_frame
		if not ennemi.est_vivant():
			ecrase = true
			break
	_verifier(ecrase, "un squelette sous un pied est écrasé")
	_verifier("[bete] pied posé en (" in _journal(), "le journal dit qui")
	ennemi.queue_free()
	# Le héros aussi, et à côté il n'est que poussé.
	_joueur.set_physics_process(false)
	_perso.restaurer_tout()
	var perte := 0.0
	for i in 1500:
		var pied: Vector3 = _bete._os("manus_L").origin + _bete.avant() * 1.0
		_joueur.global_position = Vector3(pied.x, _bete.sol(pied) + 0.05, pied.z)
		await physics_frame
		perte = 1.0 - float(_perso.obtenir_pv()) / _perso.obtenir_pv_max()
		if perte > 0.0:
			break
	_joueur.set_physics_process(true)
	_verifier(perte > 0.15 and perte < 0.26, "le héros aussi : %d %% de sa vie" % roundi(perte * 100.0))
	_perso.restaurer_tout()


func _sur_son_dos() -> void:
	var reponse := Commandes.executer("/bete amie")
	await _images(60)
	_verifier(reponse.begins_with("Apaisée") and _bete.porte(_joueur) and _joueur.is_on_floor(), "/bete amie : debout sur son dos, à %.0f m du sol" % (
			_joueur.global_position.y - _bete.sol(_joueur.global_position)))
	var ici: Vector3 = _bete.to_local(_joueur.global_position)
	await _images(600)
	var la: Vector3 = _bete.to_local(_joueur.global_position)
	_verifier(_bete.porte(_joueur) and ici.distance_to(la) < 1.5, "dix secondes plus tard il y est encore, porté sans glisser (%.1f m)" % ici.distance_to(la))
	_verifier(_perso.obtenir_pv() == _perso.obtenir_pv_max(), "sans se blesser")
	var place: Vector3 = _bete.to_local(_joueur.global_position)
	for saut in 3:
		Input.action_press("sauter")
		await _images(2)
		Input.action_release("sauter")
		await _images(70)
	_verifier(_bete.porte(_joueur) and _bete.to_local(_joueur.global_position).distance_to(place) < 1.5, "trois sauts : il retombe au même endroit")
	_joueur.cap = _bete.cap + PI
	Input.action_press("avancer")
	await _images(60)
	Input.action_release("avancer")
	_verifier(_bete.porte(_joueur) and _bete.to_local(_joueur.global_position).z < ici.z - 6.0, "il y court vers la croupe")


func _il_obeit() -> void:
	_bete.deposer(_joueur)
	await _images(30)
	_verifier(_bete.pilote == _joueur, "sur la nuque, c'est lui qui dirige")
	var avant: float = _bete.cap
	var tenu := 0
	for i in 480:
		_joueur.cap = avant + 0.9
		await physics_frame
		tenu += 1 if _bete.porte(_joueur) else 0
	var tourne := angle_difference(avant, _bete.cap)
	_verifier(tourne > 0.5 and tenu == 480, "il regarde à gauche : elle tourne de %d°, et le porte" % roundi(rad_to_deg(tourne)))
	# Vers le château : il refuse.
	_bete.placer(Vector3(10.0, 0.0, 60.0))
	await _images(5)
	_bete.deposer(_joueur)
	var proche := INF
	for i in 1800:
		_joueur.cap = atan2(90.0 - _bete.global_position.x, -_bete.global_position.z)
		await physics_frame
		proche = minf(proche, Vector2(_bete.global_position.x - 90.0, _bete.global_position.z).length())
	_verifier(proche > float(_reglages["interdits"][0]["rayon"]) - 11.0, "dirigé droit sur le château, il n'y entre pas (%.0f m au plus près)" % proche)
	_bete.placer(Vector3(_reglages["parcours"][0][0], 0.0, _reglages["parcours"][0][1]))


func _la_corde() -> void:
	await _images(5)
	var corde: Node3D = _bete.corde
	var pied: Vector3 = corde.bas()
	_joueur.global_position = Vector3(pied.x, _bete.sol(pied) + 0.1, pied.z) + _bete.global_basis.x.normalized() * 1.2
	_joueur.velocity = Vector3.ZERO
	await _images(3)
	_verifier(pied.y - _bete.sol(pied) < 2.6 and corde.a_portee(), "le bas de la corde est à portée (%.1f m du sol)" % (pied.y - _bete.sol(pied)))
	_verifier(corde.clic_droit(), "clic droit : il grimpe")
	var images := 0
	while corde.grimpeur != null and images < 600:
		await physics_frame
		images += 1
	await _images(40)
	_grimpe_s = images / 60.0
	_verifier(_bete.porte(_joueur) and _joueur.is_on_floor() and _joueur.is_physics_processing(), "%.1f s plus tard, il est sur son dos" % (images / 60.0))
	_verifier("le héros grimpe" in _journal(), "et le journal le dit")
	# Il lâche.
	_joueur.global_position = corde.bas() + _bete.global_basis.x.normalized() + Vector3.DOWN * 0.5
	await _images(2)
	if corde.clic_droit():
		await _images(30)
		Input.action_press("sauter")
		await _images(2)
		Input.action_release("sauter")
	_verifier(corde.grimpeur == null and _joueur.is_physics_processing(), "la touche de saut le fait lâcher")


func _elle_se_secoue() -> void:
	Commandes.executer("/bete neuve")
	_perso.restaurer_tout()
	var reponse := Commandes.executer("/bete")
	await _images(20)
	_verifier(reponse.begins_with("Elle va se secouer") and _bete.porte(_joueur) and _bete.pilote == null, "/bete : sur son dos, et elle n'obéit pas")
	var images := await _attendre(_bete.Humeur.RAIDIE)
	_verifier(images > 180 and images < 420, "%.1f s plus tard, elle s'arrête et frémit" % (images / 60.0))
	images = await _attendre(_bete.Humeur.SECOUE)
	_verifier(images > 50 and images < 90, "%.1f s pour réagir" % (images / 60.0))
	await _images(20)
	var vol: Node3D = _joueur.get_node("VolPlane")
	_verifier(vol.actif() and _perso.obtenir_pv() < _perso.obtenir_pv_max(), "qui ne tient rien est jeté en l'air, et blessé")
	vol.arreter("test")
	# Sous la bulle, elle ne peut rien contre lui.
	_joueur.global_position = _bete.point_du_corps(Vector3(0.0, 5.0, 0.0))
	_joueur.velocity = Vector3.ZERO
	_perso.restaurer_tout()
	# La bulle des styles (pouvoirs.gd) ou celle de l'arbre de talents (sorts_talents.gd) : celle qui est allumée.
	var combat: Node = _joueur.get_node("CombatJoueur")
	var sorts: Node = combat.pouvoirs if combat.pouvoirs != null else combat.sorts_talents
	sorts._bulle = 1.0
	_perso.protege = true
	_bete.jeter(_joueur)
	_verifier(not vol.actif() and _perso.obtenir_pv() == _perso.obtenir_pv_max(), "sous la bulle, il n'est ni jeté, ni blessé")
	_verifier("secousse parée : le héros est protégé" in _journal(), "la secousse parée par la bulle s'écrit au journal")
	sorts._bulle = 0.0
	# Cette fois il tient bon.
	Commandes.executer("/bete")
	await _images(20)
	var lance: Node3D = _bete.lances[0]
	_perso.restaurer_tout()
	_verifier(lance.a_portee() and lance.clic_droit() and lance.tenue_par == _joueur, "clic droit : il tient la lance")
	await _attendre(_bete.Humeur.SECOUE)
	await _attendre(_bete.Humeur.CALME)
	_verifier(lance.tenue_par == _joueur and _perso.obtenir_pv() == _perso.obtenir_pv_max(), "la secousse passe, il est toujours là")
	_verifier("secousse parée : le héros a tenu bon à une lance" in _journal(), "tenir bon s'écrit au journal")
	# Tirer pendant la secousse fait lâcher.
	await _attendre(_bete.Humeur.SECOUE)
	Input.action_press("reculer")
	await _images(3)
	Input.action_release("reculer")
	_verifier(lance.tenue_par == null and vol.actif(), "tirer pendant la secousse : il est jeté")
	vol.arreter("test")
	await _attendre(_bete.Humeur.CALME)


func _arracher() -> void:
	Commandes.executer("/bete neuve")
	for i in 3:
		var lance: Node3D = _bete.lances[i]
		_a_cote_de(lance)
		await _images(3)
		if not lance.clic_droit():
			_verifier(false, "lance %d : hors de portée" % (i + 1))
			continue
		for k in 1500:
			var calme: bool = _bete.humeur == _bete.Humeur.CALME
			if calme != Input.is_action_pressed("reculer"):
				if calme: Input.action_press("reculer")
				else: Input.action_release("reculer")
			await physics_frame
			if lance.etat != Lance.Etat.PLANTEE:
				break
		Input.action_release("reculer")
		_verifier(lance.etat == Lance.Etat.SORTIE and _joueur.is_physics_processing(), "lance %d arrachée" % (i + 1))
	_verifier(_bete.humeur == _bete.Humeur.AMIE, "les trois : elle est apaisée")
	_bete.deposer(_joueur)
	await _images(500)
	_verifier(_bete.porte(_joueur) and _bete.humeur == _bete.Humeur.AMIE and _bete.pilote == _joueur, "elle ne se secoue plus, et obéit")


# Le combat entier, à cette arme : la corde (son temps est mesuré plus haut), puis de lance en
# lance (le pas de l'une à l'autre est compté à la vitesse du héros), jusqu'à sa mort.
func _enfoncer(arme: String) -> void:
	_prendre_l_arme(arme)
	Commandes.executer("/bete neuve")
	_bete.placer(Vector3(-95.0, 0.0, 60.0))
	await _images(5)
	var experience := _perso.obtenir_niveau() * 100000 + _perso.obtenir_experience()
	var debut := Engine.get_physics_frames()
	var marche := 0.0
	var depuis: Vector3 = Corde.ARRIVEE * _bete.echelle
	for i in 3:
		await _attendre(_bete.Humeur.CALME)
		var lance: Node3D = _bete.lances[i]
		marche += depuis.distance_to(lance.position)
		depuis = lance.position
		_a_cote_de(lance)
		await _images(3)
		if not lance.clic_droit():
			_verifier(false, "lance %d : hors de portée" % (i + 1))
			continue
		var secousses := 0
		var avant: int = _bete.humeur
		for k in 1800:
			if _bete.humeur == _bete.Humeur.CALME and _bete._avant_secousse > 1.0:
				lance.clic_droit()
			await physics_frame
			if _bete.humeur == _bete.Humeur.SECOUE and avant != _bete.humeur:
				secousses += 1
			avant = _bete.humeur
			if lance.etat != Lance.Etat.PLANTEE:
				break
		_verifier(lance.etat == Lance.Etat.ENFONCEE and secousses >= 2, "lance %d enfoncée, malgré %d secousses" % [i + 1, secousses])
		if i == 0:
			await _la_fuite(lance)
		lance.lacher()  # il s'y tenait encore
	_verifier(_bete.humeur == _bete.Humeur.MORTE, "les trois : elle meurt")
	var lances_s := (Engine.get_physics_frames() - debut) / 60.0
	var marche_s := marche / maxf(_joueur.vitesse, 1.0)
	print("DUREE PILOTE %s : corde %.0f s + lances %.0f s + marche sur son dos %.0f s (%.0f m) = %.0f s" % [
			arme, _grimpe_s, lances_s, marche_s, marche, _grimpe_s + lances_s + marche_s])
	_verifier(_perso.obtenir_niveau() * 100000 + _perso.obtenir_experience() > experience, "et rapporte de l'expérience")
	var ou := _bete.global_position
	await _images(300)
	_verifier(_bete.global_position.distance_to(ou) < 0.1 and not _bete.lances[0].a_portee(), "elle ne bouge plus")
	_verifier(absf(rad_to_deg(_bete._chute.rotation.z) + _bete.COUCHEE_DEG) < 1.0, "elle est couchée sur le flanc (%.0f°)" % rad_to_deg(-_bete._chute.rotation.z))
	_verifier("lance enfoncée : 3" in _journal() and "elle est morte" in _journal(), "le journal garde tout")
	_perso.restaurer_tout()  # sa chute l'a blessé, et elle se relève tout près
	_perso.immortel = true  # sa mort rechargerait la carte pendant les six minutes du tour
	Commandes.executer("/bete neuve")
	await _images(60)
	_verifier(_bete.humeur == _bete.Humeur.CALME and _bete._allure > 1.0, "/bete neuve : elle repart")


func _prendre_l_arme(id: String) -> void:
	var joueur := root.get_node("Joueur")
	var objet: String = Butin.cle(id)  # enfoncer une lance ne dépend pas des dégâts de l'arme
	joueur.inventaire.ajouter(objet, 1)
	_verifier(joueur.equiper("arme", objet), "à l'%s" % ("épée" if id == "epee" else id))


func _la_fuite(lance: Node3D) -> void:
	_verifier(_bete.humeur == _bete.Humeur.FUIT and lance.tenue_par == _joueur, "elle s'enfuit, le héros accroché à la lance")
	var depart := _bete.global_position
	await _images(300)
	_verifier(_bete.global_position.distance_to(depart) > 25.0 and _bete.porte(_joueur), "en 5 s, %.0f m, et il est toujours dessus" % _bete.global_position.distance_to(depart))
	lance.lacher()
	await _attendre(_bete.Humeur.CALME)


func _a_cote_de(lance: Node3D) -> void:
	_joueur.get_node("VolPlane").arreter("test")
	_joueur.global_position = lance.global_transform * Vector3(0.0, 0.6, -1.0)
	_joueur.velocity = Vector3.ZERO
	_perso.restaurer_tout()


# Nombre d'images avant cette humeur.
func _attendre(humeur: int) -> int:
	for i in 1800:
		if _bete.humeur == humeur:
			return i
		await physics_frame
	return -1


# Un tour entier : jamais dans l'eau, jamais coincé, et la nature en garde la trace.
func _son_tour() -> void:
	_joueur.get_node("VolPlane").arreter("test")
	_joueur.global_position = Vector3(0.0, 1.0, 0.0)
	_bete.placer(Vector3(_reglages["parcours"][0][0], 0.0, _reglages["parcours"][0][1]))
	_bete._etape = 0
	var debout: Array = _scene.find_children("Tree*", "StaticBody3D", true, false).filter(
		func(a: Node) -> bool: return Arbres.est_un_arbre(a) and Arbres.est_debout(a))
	var etapes := {}
	var plus_bas := INF
	var immobile := 0
	_pas.clear()
	var avant := _bete.global_position
	var trace := PackedVector2Array()
	var de_loin := 0
	var pas_de_loin := 0
	for seconde in 60 * 6:
		var pas_avant := _pas.size()
		await _images(60)
		if _bete.loin:
			de_loin += 1
			pas_de_loin += _pas.size() - pas_avant
		etapes[_bete._etape] = true
		plus_bas = minf(plus_bas, _bete.sol(_bete.global_position))
		if _bete.global_position.distance_to(avant) < 1.0:
			immobile += 1
		avant = _bete.global_position
		if seconde % 10 == 0:
			trace.append(Vector2(avant.x, avant.z).snappedf(1.0))
	print("sa route : ", trace)
	_verifier(etapes.size() >= _reglages["parcours"].size() - 1, "en six minutes, il passe par %d étapes sur %d" % [etapes.size(), _reglages["parcours"].size()])
	_verifier(plus_bas > float(_reglages["niveau_eau"]) - 0.3 and immobile == 0, "jamais dans l'eau (%.1f m au plus bas), jamais arrêté" % plus_bas)
	var victimes := 0
	for p: Array in _pas:
		victimes += p[1].size()
	_verifier(victimes <= 1, "seul, il contourne les ennemis (%d écrasé)" % victimes)
	_verifier(de_loin < 20 or pas_de_loin > de_loin / 3, "loin du héros (%d s), ses pieds se posent encore (%d)" % [de_loin, pas_de_loin])
	var couches := debout.filter(func(a: Node) -> bool: return not Arbres.est_debout(a)).size()
	print("arbres couchés : %d sur %d" % [couches, debout.size()])
	_au_bout = true


# --- Aides ---------------------------------------------------------------------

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


func _images(n: int) -> void:
	for i in n:
		await physics_frame


func _verifier(condition: bool, texte: String) -> void:
	if not condition:
		_echecs += 1
	print(("[OK]    " if condition else "[ECHEC] ") + texte)
