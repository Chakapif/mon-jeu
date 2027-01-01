extends SceneTree
## =============================================================================
## test_lit_de_repos.gd — Dormir rend la vie, un coup réveille, un ennemi l'interdit
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_lit_de_repos.gd
## Carte d'essai. S'il y a une maison posée (maquette.gd), son lit est essayé aussi.

const Cartes := preload("res://scripts/cartes.gd")
const Lit := preload("res://scripts/lit_de_maison.gd")
const FICHIER := "user://test_lit_de_repos.json"
const ENNEMI := "res://scenes/ennemi.tscn"
const PLACE := Vector2(40.0, 140.0)

var _nb := 0
var _echecs := 0
var _auto: Node
var _perso: Personnage
var _lignes: Array[String] = []


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	_nb += 1
	print("[OK]    " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _images(n: int) -> void:
	for i in n:
		await physics_frame


func _secondes(s: float) -> void:
	await _images(roundi(s * Engine.physics_ticks_per_second))


func _heros() -> CharacterBody3D:
	return get_first_node_in_group("joueur")


func _nettoyer() -> void:
	for fichier in DirAccess.get_files_at("user://"):
		if fichier.begins_with("test_lit_de_repos"):
			DirAccess.remove_absolute("user://" + fichier)


func _ouvrir() -> void:
	change_scene_to_file(Cartes.ACCUEIL)
	await _images(10)
	_auto.demarrer()
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	await _images(60)
	current_scene.get_node("BulleEnnemis").process_mode = Node.PROCESS_MODE_DISABLED
	for ennemi in get_nodes_in_group("ennemis"):
		ennemi.queue_free()
	await _images(3)


func _lancer() -> void:
	_auto = root.get_node("Sauvegarde")
	_perso = root.get_node("Joueur").personnage
	_nettoyer()
	_auto.chemin = FICHIER
	root.get_node("Debug").ligne_notee.connect(func(ligne: String) -> void: _lignes.append(ligne))
	_tester_les_cartes()
	Catalogue.choisir_reglages(Cartes.CARTES["essai"]["reglages"])
	await _ouvrir()
	_perso.definir_niveau(20)
	_perso.restaurer_tout()
	var lit := _poser_un_lit()
	await _images(3)
	await _tester_refus(lit)
	await _tester_repos(lit)
	await _tester_reveils(lit)
	await _tester_un_ennemi(lit)
	await _tester_la_mort(lit)
	await _tester_la_maison_posee()
	_auto.actif = false
	_nettoyer()
	print("\nBilan : %d / %d tests réussis" % [_nb - _echecs, _nb])
	quit(1 if _echecs > 0 else 0)


func _tester_les_cartes() -> void:
	for carte: String in Cartes.CARTES:
		var reglages: String = Cartes.CARTES[carte]["reglages"]
		Catalogue.choisir_reglages(reglages)
		var allume := reglages == "essai" or reglages.begins_with("essai+mondes/")  # le grand siège prend ceux de la carte d'essai
		_verifier(Catalogue.systeme_actif(Lit.SYSTEME) == allume, "%s : %s" % [carte, "allumé" if allume else "éteint"])


func _poser_un_lit() -> Node3D:
	var touche := _heros().get_world_3d().direct_space_state.intersect_ray(
		PhysicsRayQueryParameters3D.create(Vector3(PLACE.x, 200.0, PLACE.y), Vector3(PLACE.x, -30.0, PLACE.y), 1))
	var lit: Node3D = load("res://scenes/lit_de_maison.tscn").instantiate()
	lit.position = touche["position"]
	current_scene.add_child(lit)
	return lit


func _aller_au_lit(lit: Node3D) -> void:
	_heros().global_position = lit.lever() + Vector3.UP * 0.1
	_heros().velocity = Vector3.ZERO
	await _images(20)


func _journal(texte: String) -> bool:
	return _lignes.any(func(l: String) -> bool: return l.contains("[lit] ") and l.contains(texte))


# Assez loin du dernier coup pour dormir, la vie et la mana basses.
func _fatiguer(lit: Node3D) -> void:
	_perso.definir_mana(0)
	_perso.definir_pv(maxi(_perso.obtenir_pv_max() / 10, 1))
	await _aller_au_lit(lit)
	await _secondes(10.3)
	_perso.definir_mana(0)
	current_scene.get_node("Player/Regeneration")._temps_calme = 100.0


func _tester_refus(lit: Node3D) -> void:
	print("\n-- Juste après un coup --")
	await _aller_au_lit(lit)
	_perso.definir_pv(_perso.obtenir_pv() - 5)  # la carte vient de s'ouvrir : un coup ordinaire ne compterait pas
	_verifier(lit.a_portee() and lit.clic_droit(), "le clic est pris")
	await _images(3)
	_verifier(lit.etat == Lit.Etat.LIBRE and _heros().is_physics_processing(), "frappé à l'instant : il reste debout")
	_verifier(_journal("refusé : trop tôt pour dormir"), "le journal dit pourquoi")


func _tester_repos(lit: Node3D) -> void:
	print("\n-- Un repos complet --")
	await _fatiguer(lit)
	var pv := _perso.obtenir_pv()
	var ici := _heros().global_position
	var pose := _heros().knight.transform as Transform3D
	lit.clic_droit()
	await _images(3)
	_verifier(lit.etat == Lit.Etat.REPOS and not _heros().is_physics_processing(), "il s'allonge")
	var lecteur: AnimationPlayer = _heros().get_node("AnimationPlayer")
	_verifier(lecteur.current_animation == "lit/Lie_Down", "avec un vrai geste (%s)" % lecteur.current_animation)
	_verifier(not _heros().get_node("ArbreAnimation").active, "rien ne cache ce geste")
	await _secondes(2.3)
	var part := float(_perso.obtenir_pv() - pv) / _perso.obtenir_pv_max()
	_verifier(part > 0.38 and part < 0.45, "après 2 secondes, deux parts sur cinq (%.2f)" % part)
	_verifier(lecteur.current_animation == "lit/Lie_Idle", "il est allongé")
	_verifier(lit._couverture.get("blend_shapes/dormeur") > 0.95, "la couverture se soulève au-dessus de lui")
	var flanc: float = lit._bosse(Vector3(0.05, 0.0, 0.0), lit.reglages["dormeur"])
	_verifier(flanc > 0.35 and lit._bosse(Vector3(-0.62, 0.0, 0.0), lit.reglages["dormeur"]) == 0.0, "à sa taille au milieu (%.2f m), à plat au bord" % flanc)
	_dire_la_pose(lit)
	await _secondes(3.0)
	_verifier(_perso.obtenir_pv() == _perso.obtenir_pv_max() and _perso.obtenir_mana() == _perso.obtenir_mana_max(), "après 5 secondes, vie et mana pleines")
	await _secondes(3.0)
	_verifier(lit.etat == Lit.Etat.LIBRE and _heros().is_physics_processing(), "il se relève tout seul")
	_verifier(_heros().global_position.distance_to(ici) < 0.2 and _heros().knight.transform.origin.distance_to(pose.origin) < 0.02, "là où il était")
	_verifier(lit._couverture.get("blend_shapes/dormeur") < 0.05, "la couverture est retombée")
	_verifier(_journal("s'allonge en") and _journal("relevé, reposé"), "le journal le raconte")
	await _tester_la_marche("reposé, il repart en marchant")


# Un meuble ou un mur peut fermer un côté : il doit pouvoir partir par un autre.
func _tester_la_marche(texte: String) -> void:
	var loin := 0.0
	for touche: String in ["avancer", "reculer", "pas_gauche", "pas_droite"]:
		var ici := _heros().global_position
		Input.action_press(touche)
		await _images(20)
		Input.action_release(touche)
		loin = maxf(loin, _heros().global_position.distance_to(ici))
		await _images(10)
	_verifier(loin > 0.8 and _heros().is_on_floor(), "%s (%.1f m)" % [texte, loin])


# Où sont la tête, le bassin et les pieds, dans le repère du lit : pour régler la pose.
func _dire_la_pose(lit: Node3D) -> void:
	var squelette: Skeleton3D = _heros().knight.find_children("*", "Skeleton3D", true, false)[0]
	for os: String in ["head", "hips", "foot.l", "hand.r"]:
		var i := squelette.find_bone(os)
		if i >= 0:
			print("POSE    %s %s" % [os, lit.to_local(squelette.global_transform * squelette.get_bone_global_pose(i).origin).snappedf(0.01)])
	var tete := lit.to_local(squelette.global_transform * squelette.get_bone_global_pose(squelette.find_bone("head")).origin) - Lit.PLACE as Vector3
	_verifier(absf(tete.x) < 0.35 and tete.z < -0.3 and tete.z > -1.0 and tete.y > 0.4 and tete.y < 1.0, "la tête est sur l'oreiller (%s)" % tete.snappedf(0.01))


func _tester_reveils(lit: Node3D) -> void:
	print("\n-- Ce qui le réveille --")
	await _fatiguer(lit)
	lit.clic_droit()
	await _secondes(1.4)
	_perso.modifier_pv(-3)
	await _images(3)
	_verifier(lit.etat == Lit.Etat.LIBRE and _heros().is_physics_processing() and _perso.obtenir_pv() < _perso.obtenir_pv_max() / 2, "un coup : debout aussitôt, le reste de la vie n'est pas rendu")
	_verifier(_journal("relevé, un coup"), "le journal le dit")
	await _fatiguer(lit)
	lit.clic_droit()
	await _secondes(1.0)
	Input.action_press("avancer")
	await _images(4)
	Input.action_release("avancer")
	_verifier(lit.etat == Lit.Etat.LIBRE and _journal("relevé, par le joueur"), "une touche de déplacement : debout aussitôt")
	await _images(30)
	_verifier(_heros().get_node("ArbreAnimation").active, "ses gestes ordinaires reviennent")


func _tester_un_ennemi(lit: Node3D) -> void:
	print("\n-- Un ennemi tout près --")
	await _fatiguer(lit)
	var squelette: Node3D = load(ENNEMI).instantiate()
	squelette.id_pnj = "squelette_guerrier"
	squelette.position = lit.global_position + Vector3(6.0, 0.3, 0.0)
	current_scene.add_child(squelette)
	squelette.process_mode = Node.PROCESS_MODE_DISABLED
	await _images(40)
	lit.clic_droit()
	await _images(3)
	_verifier(lit.etat == Lit.Etat.LIBRE and _journal("refusé : un ennemi est trop près"), "à 6 m : refusé")
	squelette.free()
	await _secondes(2.0)
	lit.clic_droit()
	await _images(3)
	_verifier(lit.etat == Lit.Etat.LIBRE, "parti depuis 2 secondes : encore refusé")
	await _secondes(8.6)
	lit.clic_droit()
	await _images(3)
	_verifier(lit.etat == Lit.Etat.REPOS, "parti depuis plus de 10 secondes : il peut dormir")
	lit.clic_droit()
	await _images(3)
	_verifier(lit.etat == Lit.Etat.LIBRE, "un second clic le relève")


func _tester_la_mort(lit: Node3D) -> void:
	print("\n-- D'où l'on repart --")
	var retour: Node = _heros().get_node("RetourAuSpawn")
	_verifier(retour._point_de_depart().is_equal_approx(_auto.ou_se_relever(Vector3.INF)), "du château, sur la carte d'essai")
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)
	_verifier(retour._point_de_depart().is_equal_approx(lit.lever()), "sans cette règle, du lit où il a dormi")
	_verifier(_auto.position_valide(_heros(), lit.lever()), "il y a la place de se lever")
	var garde: Variant = _auto.compte[Lit.CLE_COMPTE]
	lit.free()
	await _images(2)
	_verifier(not retour._point_de_depart().is_equal_approx(Vector3(garde[0], garde[1], garde[2])) and Lit.pour_repartir(_heros()) == Vector3.INF, "le lit retiré : du départ habituel")


