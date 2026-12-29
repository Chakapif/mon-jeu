extends SceneTree
## Dans quel sens les armes sont tenues, d'après leurs sommets et la pose des os :
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_armes_en_main.gd

const Arbres := preload("res://scripts/arbres.gd")
const COUP := "1H_Melee_Attack_Chop"

var _nb := 0
var _echecs := 0
var _scene: Node
var _joueur: CharacterBody3D
var _donnees: Node


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	root.get_node("Sauvegarde").actif = false
	_donnees = root.get_node("Joueur")
	await _ouvrir("res://scenes/essai.tscn")
	await _tester_bucheron()
	await _tester_hache()
	await _tester_arme_calme()
	await _tester_arbaletrier()
	await _tester_autres_squelettes()
	_scene.free()
	await _ouvrir("res://scenes/main.tscn")
	await _tester_carte_de_jeu()
	_scene.free()
	print("\nBilan : %d / %d tests réussis" % [_nb - _echecs, _nb])
	quit(1 if _echecs > 0 else 0)


func _verifier(condition: bool, intitule: String) -> void:
	_nb += 1
	if not condition:
		_echecs += 1
	print(("[OK]    " if condition else "[ECHEC] ") + intitule)


func _images(n: int) -> void:
	for i in n:
		await physics_frame
	await process_frame


func _ouvrir(carte: String) -> void:
	_scene = load(carte).instantiate()
	root.add_child(_scene)
	current_scene = _scene
	await _images(10)
	_joueur = _scene.get_node("Player")
	for ennemi in get_nodes_in_group("ennemis"):
		ennemi.process_mode = Node.PROCESS_MODE_DISABLED


func _squelette(personnage: Node) -> Skeleton3D:
	return personnage.find_children("*", "Skeleton3D", true, false)[0]


# Place le personnage à l'instant t d'un clip, tout de suite.
func _poser(lecteur: AnimationPlayer, clip: String, t: float) -> void:
	lecteur.stop()
	lecteur.play(clip, 0.0)
	lecteur.seek(t, true)


# Du modèle tenu vers le squelette (z : l'avant du personnage, y : le haut),
# d'après la pose des os et non l'attache, qui suit une image plus tard.
func _repere(piece: Node3D) -> Transform3D:
	var attache := piece.get_parent() as BoneAttachment3D
	var squelette := attache.get_parent() as Skeleton3D
	return squelette.get_bone_global_pose(squelette.find_bone(attache.bone_name)) * piece.transform


func _sommets(piece: Node3D) -> PackedVector3Array:
	var points := PackedVector3Array()
	for dessin: MeshInstance3D in piece.find_children("*", "MeshInstance3D", true, false):
		var place := dessin.transform
		var parent := dessin.get_parent()
		while parent != piece:
			place = (parent as Node3D).transform * place
			parent = parent.get_parent()
		points.append_array(place * dessin.mesh.get_faces())
	return points


# Le tranchant est le côté qui s'écarte le plus du manche (axe y du modèle).
func _tranchant(piece: Node3D) -> Vector3:
	var loin := Vector3.ZERO
	for p in _sommets(piece):
		if Vector2(p.x, p.z).length() > Vector2(loin.x, loin.z).length():
			loin = p
	return (_repere(piece).basis * Vector3(loin.x, 0.0, loin.z)).normalized()


# Le point le plus bas du modèle : 0 est la semelle du personnage.
func _plus_bas(piece: Node3D) -> float:
	var repere := _repere(piece)
	var bas := INF
	for p in _sommets(piece):
		bas = minf(bas, (repere * p).y)
	return bas


func _animations() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://scripts/bdd/data/animations.json"))


func _tester_bucheron() -> void:
	print("\n-- La hache du bûcheron --")
	# Un gros tronc et un petit, abordés de tout près, à mi-distance et de loin.
	for cas in [["Tree_01", 0.45], ["Tree_01", 0.9], ["Tree_01", 1.5], ["Tree_02", 0.45], ["Tree_02", 1.5]]:
		await _tester_coup_de_hache(_scene.get_node("DecorsForest/" + cas[0]), cas[1])
	await _tester_cap_apres_la_coupe(_scene.get_node("DecorsForest/Tree_02"))


