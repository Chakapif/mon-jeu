extends SceneTree
## =============================================================================
## test_habitants_realistes.gd — Les nouveaux corps des habitants
## =============================================================================
## Système « habitants_realistes », carte d'essai seulement : le modèle et le geste
## d'attente changent, tout le reste (nom, rôle, boutique, quêtes) non.
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_habitants_realistes.gd

const Cartes := preload("res://scripts/cartes.gd")
const DOSSIER := "res://assets/habitants/"
## Ce que la table des apparences a le droit de changer.
const APPARENCE := ["modele", "animations", "lueur", "teintes", "sans"]
const TRIANGLES_MAX := 33000
## Gaspard, voulu comme sur l'image choisie, en fait 39 758 : on ne le simplifie pas de près. Il a sa version simple au loin.
const TRIANGLES_MAX_DE := {"pnj_marchand": 40000}
## Taille d'un habitant, de la terre au sommet (m) : le héros en fait 2,16.
const TAILLE := Vector2(1.85, 2.45)

var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Tests des habitants réalistes ===")
	_tester_ailleurs()
	_tester_regles()
	for id in _ids():
		_tester_modele(id)
		await _tester_habitant(id)
	await _tester_course()
	await _tester_vraies_cartes()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _verifier(ok: bool, texte: String) -> void:
	print("[OK] " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _ids() -> Array:
	var table: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Catalogue.CHEMIN_HABITANTS))
	var presents := Catalogue.lister_pnjs().map(func(pnj: Dictionary) -> String: return pnj["id"])
	return table.keys().filter(func(id: String) -> bool: return id in presents)  # les autres attendent leur PR


func _tester_ailleurs() -> void:
	print("\n-- Carte de jeu et Jeanzantest : inchangées --")
	for reglages in ["", "essai+jeanzantest"]:
		Catalogue.choisir_reglages(reglages)
		_verifier(not Catalogue.systeme_actif("habitants_realistes"), "« %s » : éteint" % reglages)
		_verifier(_ids().all(func(id: String) -> bool:
			return not Catalogue.obtenir_pnj(id)["modele"].begins_with(DOSSIER)), "« %s » : les anciens modèles" % reglages)


func _tester_regles() -> void:
	print("\n-- Carte d'essai : seule l'apparence change --")
	Catalogue.choisir_reglages("essai")
	_verifier(Catalogue.systeme_actif("habitants_realistes"), "allumé sur la carte d'essai")
	_verifier(Catalogue.lister_erreurs().is_empty(), "aucune faute dans les données %s" % [Catalogue.lister_erreurs()])
	Catalogue.forcer_systeme("habitants_realistes", false)
	var avant := {}
	for id in _ids():
		avant[id] = Catalogue.obtenir_pnj(id).duplicate(true)
		_verifier(ResourceLoader.exists(avant[id]["modele"]), "%s : l'ancien modèle est toujours là" % id)
	Catalogue.revenir_aux_differences()
	for id in _ids():
		var apres := Catalogue.obtenir_pnj(id)
		var changes := apres.keys().filter(func(cle: String) -> bool: return apres[cle] != avant[id].get(cle))
		_verifier(changes.all(func(cle: String) -> bool: return cle in APPARENCE), "%s : ne change que %s" % [id, changes])
		_verifier(apres["modele"].begins_with(DOSSIER) and ResourceLoader.exists(apres["modele"]), "%s : %s existe" % [id, apres["modele"].get_file()])


func _tester_modele(id: String) -> void:
	var fiche := Catalogue.obtenir_pnj(id)
	if not ResourceLoader.exists(fiche["modele"]):
		return  # déjà compté
	var modele: Node3D = load(fiche["modele"]).instantiate()
	var os: Array = modele.find_children("*", "Skeleton3D", true, false)
	var triangles := 0
	var boite := AABB()
	for maille: MeshInstance3D in modele.find_children("*", "MeshInstance3D", true, false):
		boite = boite.merge(maille.get_aabb())
		if maille.name.ends_with("_loin"):
			continue  # jamais montrée en même temps que le reste
		for surface in maille.mesh.get_surface_count():
			triangles += maille.mesh.surface_get_array_index_len(surface) / 3
	_verifier(os.size() == 1 and os[0].find_bone("head") >= 0, "%s : un seul squelette" % id)
	_verifier(triangles <= TRIANGLES_MAX_DE.get(id, TRIANGLES_MAX), "%s : %d triangles" % [id, triangles])
	_verifier(boite.end.y > TAILLE.x and boite.end.y < TAILLE.y, "%s : %.2f m de haut" % [id, boite.end.y])
	_verifier(absf(boite.position.y) < 0.05, "%s : les pieds au sol (%.2f)" % [id, boite.position.y])
	var lecteur: AnimationPlayer = modele.find_children("*", "AnimationPlayer", true, false)[0]
	_verifier(lecteur.has_animation(fiche["animations"]["repos"]), "%s : son attente (%s)" % [id, fiche["animations"]["repos"]])
	modele.free()


