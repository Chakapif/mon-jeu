extends SceneTree
## =============================================================================
## test_maquette.gd — /poser maison, /retirer, et ce qui en reste à la réouverture
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_maquette.gd

const Cartes := preload("res://scripts/cartes.gd")
const Commandes := preload("res://scripts/commandes_terminal.gd")
const Navigation := preload("res://scripts/navigation_ennemis.gd")
const Plan := preload("res://scripts/plan_maison.gd")
const Apparition := preload("res://scripts/apparition.gd")
const ActionsEssai := preload("res://scripts/actions_essai.gd")
const GrandeMaison := preload("res://scripts/grande_maison.gd")
const FICHIER := "user://test_maquette.json"
const POSEES := "user://test_maquette_maquette.json"
const DEPART := Vector3(26.6, 0.0, 159.0)

var _echecs := 0
var _auto: Node


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print("[OK]    " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _images(n: int) -> void:
	for i in n:
		await physics_frame


func _nettoyer() -> void:
	for fichier in DirAccess.get_files_at("user://"):
		if fichier.begins_with("test_maquette"):
			DirAccess.remove_absolute("user://" + fichier)


func _ouvrir(carte := "essai") -> void:
	change_scene_to_file(Cartes.ACCUEIL)
	await _images(10)
	change_scene_to_file(Cartes.CARTES[carte]["scene"])
	await _images(60)


func _maquette() -> Node3D:
	return get_first_node_in_group("maquette")


func _heros() -> CharacterBody3D:
	return get_first_node_in_group("joueur")


func _maisons() -> Array:
	return _maquette().get_children().filter(func(n: Node) -> bool: return n.has_meta("maquette"))


func _sol(x: float, z: float) -> Vector3:
	var touche := _heros().get_world_3d().direct_space_state.intersect_ray(
		PhysicsRayQueryParameters3D.create(Vector3(x, 200.0, z), Vector3(x, -30.0, z), 1))
	return touche["position"] if not touche.is_empty() else Vector3(x, 0.0, z)


func _poser_heros(point: Vector3) -> void:
	_heros().global_position = point + Vector3.UP * 0.1
	_heros().velocity = Vector3.ZERO
	_heros().reset_physics_interpolation()


func _coffre(maison: Node) -> Node:
	return maison.get_children().filter(func(n: Node) -> bool: return n.scene_file_path.ends_with("coffre_personnel.tscn"))[0]


func _lancer() -> void:
	_auto = root.get_node("Sauvegarde")
	_nettoyer()
	_auto.chemin_carnet = "user://test_maquette_manches.cfg"
	_auto._automatique = true  # comme en jeu, dans ce fichier
	_auto._autre_chemin = FICHIER
	await _ouvrir()
	await _la_premiere()
	await _reprendre_dedans()
	await _les_chemins()
	await _poser()
	_refus()
	await _le_decor()
	await _la_grande()
	await _le_coffre()
	await _retirer()
	await _rouvrir()
	await _fichier_abime()
	await _ailleurs()
	_auto.actif = false
	_nettoyer()
	print("\n=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _la_premiere() -> void:
	print("\n-- La maison déjà posée --")
	_verifier(_maisons().size() == 1, "une maison en place à l'ouverture")
	var maison: Node3D = _maisons()[0]
	var milieu: Vector3 = maison.get_meta("milieu")
	_verifier(Vector2(milieu.x - DEPART.x, milieu.z - DEPART.z).length() < 2.0, "à l'endroit voulu : %s" % milieu.snappedf(0.1))
	var fiche: Dictionary = _maquette().posees[0]
	var coins := [_sol(milieu.x - 6, milieu.z - 6), _sol(milieu.x + 6, milieu.z - 6), _sol(milieu.x + 6, milieu.z + 6), _sol(milieu.x - 6, milieu.z + 6)]
	_verifier(coins.all(func(c: Vector3) -> bool: return milieu.y - c.y > -0.5 and milieu.y - c.y < 3.0), "le plancher est au ras du terrain : %s" % [coins.map(func(c: Vector3) -> float: return snappedf(milieu.y - c.y, 0.1))])
	var portes := maison.find_children("*", "StaticBody3D", true, false).filter(func(n: Node) -> bool: return n.has_method("basculer"))
	_verifier(portes.size() == 1 and _coffre(maison) != null, "une porte, un coffre")
	# Entrer : on ouvre, on marche jusqu'au milieu.
	var dehors: Vector3 = portes[0].global_position + (portes[0].global_position - milieu) * Vector3(1, 0, 1) * 0.6
	_poser_heros(Vector3(dehors.x, _sol(dehors.x, dehors.z).y, dehors.z))
	await _images(20)
	_verifier(portes[0].basculer(), "la porte s'ouvre")
	await _images(60)
	var espace := _heros().get_world_3d().direct_space_state
	var yeux := milieu + Vector3.UP * 1.2
	var par_la_porte := espace.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(dehors.x, yeux.y, dehors.z), yeux, 1, [_heros().get_rid()]))
	_verifier(par_la_porte.is_empty(), "le passage est libre")
	var cote := yeux + ((dehors - milieu) * Vector3(1, 0, 1)).normalized().rotated(Vector3.UP, PI / 2.0) * 8.0
	_verifier(not espace.intersect_ray(PhysicsRayQueryParameters3D.create(cote, yeux, 1)).is_empty(), "les murs arrêtent")
	_poser_heros(milieu)
	await _images(40)
	_verifier(_heros().is_on_floor() and absf(_heros().global_position.y - milieu.y) < 0.2, "on tient debout dedans")
	_verifier(maison.find_children("*", "StaticBody3D", true, false).all(func(n: Node) -> bool: return not n.has_meta("place")),
		"la construction (H) ne peut pas prendre ses pièces")
	_verifier(fiche["par"] == "la maquette de départ" and not FileAccess.file_exists(POSEES), "rien n'est écrit tant que rien ne change")