# Il se met de profil pour frapper : après, il est de nouveau face à l'arbre,
# sauf si le joueur s'est tourné lui-même entre-temps.
func _tester_cap_apres_la_coupe(arbre: StaticBody3D) -> void:
	var bucheron: Node = _scene.get_node("Bucheron")
	var vers := arbre.global_position - _joueur.global_position
	bucheron.couper(arbre)
	await _images(3)
	bucheron.interrompre()
	_verifier(absf(angle_difference(_joueur.cap, atan2(vers.x, vers.z))) < 0.05,
		"après la coupe, il est face à l'arbre")
	bucheron.couper(arbre)
	await _images(3)
	_joueur.cap = 2.0  # le joueur tourne la vue au clic droit
	bucheron.interrompre()
	_verifier(is_equal_approx(_joueur.cap, 2.0),
		"tourné par le joueur pendant la coupe, il garde ce cap (%.2f)" % _joueur.cap)


# Un vrai coup, suivi image par image jusqu'à ce que partent les copeaux.
func _tester_coup_de_hache(arbre: StaticBody3D, ecart: float) -> void:
	var nom := "%s à %.2f m" % [arbre.name, ecart]
	var rayon := Arbres.rayon_tronc(arbre)
	_joueur.global_position = arbre.global_position + Vector3(rayon + ecart, 0.3, 0.0)
	_joueur.velocity = Vector3.ZERO
	await _images(40)
	var bucheron: Node = _scene.get_node("Bucheron")
	if not bucheron.couper(arbre):
		_verifier(false, nom + " : la coupe commence")
		return
	var hache: Node3D = _squelette(_joueur).get_node("HacheBucheron").get_child(0)
	var arme := 0.0  # ce que la lame entame quand le coup part, une fois en place
	var en_place := float(bucheron.reglages["duree_placement"])
	var touche := float(bucheron.reglages["delai_impact"])
	var avant := Vector3.ZERO
	var fer := Vector3.ZERO
	while bucheron._coups == 0 and bucheron.coupe_en_cours():
		if bucheron._temps > en_place and bucheron._temps < touche - 0.05:
			arme = maxf(arme, _entame(hache, arbre))
		avant = fer
		fer = _dans_le_monde(hache) * Vector3(0.0, 0.65, 0.0)
		await physics_frame
	_verifier(bucheron._coups == 1, nom + " : son pas ne l'interrompt pas")
	var tranchant := (_squelette(_joueur).global_basis * _tranchant(hache)).normalized()
	var vers := ((arbre.global_position - fer) * Vector3(1.0, 0.0, 1.0)).normalized()
	_verifier(tranchant.dot((fer - avant).normalized()) > 0.8 and tranchant.dot(vers) > 0.5,
		"%s : au coup, la lame mène (%.2f) et regarde le tronc (%.2f)" % [
			nom, tranchant.dot((fer - avant).normalized()), tranchant.dot(vers)])
	var hauteur := fer.y - _joueur.global_position.y
	var bassin := _hauteur_du_corps("hips")
	var epaule := _hauteur_du_corps("upperarm.r")
	_verifier(absf(tranchant.y) < 0.3 and hauteur > maxf(bassin, 0.7) and hauteur < epaule,
		"%s : coup de côté, à %.2f m de haut, entre son bassin (%.2f) et son épaule (%.2f)" % [nom, hauteur, bassin, epaule])
	var fond := 0.0
	for i in 20:
		await physics_frame
		fond = maxf(fond, _entame(hache, arbre))
	_verifier(arme <= 0.0 and fond > 0.08 and fond < 0.35,
		"%s : la lame vient du dehors et entre de %.2f m dans le tronc" % [nom, fond])
	bucheron.interrompre()
	await _images(2)