func _poser(id: String) -> Node3D:
	var pnj: Node3D = load("res://scenes/pnj_amical.tscn").instantiate()
	pnj.id_pnj = id
	root.add_child(pnj)
	return pnj


func _tester_habitant(id: String) -> void:
	var pnj := _poser(id)
	await process_frame
	_verifier(pnj.lecteur.is_playing() and pnj.lecteur.current_animation.ends_with(pnj.anim_repos), "%s : il respire (%s)" % [id, pnj.lecteur.current_animation])
	var parle: String = pnj.donnees["animations"].get("parler", "")
	if parle != "":
		pnj.en_dialogue = true
		_verifier(pnj.lecteur.current_animation == "paroles/" + parle, "%s : parle avec les mains (%s)" % [id, pnj.lecteur.current_animation])
		pnj.en_dialogue = false
		_verifier(pnj.lecteur.current_animation.ends_with(pnj.anim_repos), "%s : puis revient à son attente" % id)
	for maille: MeshInstance3D in pnj.modele_racine.find_children("*_loin", "MeshInstance3D", true, false):
		_verifier(maille.visibility_range_begin == pnj.VERSION_SIMPLE, "%s : sa version simple commence à %d m" % [id, pnj.VERSION_SIMPLE])
		var pleine := maille.get_parent().get_node_or_null(maille.name.trim_suffix("_loin")) as MeshInstance3D
		_verifier(pleine != null and pleine.visibility_range_end == pnj.VERSION_SIMPLE, "%s : et la complète s'arrête là" % id)
	var lampe := pnj.modele_racine.get_node_or_null("Lueur") as OmniLight3D
	_verifier((lampe != null) == (not pnj.donnees["lueur"].is_empty()), "%s : %s" % [id, "sa lampe éclaire" if lampe != null else "sans lampe"])
	if lampe != null:
		_verifier(not lampe.shadow_enabled and lampe.distance_fade_enabled, "%s : sans ombre, éteinte au loin" % id)
	pnj.free()


# Maëlle rejoint le héros en courant (accompagnement.gd) : avec sa propre course.
func _tester_course() -> void:
	if not "pnj_villageoise" in _ids():
		return  # elle garde son ancien corps pour l'instant
	print("\n-- Maëlle court --")
	var pnj := _poser("pnj_villageoise")
	await process_frame
	var os: Skeleton3D = pnj.modele_racine.find_children("*", "Skeleton3D", true, false)[0]
	var cuisse := os.find_bone("thigh_l")
	_verifier(cuisse >= 0, "elle a l'os de la cuisse")
	pnj.courir(true, 12.0)
	_verifier(pnj.lecteur.current_animation == "course/Running_A", "le clip de course : « %s »" % pnj.lecteur.current_animation)
	var ecart := 0.0
	var depart := os.get_bone_pose_rotation(cuisse)
	for i in 40:
		await process_frame
		ecart = maxf(ecart, depart.angle_to(os.get_bone_pose_rotation(cuisse)))
	_verifier(ecart > 0.4, "ses jambes bougent vraiment (%.2f rad)" % ecart)
	pnj.courir(false)
	await process_frame
	_verifier(pnj.lecteur.current_animation.ends_with(pnj.anim_repos), "puis elle s'arrête")
	pnj.free()


# Jeanzantest est une instance de la scène d'essai, et lit aussi ses données : seule
# la vraie scène, chargée comme en jeu, prouve que rien n'y a changé.
func _tester_vraies_cartes() -> void:
	for carte in ["jeu", "jeanzantest", "essai"]:
		print("\n-- La vraie carte « %s » --" % carte)
		change_scene_to_file(Cartes.CARTES[carte]["scene"])
		for i in 900:
			await process_frame
			if current_scene != null and not get_nodes_in_group("pnj_amicaux").is_empty():
				break
		var vus := 0
		for pnj in get_nodes_in_group("pnj_amicaux"):
			if not pnj.id_pnj in _ids() or pnj.modele_racine.get_child_count() == 0:
				continue
			vus += 1
			var modele: String = pnj.modele_racine.get_child(0).scene_file_path
			_verifier(modele.begins_with(DOSSIER) == (carte == "essai"), "%s : %s" % [pnj.id_pnj, modele.get_file()])
		_verifier(vus > 0, "%d habitants vus" % vus)