func _reprendre_dedans() -> void:
	print("\n-- Quitter dans la maison, puis reprendre --")
	await _quitter_et_reprendre(1, _maisons()[0].get_meta("milieu"), "au rez-de-chaussée")


## Quitter ici, reprendre : la maison est à la même hauteur, le héros là où il était.
func _quitter_et_reprendre(numero: int, ici: Vector3, etage: String) -> void:
	_poser_heros(ici)
	await _images(40)
	var avant := _heros().global_position
	var haut: float = _maquette()._noeuds[numero].get_meta("milieu").y
	change_scene_to_file(Cartes.ACCUEIL)
	await _images(10)
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	while _heros() == null:
		await process_frame
	# Un ennemi à moins de 25 m renvoie au départ, sauf dans une maison fermée (_assez_loin,
	# #942). Sans cette règle, on l'écarte ici : c'est la maison qu'on regarde.
	var abri := get_first_node_in_group("retour_sur")
	if not abri.has_method("_assez_loin"):
		abri._reglages["ennemis_m"] = 0.0
	var dit := []
	var ecoute := func(ligne: String) -> void:
		if ligne.begins_with("[sécurité] posé"):
			dit.append(ligne)
	root.get_node("Debug").ligne_notee.connect(ecoute)
	await _images(120)
	root.get_node("Debug").ligne_notee.disconnect(ecoute)
	var apres: float = _maquette()._noeuds[numero].get_meta("milieu").y
	_verifier(absf(apres - haut) < 0.01, "%s : la maison est à la même hauteur (%.2f, puis %.2f)" % [etage, haut, apres])
	_verifier(_heros().global_position.distance_to(avant) < 0.3, "%s : le héros est là où il a quitté (%s, puis %s) %s" % [
		etage, avant.snappedf(0.01), _heros().global_position.snappedf(0.01), dit])


func _les_chemins() -> void:
	print("\n-- Les ennemis la contournent --")
	var milieu: Vector3 = _maisons()[0].get_meta("milieu")
	var nav := Navigation.pour(current_scene.get_node("Player"))
	for i in 900:
		await physics_frame
		if _maisons()[0]._attente < 0.0 and nav.est_a_jour():
			break
	var de := _sol(milieu.x - 9.0, milieu.z)
	var vers := _sol(milieu.x + 9.0, milieu.z)
	var route: PackedVector3Array = nav.chemin(de, vers)
	var cases: Array = _maquette()._cases(_maquette().posees[0])
	var traverse := false
	for i in route.size() - 1:
		for part in 11:
			traverse = traverse or Plan.case_de(route[i].lerp(route[i + 1], part / 10.0)) in cases
	_verifier(route.size() > 2 and not traverse and nav.mene_a(de, vers), "le chemin fait le tour (%d points)" % route.size())
	_verifier(not nav.mene_a(de, milieu), "aucun chemin n'y entre")