# Pendant un vrai coup : la hache que l'on voit, dans la main du rôdeur ou du chevalier.
func _dans_le_monde(piece: Node3D) -> Transform3D:
	var squelette := _squelette(_joueur)
	var os: String = (piece.get_parent() as BoneAttachment3D).bone_name
	return squelette.global_transform * HerosVisible.pose(squelette, os) * piece.transform


# La hauteur d'un os du corps que l'on voit : le rôdeur, bien plus grand, ou le chevalier.
func _hauteur_du_corps(os: String) -> float:
	var corps := _squelette(_joueur)
	for autre: Skeleton3D in corps.find_children("*", "Skeleton3D", true, false):
		corps = autre
	return (corps.global_transform * corps.get_bone_global_pose(corps.find_bone(os))).origin.y - _joueur.global_position.y


# De combien la hache entre dans le tronc, un cylindre un peu plus fin que sa
# collision à cette hauteur.
func _entame(hache: Node3D, arbre: StaticBody3D) -> float:
	var monde := _dans_le_monde(hache)
	var axe := Vector2(arbre.global_position.x, arbre.global_position.z)
	var proche := INF
	for p in _sommets(hache):
		var q := monde * p
		proche = minf(proche, axe.distance_to(Vector2(q.x, q.z)))
	return maxf(Arbres.rayon_tronc(arbre) * 0.95 - proche, 0.0)


func _tester_hache() -> void:
	print("\n-- La hache de combat --")
	_donnees.inventaire.ajouter("hache:rare")
	_donnees.equiper("arme", "hache:rare")
	await _images(3)
	(_joueur.get_node("ArbreAnimation") as AnimationTree).active = false
	var lecteur: AnimationPlayer = _joueur.get_node("AnimationPlayer")
	var hache: Node3D = _squelette(_joueur).get_node("Equipement_arme").get_child(0)
	_poser(lecteur, "vie/Idle_A", 0.5)
	_verifier(_tranchant(hache).y < -0.8, "au repos, le tranchant est en bas %s" % _tranchant(hache))
	_verifier(_plus_bas(hache) > -0.02, "au repos, elle ne s'enfonce pas (%.2f m)" % _plus_bas(hache))
	_poser(lecteur, "vie/" + COUP, 0.6)
	_verifier(_tranchant(hache).y < -0.8, "au coup, aussi %s" % _tranchant(hache))
	# Le coup en diagonale : la lame part devant, dans le sens du mouvement.
	_poser(lecteur, "vie/1H_Melee_Attack_Slice_Diagonal", 0.40)
	var avant := _repere(hache) * Vector3(0.0, 0.6, 0.0)
	var lame := _tranchant(hache)
	_poser(lecteur, "vie/1H_Melee_Attack_Slice_Diagonal", 0.41)
	var sens := (_repere(hache) * Vector3(0.0, 0.6, 0.0) - avant).normalized()
	_verifier(lame.dot(sens) > 0.7, "coup en diagonale : la lame mène (%.2f)" % lame.dot(sens))
	_donnees.desequiper("arme")
	(_joueur.get_node("ArbreAnimation") as AnimationTree).active = true


# Sans combat, l'arc et l'arbalète restent bas, à l'arrêt comme en courant. La
# visée ne vient qu'avec un tir, puis redescend.
func _tester_arme_calme() -> void:
	print("\n-- Arc et arbalète, sans combat --")
	var combat: Node = _joueur.get_node("CombatJoueur")
	var duree := float(_animations()["chevalier"].get("duree_visee", 3.0))
	for arme: String in ["arbalete", "arc"]:
		if not _donnees.inventaire.possede(arme):
			_donnees.inventaire.ajouter(arme)
		_donnees.equiper("arme", arme)
		_joueur.get_node("Ciblage").perdre()
		await _images(60)
		_verifier_calme(arme + ", 15 s immobile", await _observer(15 * 60), 0.1)
		Input.action_press("avancer")
		await _images(20)
		_verifier_calme(arme + ", en courant", await _observer(40), 0.4)
		Input.action_release("avancer")
		await _images(30)
		combat._jouer(Catalogue.obtenir_objet(arme)["tenue"]["tir"], 0.6)  # comme un tir automatique
		await _images(90)
		var visee := await _observer(10)
		_verifier(visee["mains"][0] > 0.9 and (arme == "arc" or visee["canon"].z > 0.9),
			"%s, après un tir : en joue (mains à %.2f m)" % [arme, visee["mains"][0]])
		await _images(ceili(duree * 60.0))
		_verifier_calme("%s, %d s après le tir" % [arme, ceili(duree) + 1], await _observer(60), 0.1)
	_donnees.desequiper("arme")


