extends SceneTree
## =============================================================================
## test_rochers_roulants.gd — Le rocher qu'on pousse : coup, pente, dégâts, retour
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_rochers_roulants.gd
## Il ouvre la carte de jeu et Jeanzantest (rien ne doit y être), puis la carte
## d'essai : sur une plate-forme en l'air, puis sur les vraies collines.

const ARENE := Vector3(-180.0, 60.0, -180.0)
const Arbres := preload("res://scripts/arbres.gd")
const Commandes := preload("res://scripts/commandes_terminal.gd")
const ToucheFouiller := preload("res://scripts/touche_fouiller.gd")

var _echecs := 0
var _au_bout := false  # une erreur de script arrête une étape sans compter d'échec
var _scene: Node
var _joueur: CharacterBody3D
var _perso: Personnage
var _rochers: Node3D  # le nœud qui les pose
var _reglages: Dictionary
var _carnet: Node


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Le rocher qui roule ===")
	for carte in ["jeu", "jeanzantest", "essai"]:
		var chemin: String = load("res://scripts/cartes.gd").CARTES[carte]["scene"]
		change_scene_to_file(chemin)
		while current_scene == null or current_scene.scene_file_path != chemin:
			await process_frame
		await _images(10)
		var la := get_nodes_in_group("rochers_roulants").size()
		if carte == "essai":
			_verifier(la == Catalogue.reglages_rochers_roulants()["places"].size() and Catalogue.systeme_actif("rochers_roulants"),
					"carte essai : %d rochers en haut des collines" % la)
		else:
			_verifier(la == 0 and not Catalogue.systeme_actif("rochers_roulants")
					and not "/rocher " in " ".join(Commandes.lister()), "carte %s : ni rocher, ni commande" % carte)
	_verifier(current_scene.scene_file_path == "res://scenes/essai.tscn", "la suite se joue sur la carte d'essai")
	_scene = current_scene
	_joueur = _scene.get_node("Player")
	_perso = root.get_node("Joueur").personnage
	_rochers = _scene.get_node("Essais/RochersRoulants")
	_reglages = Catalogue.reglages_rochers_roulants()
	_bloc(ARENE + Vector3(0.0, -0.5, 0.0), Vector3(160.0, 1.0, 160.0))
	_ouvrir_le_journal()

	await _au_repos()
	await _le_coup()
	await _avec_de_l_elan()
	await _un_ennemi()
	await _un_colosse()
	await _le_heros()
	await _contre_un_mur()
	await _un_autre_rocher()
	await _un_arbre()
	await _la_colline()
	await _le_retour()
	_verifier(_au_bout, "le test est allé jusqu'au bout")

	DirAccess.remove_absolute(_carnet._chemin_fichier)
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _au_repos() -> void:
	var rocher := _rocher(Vector3.ZERO)
	await _poser(Vector3(-10.0, 0.0, 0.0))
	_verifier(rocher.is_in_group(ToucheFouiller.GROUPE) and not rocher.a_portee() and not rocher.clic_droit(),
			"de loin, le clic droit ne fait rien")
	await _poser(Vector3(-3.0, 0.0, 0.0))
	await _images(3)
	_verifier(rocher.a_portee() and rocher.get_node("Invite").visible, "à côté : à portée, et c'est écrit")
	_joueur.cap = PI / 2.0
	Input.action_press("avancer")
	await _images(40)
	Input.action_release("avancer")
	_verifier(not rocher.roule and rocher.a_sa_place() and _joueur.global_position.x - ARENE.x < -1.2,
			"posé, il arrête le héros et ne bouge pas (%.1f m)" % (ARENE.x - _joueur.global_position.x))
	rocher.free()


func _le_coup() -> void:
	var rocher := _rocher(Vector3.ZERO)
	await _poser(Vector3(-2.6, 0.0, 0.0))
	_verifier(rocher.clic_droit() and not rocher.roule, "un clic droit : le héros lève son arme")
	_verifier(not rocher.clic_droit(), "un second clic pendant le geste ne compte pas")
	await _images(ceili(float(_reglages["delai_coup_s"]) * 60.0) + 3)
	var v: Vector3 = rocher.linear_velocity
	_verifier(rocher.roule and v.x > 8.0 and absf(v.z) < 0.5, "puis il part à l'opposé du héros, à %.0f m/s" % v.x)
	_verifier("[rocher] frappé en (" in _journal(), "le journal garde le coup")
	await _jusqu_a_l_arret(rocher)
	var loin: float = rocher.global_position.x - ARENE.x
	_verifier(loin > 15.0 and loin < 70.0 and rocher.bilan["secondes"] < 20.0,
			"sur du plat, il s'arrête après %.0f m et %.0f s" % [loin, rocher.bilan["secondes"]])
	_verifier("[rocher] arrêté en (" in _journal(), "et le journal garde sa course")
	_verifier(_perso.obtenir_pv() == _perso.obtenir_pv_max(), "le héros qui pousse n'est pas blessé")
	rocher.free()