func _poser() -> void:
	print("\n-- /poser maison --")
	_poser_heros(_sol(26.6, 139.0))
	await _images(20)
	var pieces: int = root.get_node("Joueur").inventaire.compter("buche")
	var dit := Commandes.executer("/poser maison")
	print("        %s" % dit)
	var libre := ""
	for essai in [Vector2(-60, 140), Vector2(-100, 130), Vector2(-120, 90), Vector2(150, 150), Vector2(170, 90), Vector2(-150, 60), Vector2(60, 200), Vector2(-40, 190)]:
		if _maisons().size() >= 2:
			break
		libre = Commandes.executer("/poser maison x=%d z=%d angle=90" % [essai.x, essai.y])
		print("        (%d ; %d) : %s" % [essai.x, essai.y, libre])
	_verifier(_maisons().size() >= 2, "une seconde maison est posée")
	_verifier(root.get_node("Joueur").inventaire.compter("buche") == pieces, "rien n'est pris dans le sac")
	_verifier(FileAccess.file_exists(POSEES) and JSON.parse_string(FileAccess.get_file_as_string(POSEES))["posees"].size() == _maisons().size(), "écrit à côté de la sauvegarde")
	_verifier(not "maison" in root.get_node("Sauvegarde").compte, "la maison du joueur, dans sa sauvegarde, n'est pas touchée")
	# Par la porte de l'assistant : les mêmes règles, un résultat lisible.
	var depart: Vector3 = current_scene.get_node("SpawnPoint").global_position  # au sud, avec la marche vers le Nord
	var recus := {"modele": "Maisson", "x": depart.x, "z": depart.z, "angle": 0.0}
	_verifier(Commandes.refus_de("poser", recus) == "", "la porte connaît l'action")
	var reponse: Dictionary = await Commandes.appeler("poser", recus)
	_verifier(not reponse["ok"] and "départ" in reponse["texte"], "au départ, refusé, et la faute est comprise : %s" % reponse["texte"])


func _refus() -> void:
	print("\n-- Refus --")
	var avant := _maisons().size()
	for cas in [["/poser maison x=100 z=-105", "Impossible ici"], ["/poser maison x=90 z=0", "château"], ["/poser maison x=26.6 z=159", "déjà posé"], ["/poser dragon 0 100", "Je ne sais pas poser"],
			["/poser maison x=400 z=0", "va de"], ["/poser maison x=30", "x et z"]]:
		var dit := Commandes.executer(cas[0])
		_verifier(_maisons().size() == avant and cas[1] in dit, "%s : %s" % [cas[0], dit])
	var eau := ""
	for x in range(-220, 221, 10):
		for z in range(-220, 221, 10):
			if eau == "" and "eau" in _maquette()._terrain(_maquette()._cases({"modele": "maison", "x": float(x), "z": float(z)}))["refus"]:
				eau = Commandes.executer("/poser maison x=%d z=%d" % [x, z])
	_verifier(eau.begins_with("Impossible ici") and _maisons().size() == avant, "dans l'eau : %s" % eau)
	# Une pente, trouvée sur la carte : le refus la nomme.
	var pente := ""
	for x in range(-220, 221, 20):
		for z in range(-220, 221, 20):
			if pente == "" and "pente" in _maquette()._terrain(_maquette()._cases({"modele": "maison", "x": float(x), "z": float(z)}))["refus"]:
				pente = Commandes.executer("/poser maison x=%d z=%d" % [x, z])
	_verifier(pente.begins_with("Impossible ici") and _maisons().size() == avant, "en pente : %s" % pente)
	var milieu: Vector3 = _maisons()[-1].get_meta("milieu")
	_poser_heros(milieu)
	_verifier("dedans" in Commandes.executer("/retirer %d" % _maisons()[-1].get_meta("maquette")) and _maisons().size() == avant, "/retirer, le héros dedans : refusé")