func _tester_la_maison_posee() -> void:
	var maquette := get_first_node_in_group("maquette")
	if maquette == null:
		print("\n-- Pas de maison posée dans cette version --")
		return
	print("\n-- Le lit d'une maison déjà posée --")
	var lits := maquette.find_children("*", "StaticBody3D", true, false).filter(func(n: Node) -> bool: return n.is_in_group(Lit.GROUPE))
	_verifier(lits.size() >= 1, "la maison déjà posée a son lit (%d)" % lits.size())
	if lits.is_empty():
		return
	var lit: Node3D = lits[0]
	_verifier(_auto.position_valide(_heros(), lit.lever()), "il y a la place de se lever, dans la maison")
	await _fatiguer(lit)
	lit.clic_droit()
	await _secondes(5.3)
	_verifier(_perso.obtenir_pv() == _perso.obtenir_pv_max(), "on s'y repose")
	await _secondes(3.0)
	_verifier(lit.etat == Lit.Etat.LIBRE, "il se relève tout seul, dans la maison")
	await _tester_la_marche("et repart en marchant, dans la maison")
	var lever: Vector3 = lit.lever()
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", true)
	_verifier(_auto.perdre_la_partie(_heros().get_node("RetourAuSpawn")._point_de_depart()), "la partie est perdue")
	await _ouvrir()
	await _images(30)
	var pose: Array = _lignes.filter(func(l: String) -> bool: return l.contains("[sécurité] posé"))
	_verifier(_heros().global_position.distance_to(lever) < 1.0, "la partie suivante commence à côté du lit (%s, lit %s ; %s)" % [
		_heros().global_position.snappedf(0.1), lever.snappedf(0.1), pose.back() if not pose.is_empty() else "pas déplacé"])
	_perso.modifier_pv(-5)
	_verifier(_heros().is_on_floor(), "debout sur le plancher")