func _avec_de_l_elan() -> void:
	var rocher := _rocher(Vector3.ZERO)
	await _poser(Vector3(-12.0, 0.0, 0.0))
	_joueur.cap = PI / 2.0
	Input.action_press("avancer")
	for i in 120:
		await physics_frame
		if rocher.a_portee():
			break
	rocher.clic_droit()
	await _images(ceili(float(_reglages["delai_coup_s"]) * 60.0) + 3)
	Input.action_release("avancer")
	_verifier(rocher.linear_velocity.x > float(_reglages["vitesse_du_coup"]) + 2.0,
			"en arrivant à la course, il part plus vite (%.0f m/s)" % rocher.linear_velocity.x)
	rocher.free()


func _un_ennemi() -> void:
	var rocher := _rocher(Vector3.ZERO)
	var ennemi := _ennemi(Vector3(8.0, 0.1, 0.4))
	await _poser(Vector3(-30.0, 0.0, 30.0))
	rocher.lancer(Vector3.RIGHT, 16.0)
	var touches: Array = []
	rocher.ecrase.connect(func(c: Node3D) -> void: touches.append(c))
	await _images(60)
	_verifier(touches == [ennemi] and not ennemi.est_vivant(), "un squelette sur son chemin est écrasé, une seule fois")
	_verifier(rocher.linear_velocity.x > 8.0, "et le rocher continue (%.0f m/s)" % rocher.linear_velocity.x)
	ennemi.queue_free()
	rocher.free()
	# Lent, il ne fait que gêner.
	rocher = _rocher(Vector3.ZERO)
	ennemi = _ennemi(Vector3(3.0, 0.1, 0.0))
	await _images(5)
	rocher.lancer(Vector3.RIGHT, 3.0)
	await _images(60)
	_verifier(ennemi.est_vivant() and ennemi.personnage.obtenir_pv() == ennemi.personnage.obtenir_pv_max(), "trop lent, il ne blesse pas")
	ennemi.queue_free()
	rocher.free()


func _un_colosse() -> void:
	var rocher := _rocher(Vector3.ZERO)
	var ennemi := _ennemi(Vector3(8.0, 0.1, 0.0))
	ennemi.inebranlable = true
	await _images(5)
	rocher.lancer(Vector3.RIGHT, 16.0)
	await _images(60)
	var reste: float = float(ennemi.personnage.obtenir_pv()) / ennemi.personnage.obtenir_pv_max()
	_verifier(reste > 0.9 and reste < 1.0 and rocher.linear_velocity.x < 0.0,
			"un colosse perd %d %% et le renvoie (%.0f m/s)" % [roundi((1.0 - reste) * 100.0), rocher.linear_velocity.x])
	ennemi.queue_free()
	rocher.free()


func _le_heros() -> void:
	var rocher := _rocher(Vector3.ZERO)
	await _poser(Vector3(9.0, 0.0, 0.3))
	rocher.lancer(Vector3.RIGHT, 15.0)
	await _images(70)
	var perte: float = 1.0 - float(_perso.obtenir_pv()) / _perso.obtenir_pv_max()
	_verifier(perte > 0.15 and perte < 0.26 and rocher.bilan["heros"] == 1, "le héros devant : écrasé, %d %% de sa vie" % roundi(perte * 100.0))
	_verifier(rocher.linear_velocity.x > 8.0 and absf(_joueur.global_position.z - ARENE.z) > 2.0, "jeté de côté, et le rocher continue (%.0f m/s)" % rocher.linear_velocity.x)
	_verifier(_joueur.global_position.y > ARENE.y - 0.5, "et le héros n'est pas enfoncé dans le sol")
	rocher.free()
	rocher = _rocher(Vector3.ZERO)
	await _poser(Vector3(9.0, 0.0, 2.8))
	rocher.lancer(Vector3.RIGHT, 15.0)
	await _images(70)
	_verifier(_perso.obtenir_pv() == _perso.obtenir_pv_max(), "un pas de côté suffit")
	rocher.free()


func _contre_un_mur() -> void:
	var mur := _bloc(ARENE + Vector3(12.0, 3.0, 0.0), Vector3(1.0, 6.0, 20.0))
	var rocher := _rocher(Vector3.ZERO)
	await _poser(Vector3(-30.0, 0.0, 30.0))
	var chocs: Array = []
	rocher.cogne.connect(func(force: float) -> void: chocs.append(force))
	rocher.lancer(Vector3.RIGHT, 16.0)
	await _images(90)
	_verifier(rocher.global_position.x < ARENE.x + 10.5 and not chocs.is_empty(), "un mur l'arrête, avec un choc")
	rocher.free()
	mur.free()