func _le_decor() -> void:
	print("\n-- Le reste du décor --")
	_poser_heros(_sol(0.0, 0.0))
	await _images(5)
	var ici := Vector2(-60.0, 140.0)
	for essai in [Vector2(-60, 140), Vector2(-100, 130), Vector2(-120, 90), Vector2(150, 150), Vector2(170, 90), Vector2(-150, 60), Vector2(60, 200), Vector2(-40, 190)]:
		if _maquette()._modele("puits") != "" and Commandes.executer("/poser puits %d %d 0" % [essai.x, essai.y]).begins_with("Voilà"):
			ici = essai
			break
	var puits: Dictionary = _maquette().posees.back()
	_verifier(puits["modele"] == "puits", "un puits en %s" % ici)
	Commandes.executer("/retirer %d" % puits["id"])
	for nom: String in _maquette().reglages["modeles"]:
		if nom == "maison":
			continue
		var avant := _maisons().size()
		var dit := Commandes.executer("/poser %s %d %d 30" % [nom, ici.x, ici.y])
		if _maisons().size() == avant:
			# Trop grand pour cet endroit : refusé en clair, c'est permis.
			_verifier(dit.begins_with("Impossible ici : "), "%s : %s" % [nom, dit])
			continue
		var chose: Node3D = _maisons()[-1]
		await _images(2)
		var haut: float = chose.boite.end.y
		var de: Vector3 = chose.global_transform * Vector3(chose.boite.get_center().x, 0.0, chose.boite.get_center().z)
		var touches := 0
		for i in 16:
			var cote := Vector3.FORWARD.rotated(Vector3.UP, i * TAU / 16.0)
			for h in [0.4, 1.0]:
				var vers: Vector3 = de + Vector3.UP * float(h)
				touches += int(not _heros().get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(vers + cote * 25.0, vers, 5)).is_empty())
		_verifier(haut > 0.4 and haut < 60.0 and chose.boite.position.y > -3.0 and touches > 8, "%s : %.1f m de haut, solide (%d rayons sur 32)" % [nom, haut, touches])
		var nus := chose.find_children("*", "MeshInstance3D", true, false).filter(func(vue: MeshInstance3D) -> bool:
			var matiere: Material = vue.get_active_material(0) if vue.mesh != null else null
			return not matiere is ShaderMaterial and (not matiere is BaseMaterial3D or matiere.albedo_texture == null))
		_verifier(nus.is_empty(), "    habillé, rien de blanc %s" % [nus.map(func(vue: Node) -> String: return vue.name)])
		await _contourne(nom, chose)
		Commandes.executer("/retirer %d" % chose.get_meta("maquette"))
		await _images(1)
	print("\n-- Déplacer, tourner, agrandir --")
	Commandes.executer("/poser puits %d %d 10" % [ici.x, ici.y])
	var n: int = _maquette().posees.back()["id"]
	var dit := Commandes.executer("/tourner 45 %d" % n)
	_verifier(_maquette()._numero(n)["angle"] == 55, "/tourner 45 : %s" % dit)
	dit = Commandes.executer("/agrandir 1.5 %d" % n)
	_verifier(is_equal_approx(_maquette()._numero(n)["taille"], 1.5) and is_equal_approx(_maisons()[-1].scale.x, 1.5), "/agrandir 1.5 : %s" % dit)
	dit = Commandes.executer("/agrandir 5 %d" % n)
	_verifier(is_equal_approx(_maquette()._numero(n)["taille"], 2.0), "/agrandir 5 : ramené à sa limite, 2 (%s)" % dit)
	dit = Commandes.executer("/deplacer %d %d %d" % [n, ici.x + 6, ici.y])
	_verifier(is_equal_approx(_maquette()._numero(n)["x"], ici.x + 6.0) and _maisons().filter(func(m: Node) -> bool: return m.get_meta("maquette") == n).size() == 1, "/deplacer : %s" % dit)
	var avant: Dictionary = _maquette()._numero(n).duplicate()
	dit = Commandes.executer("/deplacer %d 90 0" % n)
	_verifier(dit.begins_with("Impossible") and _maquette()._numero(n) == avant and _maisons()[-1].get_child(1).collision_layer != 0, "déplacer dans le château : refusé, rien ne bouge, toujours solide (%s)" % dit)
	_verifier("garde sa taille" in Commandes.executer("/agrandir 2 1") or _maquette()._numero(1).get("modele") != "maison", "une maison garde sa taille")
	var reponse: Dictionary = await Commandes.appeler("poser_tourner", {"angle": 10.0, "numero": n})
	_verifier(reponse["ok"] and _maquette()._numero(n)["angle"] == 65, "par la porte aussi : %s" % reponse["texte"])
	_verifier(Commandes.refus_de("deplacer", {"numero": n}) == "" and not "poser_tourner" in Commandes.commencant_par("poser"), "la porte et le chat ont chacun la leur")
	# Quelqu'un à l'endroit voulu.
	var ennemi := Apparition.creer("squelette_guerrier")
	current_scene.add_child(ennemi)
	ennemi.set_physics_process(false)
	ennemi.global_position = _sol(ici.x - 6.0, ici.y) + Vector3.UP * 0.1
	await _images(3)
	dit = Commandes.executer("/poser rocher %d %d" % [ici.x - 6, ici.y])
	_verifier(dit.begins_with("Impossible ici"), "quelqu'un est là : %s" % dit)
	ennemi.queue_free()
	await _ouvrir()
	var gardee: Array = _maquette().posees.filter(func(f: Dictionary) -> bool: return f["modele"] == "puits")
	_verifier(gardee.size() == 1 and gardee[0]["angle"] == 65 and is_equal_approx(gardee[0]["taille"], 2.0) and is_equal_approx(gardee[0]["x"], ici.x + 6.0), "rouverte : le puits est là, tourné, agrandi, déplacé")
	Commandes.executer("/retirer %d" % gardee[0]["id"])


