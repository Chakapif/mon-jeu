extends SceneTree
## =============================================================================
## test_heros_realiste.gd — Le rôdeur à la cape de laine (carte d'essai)
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_heros_realiste.gd
## Le corps réaliste (« realiste » dans heros.json) et sa cape à ressorts, s'il en a une
## (cape_heros.gd). Les gestes, les mains et
## la taille sont vérifiés par test_heros_visible.gd, avec l'autre rôdeur.
## La carte de jeu et Jeanzantest gardent le chevalier.

const Cartes := preload("res://scripts/cartes.gd")
const CapeHeros := preload("res://scripts/cape_heros.gd")
const PartieDeMain := preload("res://scripts/partie_de_main.gd")
## Ce qui reste léger : l'ancien rôdeur fait 30 000 triangles.
const TRIANGLES_MAX := 50000

var _nb := 0
var _echecs := 0
var _joueur: CharacterBody3D
var _donnees: Node
var _pilote: Skeleton3D
var _corps: Skeleton3D
var _cape: SpringBoneSimulator3D
var _fiche: Dictionary


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	root.get_node("Sauvegarde").actif = false
	_donnees = root.get_node("Joueur")
	var fiches := HerosVisible._lire_fiches()
	_fiche = fiches[fiches["realiste"]]
	await _ouvrir("essai")
	_verifier(Catalogue.systeme_actif("heros_realiste"), "la carte d'essai l'allume")
	_verifier(_corps != null and _joueur.find_child("HerosVisible", true, false)._fiche["nom"] == _fiche["nom"],
		"le héros est « %s »" % _fiche["nom"])
	_verifier((_cape != null) == _fiche.has("cape"), "cape à ressorts : %s, comme sa fiche" % (_cape != null))
	if _corps != null:
		_tester_le_corps()
	if _cape != null:
		_tester_les_bandes()
		await _tester_ce_qui_est_au_dos()
		await _tester_la_course()
		await _tester_un_arret_net()
		await _tester_un_saut()
		await _tester_une_teleportation()
		await _tester_le_vol()
		await _tester_la_mort()
	await _tester_une_ancienne_partie()
	for carte: String in ["jeu", "jeanzantest"]:
		print("\n-- Carte « %s » --" % carte)
		await _ouvrir(carte)
		_verifier(not Catalogue.systeme_actif("heros_realiste") and _corps == null, "elle garde le chevalier")
		_verifier(_pilote.find_children("*", "SpringBoneSimulator3D", true, false).is_empty(), "aucune cape à ressorts")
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
	await process_frame


func _ouvrir(carte: String) -> void:
	var chemin: String = Cartes.CARTES[carte]["scene"]
	var ancienne := current_scene.get_instance_id() if current_scene != null else 0
	change_scene_to_file(chemin)
	for i in 1200:
		await process_frame
		if current_scene != null and current_scene.get_instance_id() != ancienne and current_scene.is_node_ready():
			break
	await _images(10)
	_joueur = current_scene.get_node("Player")
	_joueur.get_node("StatsVitales").invincible = true
	for ennemi in get_nodes_in_group("ennemis"):
		ennemi.process_mode = Node.PROCESS_MODE_DISABLED
	_pilote = _joueur.get_node("Knight").find_children("*", "Skeleton3D", true, false)[0]
	_corps = _pilote.get_node_or_null("CopieDesPoses/Corps")
	_cape = _corps.get_node_or_null("Cape") if _corps != null else null


func _tester_le_corps() -> void:
	print("\n-- Le corps --")
	var triangles := 0
	for maille: MeshInstance3D in _corps.find_children("*", "MeshInstance3D", true, false):
		_verifier(maille.is_visible_in_tree() and maille.layers == 1, "%s se voit" % maille.name)
		_verifier(maille.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON, "%s fait son ombre" % maille.name)
		for i in maille.mesh.get_surface_count():
			triangles += maille.mesh.surface_get_array_index_len(i) / 3
	_verifier(triangles > 10000 and triangles <= TRIANGLES_MAX, "%d triangles, %d au plus" % [triangles, TRIANGLES_MAX])
	var absents := []
	for i in _pilote.get_bone_count():
		var os := _pilote.get_bone_name(i)
		if HerosVisible._lire_fiches()["chevalier"]["appuis"].has(os) and _corps.find_bone(os) < 0:
			absents.append(os)
	_verifier(absents.is_empty(), "il a les os du chevalier %s" % [absents])