func _verifier_calme(quand: String, vu: Dictionary, jeu: float) -> void:
	var mains: Array = vu["mains"]
	_verifier(vu["clips"].is_empty(), "%s : ni visée ni tir %s" % [quand, vu["clips"].keys()])
	_verifier(mains[1] < 0.8 and mains[1] - mains[0] < jeu,
		"%s : arme basse et calme (mains de %.2f à %.2f m)" % [quand, mains[0], mains[1]])
	if quand.begins_with("arbalete"):
		_verifier(vu["canon"].y < -0.4, "%s : canon vers le sol %s" % [quand, vu["canon"]])


# Ce que montre le héros pendant [param images] images : les clips de visée ou
# de tir qui se voient, la hauteur de la main qui tient l'arme (au plus bas, au
# plus haut) et le canon au plus haut.
func _observer(images: int) -> Dictionary:
	var arbre: AnimationTree = _joueur.get_node("ArbreAnimation")
	var noeuds := arbre.tree_root as AnimationNodeBlendTree
	var arme: Node3D = _squelette(_joueur).get_node("Equipement_arme").get_child(0)
	var vu := {"clips": {}, "mains": [INF, -INF], "canon": Vector3.DOWN}
	for i in images:
		await physics_frame
		var montres := ["repos"]
		for nom in ["tenue", "visee"]:
			var part = arbre.get("parameters/%s/blend_amount" % nom)
			if part != null and part > 0.0:
				montres.append("clip_" + nom)
		for nom in ["action", "repos_varie"]:
			if arbre.get("parameters/%s/active" % nom):
				montres.append("clip_" + nom)
		for nom: String in montres:
			var clip: String = noeuds.get_node(nom).animation
			if clip.contains("Aiming") or clip.contains("Shoot") or clip.contains("Release"):
				vu["clips"][clip] = true
		var repere := _repere(arme)
		vu["mains"] = [minf(vu["mains"][0], repere.origin.y), maxf(vu["mains"][1], repere.origin.y)]
		if repere.basis.z.y > vu["canon"].y:
			vu["canon"] = repere.basis.z
	return vu


func _ennemi(id: String) -> Node3D:
	var e: Node3D = load("res://scenes/ennemi.tscn").instantiate()
	e.id_pnj = id
	e.position = _joueur.position + Vector3(0.0, 0.0, 6.0)
	_scene.get_node("Ennemis").add_child(e)
	e.process_mode = Node.PROCESS_MODE_DISABLED
	return e


func _arbalete(e: Node3D) -> Node3D:
	return _piece(e, "Crossbow")


# Ce qu'il porte et dont le modèle s'appelle [param nom].
func _piece(e: Node3D, nom: String) -> Node3D:
	for attache in e.modele_racine.find_children("*", "BoneAttachment3D", true, false):
		if attache.get_child_count() > 0 and attache.get_child(0).scene_file_path.contains(nom):
			return attache.get_child(0)
	return null


# Clips où il vise : le canon (z du modèle) vers l'avant, le dessus (y) en haut.
func _tester_visee(e: Node3D, clip: String, instants: Array, seuil: float) -> void:
	var arme := _arbalete(e)
	var canon := 1.0
	var dessus := 1.0
	var bas := INF
	for t: float in instants:
		_poser(e.lecteur, "ennemi/" + clip, t)
		var repere := _repere(arme).basis
		canon = minf(canon, repere.z.normalized().z)
		dessus = minf(dessus, repere.y.normalized().y)
		bas = minf(bas, _plus_bas(arme))
	_verifier(canon > seuil and dessus > seuil and bas > 0.3,
		"%s : canon devant %.2f, dessus en haut %.2f, au plus bas %.2f m" % [clip, canon, dessus, bas])