# Un ennemi qui veut passer de l'autre côté : son chemin ne traverse pas ce décor.
func _contourne(nom: String, chose: Node3D) -> void:
	var nav := Navigation.pour(current_scene.get_node("Player"))
	await _images(5)
	# En vrai temps : sans écran, les images filent, pas le calcul des chemins.
	var debut := Time.get_ticks_msec()
	while not nav.est_a_jour() and Time.get_ticks_msec() - debut < 60000:
		await process_frame
	var pret: bool = nav.est_a_jour()
	await _images(5)
	var milieu: Vector3 = chose.global_transform * chose.boite.get_center() if "boite" in chose else chose.get_meta("milieu")
	var loin: float = maxf(chose.boite.size.x, chose.boite.size.z) / 2.0 + 6.0 if "boite" in chose else 24.0
	var espace := _heros().get_world_3d().direct_space_state
	var traverse := 0
	var routes := 0
	for cote: Vector3 in [Vector3.RIGHT, Vector3.BACK]:
		var route: PackedVector3Array = nav.chemin(_sol(milieu.x - cote.x * loin, milieu.z - cote.z * loin), _sol(milieu.x + cote.x * loin, milieu.z + cote.z * loin))
		routes += int(route.size() > 1)
		for i in route.size() - 1:
			var touche := espace.intersect_ray(PhysicsRayQueryParameters3D.create(route[i] + Vector3.UP * 0.7, route[i + 1] + Vector3.UP * 0.7, 5))
			traverse += int(not touche.is_empty() and chose.is_ancestor_of(touche["collider"]))
	_verifier(pret and routes == 2 and traverse == 0, "    les ennemis le contournent (%d chemins, %d traversée(s), carte %s en %.1f s)" % [routes, traverse, "à jour" if pret else "PAS à jour", (Time.get_ticks_msec() - debut) / 1000.0])