func _tester_les_bandes() -> void:
	_verifier(_cape.setting_count == int(_fiche["cape"]["chaines"]), "%d bandes de cape" % _cape.setting_count)
	for i in _cape.setting_count:
		_verifier(_cape.get_joint_count(i) >= 6, "bande %d : %d os" % [i + 1, _cape.get_joint_count(i)])
	_verifier(_capsules() == _fiche["cape"]["corps"].size(), "%d capsules sur le corps, rien au dos" % _capsules())


func _capsules() -> int:
	return _cape.find_children("*", "SpringBoneCollisionCapsule3D", false, false).size()


func _tester_ce_qui_est_au_dos() -> void:
	print("\n-- Ce qui est rangé dans le dos --")
	var seul := _capsules()
	_donnees.inventaire.ajouter("arc")
	_donnees.equiper("arme", "arc")
	for bouclier: String in ["bouclier_rond", "ecu"]:
		_donnees.inventaire.ajouter(bouclier)
		_donnees.equiper("bouclier", bouclier)
		await _images(20)
		_verifier(_capsules() == seul + 3, "%s au dos : trois rouleaux retiennent la cape (%d)" % [bouclier, _capsules() - seul])
		var combat: Node = _joueur.get_node("CombatJoueur")
		combat.sans_recharge = true
		combat.lancer("blocage")
		await _images(10)
		_verifier(_capsules() == seul + 1, "il pare : l'arc au dos, un seul rouleau (%d)" % (_capsules() - seul))
		combat.interrompre()
		await _images(20)
		_verifier(_capsules() == seul + 3, "la garde finie, le bouclier la retient de nouveau")
		combat.sans_recharge = false
	_donnees.desequiper("bouclier")
	await _images(20)
	_verifier(_capsules() == seul, "plus rien au dos : plus de rouleau (%d)" % (_capsules() - seul))
	_donnees.desequiper("arme")
	await _images(5)


# Le bas de chaque bande, dans le repère du corps. Lu pendant l'image : Godot remet
# ensuite les os à la place d'avant les ressorts.
func _bas() -> Array:
	await _corps.skeleton_updated
	return range(1, _cape.setting_count + 1).map(func(i: int) -> Vector3:
		return _corps.get_bone_global_pose(_corps.find_bone("cape_%d_6" % i)).origin)


func _tester_la_course() -> void:
	print("\n-- La course --")
	await _images(60)
	var repos := await _bas()
	_verifier(repos.all(func(p: Vector3) -> bool: return p.is_finite()), "au repos : cape en place")
	var recul := 0.0
	for i in 90:
		_joueur.global_position += _joueur.get_node("Knight").global_basis.z.normalized() * 10.0 / 60.0
		await physics_frame
		var bas := await _bas()
		recul = maxf(recul, repos[2].z - bas[2].z)
	_verifier(recul > 0.15, "à 10 m/s, le milieu de la cape part en arrière (%.2f m)" % recul)
	await _images(120)
	var fin := await _bas()
	var ecart: float = range(repos.size()).map(func(i: int) -> float: return repos[i].distance_to(fin[i])).max()
	_verifier(ecart < 0.15, "arrêté, elle retombe à sa place (%.2f m)" % ecart)


# Un élan à 20 m/s, arrêté d'un coup : la cape ne traverse pas le corps.
func _tester_un_arret_net() -> void:
	print("\n-- L'arrêt net --")
	for i in 20:
		_joueur.global_position += _joueur.get_node("Knight").global_basis.z.normalized() * 20.0 / 60.0
		await physics_frame
	var pire := -INF
	for i in 30:
		var bas := await _bas()
		var jambes := (_corps.get_bone_global_pose(_corps.find_bone("lowerleg.l")).origin.z
			+ _corps.get_bone_global_pose(_corps.find_bone("lowerleg.r")).origin.z) / 2.0
		pire = maxf(pire, bas[2].z - jambes)
		await physics_frame
	_verifier(pire < 0.05, "après un élan à 20 m/s, elle reste derrière les jambes (%.2f m)" % pire)
	await _images(60)