func _tester_arbaletrier() -> void:
	print("\n-- Le squelette arbalétrier --")
	# Les nouveaux corps ont leurs armes dans le modèle (test_squelettes_realistes.gd).
	Catalogue.forcer_systeme("squelettes_realistes", false)
	# Le clip de repos est tiré au sort : on en pose jusqu'à les avoir tous vus.
	var repos: Array = _animations()["squelettes"]["repos"]
	var vus := []
	for essai in 60:
		if vus.size() == repos.size():
			break
		var autre := _ennemi("squelette_arbaletrier")
		await process_frame
		if not autre.anim_repos in vus:
			vus.append(autre.anim_repos)
			_tester_visee(autre, autre.anim_repos, [0.0, 0.5, 1.0], 0.95)
		autre.free()
	_verifier(vus.size() == repos.size(), "tous les repos vus : %s" % [vus])
	var e := _ennemi("squelette_arbaletrier")
	await _images(2)
	_tester_visee(e, "2H_Ranged_Shoot", [0.3, 0.35, 0.5], 0.95)
	for clip in ["Running_A", "Running_B", "Running_C"]:
		_tester_visee(e, clip, [0.0, 0.2, 0.4, 0.6], 0.95)
	for clip in ["Hit_A", "Hit_B"]:
		_tester_visee(e, clip, [0.0, 0.2, 0.4], 0.6)
	# Les jambes gardent leur course.
	var squelette := _squelette(e.modele_racine)
	var jambe := squelette.find_bone("upperleg.r")
	_poser(e.lecteur, "ennemi/Running_B", 0.0)
	var pose := squelette.get_bone_pose_rotation(jambe)
	_poser(e.lecteur, "ennemi/Running_B", 0.4)
	_verifier(pose.angle_to(squelette.get_bone_pose_rotation(jambe)) > 0.5, "il court toujours avec ses jambes")
	e.free()


func _tester_autres_squelettes() -> void:
	print("\n-- Les autres squelettes --")
	for id in ["squelette_bretteur", "squelette_hache", "squelette_mage_feu"]:
		var e := _ennemi(id)
		await _images(2)
		_verifier(_bras_balance(e), "%s : ses bras suivent sa course" % id)
		e.free()


func _bras_balance(e: Node3D) -> bool:
	var squelette := _squelette(e.modele_racine)
	var bras := squelette.find_bone("upperarm.r")
	_poser(e.lecteur, "ennemi/" + e.anim_poursuite, 0.0)
	var pose := squelette.get_bone_pose_rotation(bras)
	_poser(e.lecteur, "ennemi/" + e.anim_poursuite, 0.3)
	return pose.angle_to(squelette.get_bone_pose_rotation(bras)) > 0.05


# La carte du game designer : seuls ces deux-là y sont tournés, aucun clip n'y est changé.
func _tester_carte_de_jeu() -> void:
	print("\n-- Carte de jeu : hache et sabre redressés (#254), le reste comme avant --")
	_donnees.inventaire.ajouter("hache")
	_donnees.equiper("arme", "hache")
	await _images(3)
	var hache: Node3D = _squelette(_joueur).get_node("Equipement_arme").get_child(0)
	_verifier(hache.rotation_degrees.is_equal_approx(Vector3(0.0, 150.0, 0.0)), "hache : %s" % hache.rotation_degrees)
	var e := _ennemi("squelette_arbaletrier")
	await _images(2)
	_verifier(_arbalete(e).rotation == Vector3.ZERO, "arbalétrier : %s" % _arbalete(e).rotation_degrees)
	_verifier(_bras_balance(e), "arbalétrier : ses bras suivent sa course")
	e.free()
	e = _ennemi("squelette_guerrier")
	await _images(2)
	var sabre := _piece(e, "Blade")
	_verifier(is_equal_approx(absf(sabre.rotation_degrees.y), 180.0), "sabre du guerrier : %s" % sabre.rotation_degrees)
	e.free()
	_donnees.desequiper("arme")