func _la_grande() -> void:
	print("\n-- Une grande maison --")
	for cas in [["/poser maison 30 30", "à 24"], ["/poser maison 4 4", "de 8 à 24 m"], ["/poser maison 8 8 2", "escalier"], ["/poser maison 24 24 3", ""], ["/poser puits largeur=12 x=0 z=100", "pour une maison"]]:
		var avant := _maisons().size()
		var dit := Commandes.executer(cas[0])
		_verifier(_maisons().size() == avant and (cas[1] == "" or cas[1] in dit), "%s : %s" % [cas[0], dit])
	_verifier(ActionsEssai._lire_poser(PackedStringArray(["maison", "max"]), self) == {"modele": "maison", "largeur": "24", "profondeur": "24", "etages": "2"}
		and ActionsEssai._lire_poser(PackedStringArray(["grande", "maison"]), self).get("etages") == "2"
		and ActionsEssai._lire_poser(PackedStringArray(["puits", "26", "159", "90"]), self) == {"modele": "puits", "x": "26", "z": "159", "angle": "90"}, "« max », « grande maison », et la place d'un puits sont compris")
	for mesures: Array in [[16, 11, 1], [24, 24, 2], [13, 24, 2]]:
		for tour in ([0, 90, 180, 270] if mesures[0] == 13 else [0]):
			await _une_grande(mesures, tour)


func _une_grande(mesures: Array, tour: int) -> void:
	_poser_heros(_sol(0.0, 0.0))
	var posee := ""
	for essai in [Vector2(-60, 140), Vector2(-100, 130), Vector2(-120, 90), Vector2(150, 150), Vector2(170, 90), Vector2(-150, 60), Vector2(60, 200), Vector2(-40, 190), Vector2(-60, 180), Vector2(0, 200)]:
		posee = Commandes.executer("/poser maison %d %d %d x=%d z=%d angle=%d" % (mesures + [essai.x, essai.y, tour]))
		if posee.begins_with("Voilà"):
			break
	_verifier(posee.begins_with("Voilà"), "%s, angle %d : %s" % [mesures, tour, posee])
	if not posee.begins_with("Voilà"):
		return
	var maison: Node3D = _maisons()[-1]
	var milieu: Vector3 = maison.get_meta("milieu")
	await _images(5)
	var portes := maison.find_children("*", "StaticBody3D", true, false).filter(func(n: Node) -> bool: return n.has_method("basculer"))
	_verifier(portes.size() >= 2 and maison.etages.size() == mesures[2], "    %d portes, %d étage(s)" % [portes.size(), maison.etages.size()])
	var entree: Vector3 = portes[0].global_position + (milieu - portes[0].global_position).normalized() * 2.0
	_poser_heros(entree)
	await _images(40)
	_verifier(_heros().is_on_floor() and absf(_heros().global_position.y - milieu.y) < 0.3, "    on tient debout en bas")
	var coffre: Node3D = _coffre(maison)
	_verifier(Vector2(coffre.global_position.x - milieu.x, coffre.global_position.z - milieu.z).length() > 3.0 and _libre(coffre.global_position + Vector3.UP * 0.2, maison, coffre), "    le coffre est dans son coin, rien ne le traverse")
	if mesures[2] > 1:
		_monter_l_escalier(maison, milieu)
		_poser_heros(milieu + Vector3.UP * (maison.ETAGE_M + 0.1) + Vector3(0.7, 0, 0.7))
		await _images(40)
		_verifier(_heros().is_on_floor() and absf(_heros().global_position.y - milieu.y - maison.ETAGE_M) < 0.3, "    on tient debout en haut")
		_verifier("dedans" in Commandes.executer("/retirer %d" % maison.get_meta("maquette")), "    /retirer, le héros à l'étage : refusé")
	await _contourne("maison", maison)
	_poser_heros(_sol(0.0, 0.0))
	await _images(3)
	var fiche: Dictionary = _maquette().posees.back().duplicate()
	if mesures[0] == 24:
		await _quitter_et_reprendre(fiche["id"], entree, "    en bas")
		await _quitter_et_reprendre(fiche["id"], milieu + Vector3.UP * (GrandeMaison.ETAGE_M + 0.1) + Vector3(0.7, 0, 0.7), "    à l'étage")
		_verifier(absf(_heros().global_position.y - milieu.y - GrandeMaison.ETAGE_M) < 0.3, "    ni au rez-de-chaussée, ni sur le toit")
		_poser_heros(_sol(0.0, 0.0))
		await _ouvrir()
		var relue: Dictionary = _maquette().posees.back()
		_verifier(relue["largeur"] == fiche["largeur"] and relue["profondeur"] == fiche["profondeur"] and relue["etages"] == 2 and _maisons().size() == _maquette().posees.size(), "    rouverte : elle a gardé ses mesures")
	_verifier(Commandes.executer("/retirer %d" % fiche["id"]).begins_with("C'est retiré"), "    retirée")
	await _images(3)