func _tester_un_saut() -> void:
	print("\n-- Le saut --")
	Input.action_press("sauter")
	await physics_frame
	await physics_frame
	Input.action_release("sauter")
	var depart := _joueur.global_position.y
	var haut := 0.0
	var pire := -INF
	for i in 120:
		pire = maxf(pire, await _devant_le_buste())
		haut = maxf(haut, _joueur.global_position.y - depart)
		if i > 10 and _joueur.is_on_floor():
			break
	_verifier(haut > 0.5 and _joueur.is_on_floor(), "il saute et retombe (%.1f m)" % haut)
	_verifier(pire < 0.1, "la cape ne passe pas à travers lui (%.2f m)" % pire)


func _tester_une_teleportation() -> void:
	print("\n-- La téléportation --")
	var repos := await _bas()
	_joueur.global_position += Vector3(0, CapeHeros.SAUT + 25.0, 0)
	await _images(3)
	var apres := await _bas()
	var ecart: float = range(repos.size()).map(func(i: int) -> float: return repos[i].distance_to(apres[i])).max()
	_verifier(apres.all(func(p: Vector3) -> bool: return p.is_finite()) and ecart < 0.8,
		"30 m plus haut d'un coup : la cape suit, sans s'étirer (%.2f m)" % ecart)
	await _images(120)


# De combien la bande du milieu passe devant le buste, en mètres. Négatif : elle est derrière.
# Compté le long du buste, quelle que soit sa pose (debout, à plat ventre en vol, tombé).
# Chaque point se compare à l'os le plus proche : quand la poitrine se penche, son « devant »
# à elle ferait passer pour traversé un bas de cape qui pend derrière les jambes.
func _devant_le_buste() -> float:
	await _corps.skeleton_updated
	var haut := _corps.get_bone_global_pose(_corps.find_bone("chest")).origin
	var bas := _corps.get_bone_global_pose(_corps.find_bone("hips")).origin
	var pire := -INF
	for i in range(2, 7):
		var os := _corps.get_bone_global_pose(_corps.find_bone("cape_3_%d" % i)).origin
		if not os.is_finite():
			return INF
		var pres := Geometry3D.get_closest_point_to_segment(os, bas, haut)
		var face := _devant_de("chest" if pres.distance_to(haut) < pres.distance_to(bas) else "hips")
		pire = maxf(pire, (os - pres).dot(face))
	return pire


# Le côté du ventre d'un os, dans le repère du corps.
func _devant_de(nom: String) -> Vector3:
	var rang := _corps.find_bone(nom)
	return (_corps.get_bone_global_pose(rang).basis * _corps.get_bone_global_rest(rang).basis.inverse()
		* Vector3.BACK).normalized()


func _tester_le_vol() -> void:
	print("\n-- Le vol plané --")
	var vol: Node = _joueur.get_node("VolPlane")
	vol.decoller()
	for i in 600:
		await physics_frame
		if vol.etat == vol.Etat.PLANE:
			break
	_verifier(vol.etat == vol.Etat.PLANE, "il plane")
	var pire := -INF
	for i in 60:
		pire = maxf(pire, await _devant_le_buste())
	_verifier(vol.etat == vol.Etat.PLANE and pire < 0.1, "il plane toujours, la cape reste du côté du dos (%.2f m)" % pire)
	# La voile se ferme : il se redresse et s'arrête dans la même image.
	vol.arreter()
	pire = -INF
	for i in 30:
		pire = maxf(pire, await _devant_le_buste())
	_verifier(pire < 0.1, "il se redresse d'un coup : la cape ne le traverse pas (%.2f m)" % pire)
	await _images(60)