func _un_autre_rocher() -> void:
	var rocher := _rocher(Vector3.ZERO)
	var autre := _rocher(Vector3(10.0, 0.0, 0.0))
	await _images(3)
	rocher.lancer(Vector3.RIGHT, 14.0)
	await _images(90)
	_verifier(autre.roule and autre.global_position.x > ARENE.x + 14.0, "il en met un autre en route")
	rocher.free()
	autre.free()


func _un_arbre() -> void:
	var arbre: StaticBody3D
	for corps: Node in _scene.find_children("Tree*", "StaticBody3D", true, false):
		if Arbres.est_un_arbre(corps) and Arbres.est_debout(corps) and absf(corps.global_position.y) < 0.6 \
				and corps.global_position.length() > 60.0:
			arbre = corps
			break
	var sol := arbre.global_position
	var rocher: Node3D = _rochers._creer(sol + Vector3(-6.0, 0.3, 0.0))
	_rochers.rochers.erase(rocher)
	await _poser(Vector3.ZERO)
	var sac: Inventaire = root.get_node("Joueur").inventaire
	var bois := sac.compter("buche")
	rocher.lancer(Vector3.RIGHT, 15.0)
	await _images(90)
	_verifier(not Arbres.est_debout(arbre) and rocher.bilan["arbres"] >= 1, "un arbre sur son chemin se couche")
	_verifier(rocher.global_position.x > sol.x + 1.0, "et le rocher passe")
	await _images(180)
	_verifier(sac.compter("buche") == bois, "sans donner de bois")
	await _jusqu_a_l_arret(rocher)
	rocher.free()


func _la_colline() -> void:
	_perso.immortel = true  # les squelettes d'en bas viennent le frapper pendant qu'il regarde
	var reponse := Commandes.executer("/rocher")
	await _images(20)
	var rocher: Node3D = _rochers.rochers[0]
	_verifier(reponse.begins_with("Un rocher") and rocher.a_sa_place() and _joueur.global_position.distance_to(rocher.global_position) < 8.0,
			"/rocher t'emmène derrière le premier (%.1f m)" % _joueur.global_position.distance_to(rocher.global_position))
	var depart: Vector3 = rocher.global_position
	Input.action_press("avancer")
	for i in 90:
		await physics_frame
		if rocher.a_portee():
			break
	_verifier(rocher.clic_droit(), "tout droit, on arrive dessus")
	await _images(20)
	Input.action_release("avancer")
	await _jusqu_a_l_arret(rocher)
	var bilan: Dictionary = rocher.bilan
	_verifier(depart.y - rocher.global_position.y > 2.0 and bilan["vite"] > 12.0 and bilan["metres"] > 40.0,
			"il dévale %.0f m, jusqu'à %.0f m/s, et finit %.0f m plus bas" % [bilan["metres"], bilan["vite"], depart.y - rocher.global_position.y])
	_verifier(bilan["ennemis"] >= 2, "et trouve %d ennemi(s) en bas" % bilan["ennemis"])
	reponse = Commandes.executer("/rocher ici")
	await _images(5)
	_verifier(reponse.begins_with("Un rocher est posé") and _rochers.rochers[-1].global_position.distance_to(_joueur.global_position) < 6.0,
			"/rocher ici en pose un devant")


func _le_retour() -> void:
	var rocher: Node3D = _rochers.rochers[0]
	_verifier(not rocher.a_sa_place(), "arrêté en bas, il y reste")
	_joueur.global_position = rocher.global_position + Vector3(4.0, 0.5, 0.0)
	rocher._immobile = float(_reglages["retour_s"]) + 1.0
	await _images(70)
	_verifier(not rocher.a_sa_place(), "tant que le héros est à côté, il ne disparaît pas sous ses yeux")
	await _poser(Vector3(60.0, 0.0, 60.0))
	await _images(70)
	_verifier(rocher.a_sa_place(), "loin de lui, il retrouve le haut de la colline")
	_perso.immortel = false
	_au_bout = true


# --- Aides ---------------------------------------------------------------------

func _rocher(ecart: Vector3) -> Node3D:
	var rocher: Node3D = _rochers._creer(ARENE + ecart)
	_rochers.rochers.erase(rocher)
	return rocher


func _ennemi(ecart: Vector3) -> Node3D:
	var ennemi: Node3D = load("res://scenes/ennemi.tscn").instantiate()
	ennemi.id_pnj = "squelette_guerrier"
	ennemi.position = ARENE + ecart
	_scene.add_child(ennemi)
	ennemi.distance_detection = 0.0
	ennemi.vitesse = 0.0
	return ennemi


func _poser(ecart: Vector3) -> void:
	_joueur.global_position = ARENE + ecart + Vector3.UP * 0.05
	_joueur.velocity = Vector3.ZERO
	await _images(10)
	_perso.restaurer_tout()


func _jusqu_a_l_arret(rocher: Node3D) -> void:
	for i in 60 * 45:
		if not rocher.roule:
			return
		await physics_frame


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