# Le sol monte sans saut du pied de l'escalier au palier, et un corps y passe.
func _monter_l_escalier(maison: Node3D, milieu: Vector3) -> void:
	var tremie: Array = maison.etages[1].tremie
	var pied := Plan.centre(Plan.sol(tremie[2]))
	var tete := Plan.centre(Plan.sol(tremie[0]))
	var vers := (tete - pied).normalized()
	var avant := milieu.y
	var saut := 0.0
	var coince := 0
	var corps := CapsuleShape3D.new()
	corps.radius = 0.4
	corps.height = 1.7
	for i in 41:
		var ici := (pied - vers * 1.2).lerp(tete + vers * 0.5, i / 40.0)
		var touche := _heros().get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(
			Vector3(ici.x, avant + 1.2, ici.z), Vector3(ici.x, avant - 2.0, ici.z), 1, [_heros().get_rid()]))
		if touche.is_empty():
			saut = 99.0
			continue
		saut = maxf(saut, absf(touche["position"].y - avant))
		avant = touche["position"].y
		var demande := PhysicsShapeQueryParameters3D.new()
		demande.shape = corps
		demande.transform = Transform3D(Basis.IDENTITY, Vector3(ici.x, avant + 0.3 + 0.85, ici.z))
		demande.collision_mask = 1
		demande.exclude = [_heros().get_rid()]
		coince += int(not _heros().get_world_3d().direct_space_state.intersect_shape(demande, 1).is_empty())
	_verifier(saut < 0.35 and coince == 0 and absf(avant - milieu.y - maison.ETAGE_M) < 0.1, "    l'escalier se monte (plus grande marche %.2f m, coincé %d fois sur 41, arrivée à %.2f m)" % [saut, coince, avant - milieu.y])
	# Du palier, on tourne et on entre à l'étage.
	var dedans := (milieu - tete) * Vector3(1, 0, 1)
	var cote := dedans - vers * dedans.dot(vers)
	var libre := 0
	for i in 21:
		var ici := tete + vers * 0.5 + cote.normalized() * 3.0 * (i / 20.0)
		var touche := _heros().get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(
			Vector3(ici.x, avant + 1.2, ici.z), Vector3(ici.x, avant - 1.0, ici.z), 1, [_heros().get_rid()]))
		var demande := PhysicsShapeQueryParameters3D.new()
		demande.shape = corps
		demande.transform = Transform3D(Basis.IDENTITY, Vector3(ici.x, avant + 0.3 + 0.85, ici.z))
		demande.collision_mask = 1
		demande.exclude = [_heros().get_rid()]
		libre += int(not touche.is_empty() and absf(touche["position"].y - avant) < 0.15 and _heros().get_world_3d().direct_space_state.intersect_shape(demande, 1).is_empty())
	_verifier(libre == 21, "    du palier, on entre à l'étage (%d pas libres sur 21)" % libre)


func _libre(point: Vector3, _maison: Node3D, coffre: Node3D) -> bool:
	var boite := BoxShape3D.new()
	boite.size = Vector3(1.2, 0.6, 0.8)
	var demande := PhysicsShapeQueryParameters3D.new()
	demande.shape = boite
	demande.transform = Transform3D(coffre.global_basis.orthonormalized(), point + Vector3.UP * 0.4)
	demande.collision_mask = 1
	demande.exclude = [coffre.get_rid()]
	return _heros().get_world_3d().direct_space_state.intersect_shape(demande, 2).is_empty()


