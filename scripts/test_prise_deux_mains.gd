extends SceneTree
## Test des deux mains sur le manche (heros_visible.gd, « prises » de heros.json).
## Lancement : godot --headless --path . --script res://scripts/test_prise_deux_mains.gd
##
## Les outils (pioche, hache de bûcheron) pendant qu'il travaille, puis toutes les armes du
## catalogue qui ont une prise de la main gauche : portées, en courant, et pendant leur coup.
## Aucun nom d'arme n'est écrit ici : une nouvelle arme est vérifiée dès qu'elle a sa prise.

const Cartes := preload("res://scripts/cartes.gd")
const Arbres := preload("res://scripts/arbres.gd")
## Du creux de la main au milieu du manche (m).
const PORTEE := 0.09
const EN_MOUVEMENT := 0.14

var _nb := 0
var _echecs := 0
var _scene: Node
var _joueur: Node3D
var _donnees: Node
var _pilote: Skeleton3D
var _corps: Skeleton3D
var _heros: Node
var _prises: Dictionary


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	root.get_node("Sauvegarde").actif = false
	_donnees = root.get_node("Joueur")
	_prises = JSON.parse_string(FileAccess.get_file_as_string(HerosVisible.chemin_fiches))["rodeur"]["prises"]
	await _ouvrir("essai")
	await _tester_une_main()
	await _tester_les_outils()
	await _tester_les_armes()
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
	change_scene_to_file(chemin)
	for i in 600:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == chemin:
			break
	await _images(10)
	_scene = current_scene
	_joueur = _scene.get_node("Player")
	_joueur.get_node("StatsVitales").invincible = true
	for ennemi in get_nodes_in_group("ennemis"):
		ennemi.process_mode = Node.PROCESS_MODE_DISABLED
	_pilote = _joueur.get_node("Knight").find_children("*", "Skeleton3D", true, false)[0]
	_corps = _pilote.get_node("CopieDesPoses/Corps")
	_heros = _pilote.get_node("HerosVisible")


# Le creux de sa main gauche, dans le monde.
func _paume() -> Vector3:
	var place := func(os: String) -> Vector3:
		return _corps.global_transform * _corps.get_bone_global_pose(_corps.find_bone(os)).origin
	return (place.call("hand.l") as Vector3).lerp(place.call("middle_01_l"), 0.8)


func _serre() -> bool:
	return _heros._serrees.get("l", false)


# De sa main gauche à l'endroit du manche où elle doit être (m).
func _loin_du_manche(attache: BoneAttachment3D, prise: Dictionary) -> float:
	var ici := attache.global_transform.orthonormalized()
	ici.basis *= (attache.get_child(0) as Node3D).basis.orthonormalized()
	var g: Array = prise["gauche"]
	return _paume().distance_to(ici * Vector3(g[0], g[1], g[2]))


func _tester_une_main() -> void:
	print("\n-- Une arme à une main --")
	_donnees.inventaire.ajouter("epee")
	_donnees.equiper("arme", "epee")
	await _images(30)
	_verifier(not _serre(), "épée : la main gauche reste libre, ouverte")
	_donnees.desequiper("arme")


func _tester_les_outils() -> void:
	print("\n-- Les outils, au travail --")
	_donnees.inventaire.ajouter("pioche")
	_donnees.inventaire.ajouter("hache_bucheron")
	var avant := _joueur.global_position
	for cas: Array in [["Mineur", "Pioche", _scene.get_node("Essais/Rochers").get_child(0)],
			["Bucheron", "HacheBucheron", _scene.get_node("DecorsForest/Tree_01")]]:
		var metier: Node = _scene.get_node(cas[0])
		var cible: StaticBody3D = cas[2]
		var loin := cible.global_position + Vector3(Arbres.rayon_tronc(cible) + 1.5, 0.8, 0.0)
		var face := _joueur.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(
			loin, cible.global_position + Vector3.UP * 0.8, 5, [_joueur.get_rid()]))
		_joueur.global_position = face["position"] + Vector3(1.2, -0.5, 0.0)
		_joueur.velocity = Vector3.ZERO
		await _images(40)
		_verifier(metier.couper(cible), "%s : au travail" % cas[1])
		metier._coups_prevus = 1000
		await _images(30)
		var pire := 0.0
		var a_deux := 0
		for i in 240:
			await process_frame
			var outil := _pilote.get_node_or_null(NodePath(cas[1])) as BoneAttachment3D
			if outil != null and _serre():
				a_deux += 1
				pire = maxf(pire, _loin_du_manche(outil, _prises[cas[1]]))
		print("        %s : les deux mains sur le manche %d images sur 240, au pire à %.3f m" % [cas[1], a_deux, pire])
		_verifier(a_deux > 120, "%s : les deux mains sur le manche, le plus souvent (%d %%)" % [cas[1], a_deux * 100 / 240])
		_verifier(pire < EN_MOUVEMENT, "%s : la main gauche ne le lâche pas (%.2f m au pire)" % [cas[1], pire])
		metier.interrompre()
		await _images(40)
		_verifier(not _serre(), "%s : le travail fini, la main gauche se rouvre" % cas[1])
	_joueur.global_position = avant
	_joueur.velocity = Vector3.ZERO
	await _images(40)


func _tester_les_armes() -> void:
	print("\n-- Les armes à deux mains --")
	var vues := 0
	for objet: Dictionary in Catalogue.lister_objets():
		var modele := String(objet.get("modele", "")).get_file().get_basename().trim_suffix("_neant")
		if objet.get("emplacement", "") != "arme" or not _prises.get(modele, {}).has("gauche"):
			continue
		vues += 1
		var id: String = objet["id"]
		var prise: Dictionary = _prises[modele]
		_donnees.inventaire.ajouter(id)
		_donnees.equiper("arme", id)
		await _images(40)
		var arme := _pilote.get_node("Equipement_arme") as BoneAttachment3D
		_verifier(_serre(), "%s, portée : la main gauche est fermée" % id)
		_verifier(_loin_du_manche(arme, prise) < PORTEE, "%s, portée : elle est sur le manche (%.3f m)" % [id, _loin_du_manche(arme, prise)])
		Input.action_press("avancer")
		await _images(40)
		var pire := 0.0
		for i in 90:
			await process_frame
			pire = maxf(pire, _loin_du_manche(arme, prise))
		Input.action_release("avancer")
		_verifier(pire < EN_MOUVEMENT, "%s, en courant : la main gauche ne lâche pas (%.3f m au pire)" % [id, pire])
		await _images(40)
		for geste: String in [objet.get("tenue", {}).get("frappe", ""), objet.get("tenue", {}).get("puissant", "")]:
			if geste == "":
				continue
			_joueur.get_node("CombatJoueur").geste_joue.emit(geste, 1.0)
			var tenue := 0
			pire = 0.0
			for i in 60:
				await process_frame
				tenue += int(_serre())
				pire = maxf(pire, _loin_du_manche(arme, prise) if _serre() else 0.0)
			print("        %s, %s : à deux mains %d images sur 60" % [id, geste, tenue])
			_verifier(tenue > 40 and pire < EN_MOUVEMENT, "%s, %s : le coup se porte à deux mains (%.3f m au pire)" % [id, geste, pire])
			await _images(60)
		_donnees.desequiper("arme")
		await _images(10)
		_verifier(not _serre(), "%s, rangée : la main gauche se rouvre" % id)
	if vues == 0:
		print("        aucune arme à deux mains dans cette version du jeu : seuls les outils sont vérifiés")