func _tester_la_mort() -> void:
	print("\n-- La mort --")
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)
	_joueur.get_node("StatsVitales").invincible = false
	_joueur.get_node("CombatJoueur").tuer(true)
	var pire := -INF
	for i in 90:
		pire = maxf(pire, await _devant_le_buste())
	_verifier(pire < 0.1, "en tombant, sa cape ne traverse pas son buste (%.2f m)" % pire)


# Une partie écrite avec l'autre corps, puis rouverte avec chacun des deux : rien ne se perd,
# et ce que la carte ajoute en s'ouvrant ne dépend pas du corps.
func _tester_une_ancienne_partie() -> void:
	await _tester_eteint()
	print("\n-- Une partie d'avant --")
	var auto: Node = root.get_node("Sauvegarde")
	var vrai: String = auto.chemin
	auto.chemin = "user://test_heros_realiste.json"
	_donnees.reinitialiser()
	_donnees.personnage.ajouter_experience(Catalogue.experience_requise(1) + 7)
	for piece: Array in [["arme", "epee"], ["bouclier", "ecu"], ["casque", "casque"], ["cape", "cape"]]:
		_donnees.inventaire.ajouter(piece[1])
		_donnees.equiper(piece[0], piece[1])
	for objet: Array in [["potion_vie", 4], ["arc", 1], ["epee:rare:25", 1], ["buche", 12]]:
		_donnees.inventaire.ajouter(objet[0], objet[1])
	_donnees.inventaire.gagner_pieces(12345)
	var avant := _ce_qu_il_a()
	_verifier(auto.sauvegarder(_joueur.global_position, _donnees), "écrite avec l'autre rôdeur, équipé")
	var ouvertes := []
	for realiste in [false, true]:
		var corps := "héros réaliste" if realiste else "autre rôdeur"
		_donnees.reinitialiser()
		Catalogue.forcer_systeme("heros_realiste", realiste)
		_verifier(auto.charger(_donnees)["reussite"], "%s : elle se relit" % corps)
		var relu := _ce_qu_il_a()
		for quoi: String in avant:
			_verifier(relu[quoi] == avant[quoi], "%s, %s relu : %s" % [corps, quoi, relu[quoi]])
		await _ouvrir("essai")
		_verifier(_corps != null and (_cape != null) == realiste, "%s : la carte s'ouvre avec lui" % corps)
		var ouvert := _ce_qu_il_a()
		var perdus: Array = avant["sac"].keys().filter(func(cle: String) -> bool:
			return ouvert["sac"].get(cle, 0) < avant["sac"][cle])
		var ajoutes: Array = ouvert["sac"].keys().filter(func(cle: String) -> bool:
			return ouvert["sac"][cle] > avant["sac"].get(cle, 0))
		_verifier(perdus.is_empty(), "%s, carte ouverte : rien ne manque dans le sac %s" % [corps, perdus])
		print("        ajoutés par la carte : %s" % [ajoutes])
		ouvertes.append(ouvert)
	DirAccess.remove_absolute(auto.chemin)
	auto.chemin = vrai
	_verifier(ouvertes[0] == ouvertes[1], "la partie ouverte est la même avec les deux corps")
	for quoi: String in ["niveau", "experience", "pieces", "equipement"]:
		_verifier(ouvertes[1][quoi] == avant[quoi], "%s : gardé" % quoi)
	for place: String in ["arme", "bouclier"]:
		var attache := _pilote.get_node_or_null("Equipement_" + place)
		_verifier(attache != null and attache.is_visible_in_tree() and attache.get_child_count() > 0, "%s : il le porte" % place)


func _ce_qu_il_a() -> Dictionary:
	var tout: Dictionary = _donnees.vers_dictionnaire()
	return {"niveau": tout["personnage"]["niveau"], "experience": tout["personnage"]["experience"],
		"equipement": tout["personnage"]["equipement"].duplicate(), "sac": PartieDeMain.sans_tendance(tout["inventaire"]),
		"pieces": _donnees.inventaire.pieces}


func _tester_eteint() -> void:
	print("\n-- Éteint --")
	Catalogue.forcer_systeme("heros_realiste", false)
	await _ouvrir("essai")
	_verifier(_corps != null and _cape == null, "le système éteint : l'autre rôdeur, sans cape à ressorts")