func _le_coffre() -> void:
	print("\n-- Le coffre ne perd rien --")
	_auto.coffre.ajouter("potion_vie", 7)
	var maison: Node3D = _maisons()[-1]
	var milieu: Vector3 = maison.get_meta("milieu")
	_verifier(_coffre(maison).fenetre != null and _auto.coffre.compter("potion_vie") == 7, "c'est le coffre personnel : 7 potions")
	# Le héros devant, trois ennemis contre les murs, pendant dix secondes.
	_poser_heros(milieu)
	root.get_node("Joueur").personnage.gagner_niveaux(40)
	for i in 3:
		var ennemi := Apparition.creer("squelette_guerrier")
		current_scene.add_child(ennemi)
		var ici := _sol(milieu.x + 7.0, milieu.z - 3.0 + 3.0 * i)
		ennemi.global_position = ici + Vector3.UP * 0.1
		ennemi.set_meta("du_test", true)
	await _images(600)
	_verifier(is_instance_valid(maison) and maison.plan.pieces.size() == 30 and is_instance_valid(_coffre(maison)),
		"attaquée dix secondes : ses %d pièces et son coffre sont là" % maison.plan.pieces.size())
	_verifier(not maison.get("attaque") is Object, "rien ne la relie à ce qui casse les maisons")
	for ennemi in get_nodes_in_group("ennemis"):
		if ennemi.has_meta("du_test"):
			ennemi.queue_free()
	_poser_heros(_sol(0.0, 0.0))
	await _images(5)
	Commandes.executer("/retirer %d" % maison.get_meta("maquette"))
	_verifier(not is_instance_valid(maison) and _auto.coffre.compter("potion_vie") == 7, "retirée : les 7 potions sont toujours au coffre")
	var autre: Node = current_scene.get_node("Essais/CoffrePersonnel")
	_verifier(autre != null, "le coffre du château aussi")


func _retirer() -> void:
	print("\n-- /retirer --")
	var construction: Node = current_scene.get_node("Construction")
	construction.maison.plan.pieces[Plan.sol(Vector2i(-20, 30))] = {"piece": "sol", "tour": 0, "y": 5.0, "bas": 4.0}
	while not _maisons().is_empty():
		var reste := _maisons().size()
		var dit := Commandes.executer("/retirer")
		_verifier(_maisons().size() == reste - 1, dit)
		if _maisons().size() == reste:
			break
	_verifier(Commandes.executer("/retirer").begins_with("Rien à retirer") and construction.maison.plan.pieces.size() == 1, "la maison du joueur ne se retire pas")
	construction.maison.plan.pieces.clear()
	await _images(5)


func _rouvrir() -> void:
	print("\n-- La fois d'après --")
	await _ouvrir()
	_verifier(_maisons().is_empty(), "retirée, la maison de départ ne revient pas")
	_poser_heros(_sol(0.0, 0.0))
	var dit := Commandes.executer("/poser maison x=26.6 z=159 angle=90")
	_verifier(_maisons().size() == 1 and _maquette().posees[0]["angle"] == 90, "reposée : %s" % dit)
	await _ouvrir()
	_verifier(_maisons().size() == 1 and _maquette().posees[0]["angle"] == 90, "elle est encore là, tournée pareil")


func _fichier_abime() -> void:
	print("\n-- Fichier abîmé ou absent --")
	for texte in ["{pas du json", "[]", '{"posees": 3}']:
		var fichier := FileAccess.open(POSEES, FileAccess.WRITE)
		fichier.store_string(texte)
		fichier.close()
		await _ouvrir()
		_verifier(_heros() != null and _maisons().size() == 1 and _maquette().posees[0]["angle"] == 180, "« %s » : le jeu s'ouvre, la maquette repart du début" % texte)
	_verifier(Array(DirAccess.get_files_at("user://")).any(func(f: String) -> bool: return f.begins_with("test_maquette_maquette.json.abime-")), "l'abîmé est mis de côté")
	var fichier := FileAccess.open(POSEES, FileAccess.WRITE)
	fichier.store_string(JSON.stringify({"depart_vu": ["maison_sud"], "posees": [{"modele": "res://scenes/main.tscn", "x": 0, "z": 0, "angle": 0}, 12,
		{"modele": "maison", "x": "la", "z": 0, "angle": 0}, {"modele": "maison", "x": 26.6, "z": 159.0, "angle": 0}]}))
	fichier.close()
	await _ouvrir()
	_verifier(_maisons().size() == 1, "les lignes fausses, ou hors de la liste, sont laissées de côté")
	DirAccess.remove_absolute(POSEES)


func _ailleurs() -> void:
	print("\n-- Ailleurs --")
	for carte in ["jeanzantest", "jeu"]:
		await _ouvrir(carte)
		_verifier(_maquette() == null, "%s : rien de posé, aucun système" % carte)
