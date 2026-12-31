extends SceneTree
## =============================================================================
## tour.gd — Le tour en photos : la carte telle qu'on la voit, et ses fenêtres
## =============================================================================
##   godot --path . --resolution 960x540 -s res://outils/plus_de_cartoon/tour.gd -- <quoi> <dossier>
## <quoi> : lieux, gens, fenetres, siege, sorts, boutiques, accueil, garm, gobelin, dome, torches ou monde "/commande". Le dessin est coupé entre deux photos.

var _dossier := ""
var _camera: Camera3D
var _nb := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	var args := OS.get_cmdline_user_args()
	_dossier = args[1]
	DirAccess.make_dir_recursive_absolute(_dossier)
	RenderingServer.render_loop_enabled = false
	seed(1)
	root.get_node("Sauvegarde").actif = false
	Catalogue.choisir_reglages("essai")
	var scenes := {"siege": "res://scenes/mondes/grand_siege.tscn", "accueil": "res://scenes/accueil.tscn",
		"garm": "res://scenes/mondes/cour_de_garm.tscn"}
	change_scene_to_file(scenes.get(args[0], "res://scenes/essai.tscn"))
	for i in 1500:
		await process_frame
		if current_scene != null and current_scene.is_node_ready() and i > 60:
			break
	await _images(240)
	if args[0] == "accueil":
		await _accueil()
		quit()
		return
	root.get_node("Joueur").personnage.definir_niveau(60)
	root.get_node("Joueur").personnage.invulnerable = true
	_camera = Camera3D.new()
	_camera.fov = 60.0
	current_scene.add_child(_camera)
	print("OUVERTE ", args[0])
	match args[0]:
		"lieux": await _lieux()
		"gens": await _gens()
		"fenetres": await _fenetres()
		"siege": await _siege()
		"sorts": await _sorts()
		"boutiques": await _boutiques()
		"garm": await _autour("garm")
		"gobelin": await _gobelin()
		"monde": await _monde(args[2])
		"dome": await _dome()
		"torches": await _torches()
	print("TOUR %s : %d photos" % [args[0], _nb])
	quit()


func _lieux() -> void:
	_cacher_l_interface()
	var depart: Vector3 = current_scene.get_node("SpawnPoint").global_position
	for i in 4:
		await _photo_de("depart_%d" % i, depart + Vector3(0, 2.2, 0), depart + Vector3(sin(i * PI / 2), 0.12, cos(i * PI / 2)) * 10.0)
	for pere in ["Essais", "Chateau", "Essais/Marche", "Essais/MaitreDArmes", "Essais/Ambiance/Dome"]:
		var noeud := current_scene.get_node_or_null(pere)
		if noeud == null:
			continue
		for enfant: Node in noeud.get_children():
			if enfant is Node3D and enfant.is_visible_in_tree():
				await _cadrer(pere.get_file() + "-" + str(enfant.name), enfant)


func _gens() -> void:
	_cacher_l_interface()
	for pnj: Node in get_nodes_in_group("pnjs") + current_scene.get_node("Pnjs").get_children():
		if pnj is Node3D:
			await _cadrer("pnj-" + str(pnj.name), pnj)
	var heros: Node3D = current_scene.get_node("Player")
	heros.global_position = Vector3(30, 0.1, 0)
	await _images(30)
	await _cadrer("heros", heros)
	for fiche: Dictionary in Catalogue.lister_pnjs():
		var corps: Node = load("res://scripts/apparition.gd").creer(fiche["id"])
		if corps == null:
			continue
		corps.set_meta("poste_bulle", true)
		corps.position = heros.global_position + Vector3(0, 0.3, 7)
		current_scene.add_child(corps)
		await _images(20)
		if is_instance_valid(corps):
			await _cadrer("ennemi-" + fiche["id"], corps)
			corps.queue_free()
		await _images(2)


func _fenetres() -> void:
	var joueur := root.get_node("Joueur")
	for objet: Dictionary in Catalogue.lister_objets():
		joueur.inventaire.ajouter(objet["id"], 1)
	var hud := current_scene.get_node("Hud")
	_camera.queue_free()
	await _images(10)
	await _prendre("ecran")
	for nom in ["panneau_sac", "panneau_profil", "panneau_journal", "panneau_talents"]:
		if hud.get(nom) == null:
			print("sans ", nom)
			continue
		hud._basculer_panneau(hud.get(nom))
		await _images(8)
		await _prendre(nom)
		hud._basculer_panneau(hud.get(nom))
	current_scene.get_node("Carte").ouvrir()
	await _images(8)
	await _prendre("carte")
	current_scene.get_node("Carte").basculer()
	for noeud: Node in root.find_children("*", "", true, false):
		if not is_instance_valid(noeud) or noeud.get_script() == null:
			continue
		var script: String = noeud.get_script().resource_path.get_file().get_basename()
		if script.begins_with("fenetre_") and noeud.has_method("ouvrir"):
			var arguments: int = noeud.get_method_argument_count("ouvrir")
			for pnj: Variant in (["seul"] if arguments == 0 else _vendeurs(script)):
				if arguments == 0:
					noeud.ouvrir()
				else:
					noeud.ouvrir(pnj)
				await _images(8)
				await _prendre("%s-%s" % [script, pnj.name if pnj is Node else ""])
				if noeud.has_method("fermer"):
					noeud.fermer()
				paused = false
				await _images(3)
	for script in ["panneau_f1", "panneau_essais"]:
		for noeud: Node in root.find_children("*", "", true, false):
			if noeud.get_script() != null and noeud.get_script().resource_path.get_file() == script + ".gd":
				noeud.basculer()
				await _images(8)
				await _prendre(script)
				noeud.basculer()
				break
	var pause := InputEventAction.new()
	pause.action = "pause"
	pause.pressed = true
	Input.parse_input_event(pause)
	await _images(8)
	await _prendre("menu_pause")


func _vendeurs(script: String) -> Array:
	if script == "fenetre_montreur":
		return [current_scene.find_child("Montreur", true, false)]
	if script == "fenetre_enchanteresse":
		return [current_scene.get_node("Essais/Enchanteresse")]
	if script == "fenetre_marchand":
		return ["Gaspard", "Isaure", "Thibault"].map(func(n: String) -> Node: return current_scene.find_child(n, true, false)).filter(func(n: Node) -> bool: return n != null)
	return []


func _siege() -> void:
	_cacher_l_interface()
	var moments: Dictionary = current_scene.nuit.reglages["moments"]
	for nom: String in ["attente", "echelles", "belier", "breche", "porte", "charge"]:
		current_scene.nuit.aller_au_moment(PackedStringArray([nom]))
		await _images(420)
		_cacher_l_interface()
		var ou := Vector3(moments[nom]["ou"][0], moments[nom]["ou"][1], moments[nom]["ou"][2])
		for i in 4:
			var cap := Vector3(sin(i * PI / 2), -0.1, cos(i * PI / 2))
			await _photo_de("siege-%s-%d" % [nom, i], ou + Vector3(0, 2.4, 0), ou + Vector3(0, 2.4, 0) + cap * 10.0)


func _accueil() -> void:
	_dire_les_anciens("accueil")
	await _prendre("accueil")
	for bouton: Button in root.find_children("*", "Button", true, false):
		print("bouton de l'accueil : ", bouton.name, " « ", bouton.text, " »")


func _boutiques() -> void:
	var heros: Node3D = current_scene.get_node("Player")
	for objet: Dictionary in Catalogue.lister_objets():
		root.get_node("Joueur").inventaire.ajouter(objet["id"], 1)
	_camera.queue_free()
	for cas: Array in [["fenetre_marchand", "Gaspard"], ["fenetre_marchand", "Isaure"], ["fenetre_marchand", "Thibault"],
			["fenetre_enchanteresse", "Melusine"], ["fenetre_montreur", "Montreur"]]:
		var pnj: Node3D = current_scene.find_child(cas[1], true, false)
		var fenetre: Node = null
		for noeud: Node in root.find_children("*", "", true, false):
			if noeud.get_script() != null and noeud.get_script().resource_path.get_file() == cas[0] + ".gd":
				fenetre = noeud
		if cas[0] == "fenetre_marchand":
			fenetre = current_scene.get_node("Boutique")
		if pnj == null or fenetre == null:
			print("introuvable : ", cas, pnj, fenetre)
			continue
		heros.global_position = pnj.global_position + pnj.global_basis.z.normalized() * 1.6 + Vector3.UP * 0.2
		await _images(20)
		fenetre.ouvrir(pnj)
		await _images(40)
		_dire_les_anciens("%s-%s" % cas)
		await _prendre("%s-%s" % cas)
		fenetre.fermer()
		paused = false
		await _images(5)
	for noeud: Node in root.find_children("*", "", true, false):
		if noeud.get_script() != null and noeud.get_script().resource_path.get_file() == "menu_pause.gd":
			print("menu : ", noeud.get_path(), noeud.get_method_list().map(func(m: Dictionary) -> String: return m["name"]).filter(func(m: String) -> bool: return "ouvr" in m or "bascul" in m))
			noeud.ouvrir() if noeud.has_method("ouvrir") else (noeud.basculer() if noeud.has_method("basculer") else null)
			await _images(10)
			_dire_les_anciens("menu_pause")
			await _prendre("menu_pause")
	paused = false


# Le gobelin voleur et son sac : l'ancien, puis celui des données, de dos et de profil.
func _gobelin() -> void:
	_cacher_l_interface()
	var ici := Vector3(30, 0.1, 0)
	current_scene.get_node("Player").global_position = ici + Vector3(0, 0, 14)
	var lampe := OmniLight3D.new()
	lampe.position = ici + Vector3(1.5, 3.0, -2.5)
	lampe.light_energy = 3.0
	lampe.omni_range = 9.0
	current_scene.add_child(lampe)
	for ancien: bool in [true, false]:
		var gobelin: CharacterBody3D = load("res://scripts/apparition.gd").creer("gobelin_voleur")
		gobelin.set_meta("poste_bulle", true)
		gobelin.position = ici
		current_scene.add_child(gobelin)
		await _images(20)
		var signes: Node3D = load("res://scripts/signes_voleur.gd").new()
		signes._voleur = gobelin
		gobelin.add_child(signes)
		if ancien:
			gobelin.donnees["voleur"] = gobelin.donnees["voleur"].merged({"sac": "res://assets/quaternius/marchands/sac_a_dos.glb"}, true)
		signes._charger_le_sac()
		if ancien:
			signes._vieillir(signes._sac)
		await _images(4)
		gobelin.process_mode = Node.PROCESS_MODE_DISABLED
		var but: Vector3 = signes._sac.global_position
		var dos: Vector3 = (but - gobelin.global_position) * Vector3(1, 0, 1)
		dos = dos.normalized() if dos.length() > 0.05 else -gobelin.global_basis.z
		for tour in [0.4, 1.3]:
			await _photo_de("gobelin-%s-%.1f" % ["avant" if ancien else "apres", tour], but + dos.rotated(Vector3.UP, tour) * 1.7 + Vector3.UP * 0.35, but)
		gobelin.queue_free()
		await _images(3)


# Plusieurs commandes à la suite : « /lieu lac ; /poser maison ».
func _monde(commande: String) -> void:
	var commandes: GDScript = load("res://scripts/commandes_terminal.gd")
	for une: String in commande.split(";", false):
		print("commande : ", une.strip_edges(), " -> ", commandes.executer(une.strip_edges()))
		await _images(300)
	await _images(600)
	var nom := commande.get_slice(";", commande.count(";")).strip_edges()
	await _autour(nom.trim_prefix("/").replace(" ", "-").validate_filename())


func _autour(nom: String) -> void:
	_dire_les_anciens(nom)
	_cacher_l_interface()
	var heros: Node3D = get_first_node_in_group("joueur")
	if not is_instance_valid(_camera):
		_camera = Camera3D.new()
		current_scene.add_child(_camera)
	var tete := heros.global_position + Vector3(0, 2.4, 0)
	for i in 3:  # trois vues suffisent
		var cap := Vector3(sin(i * TAU / 3), -0.05, cos(i * TAU / 3))
		await _photo_de("%s-%d" % [nom, i], tete - cap * 3.0, tete + cap * 10.0)
		_dire_les_anciens(nom)


# De nuit : la torche qu'on tient, de près et à hauteur d'homme, puis les cailloux que soulève l'orage.
func _torches() -> void:
	print("commande : /nuit -> ", load("res://scripts/commandes_terminal.gd").executer("/nuit"))
	await _images(300)
	_cacher_l_interface()
	var heros: Node3D = get_first_node_in_group("joueur")
	var ici := heros.global_position + heros.global_basis.z * -2.5  # le sol, mesuré là où il est
	var torche: Node3D = load("res://scripts/lieux/feux/torche.gd").new()
	current_scene.add_child(torche)
	torche.global_position = ici + Vector3(0, 0.75, 0)
	torche.rotation_degrees.z = 12.0
	torche.montrer(true)
	RenderingServer.render_loop_enabled = true  # la flamme ne vit que si l'on dessine
	await _images(90)
	RenderingServer.render_loop_enabled = false
	await _photo_de("torche-pres", ici + Vector3(0.7, 1.45, 0.7), ici + Vector3(0, 1.2, 0))
	await _photo_de("torche-loin", ici + Vector3(2.2, 1.7, 2.2), ici + Vector3(0, 1.0, 0))
	torche.queue_free()
	for noeud: Node in root.find_children("*", "Node3D", true, false):
		if noeud.get_script() != null and noeud.get_script().resource_path.ends_with("cercle_des_orages.gd") and noeud.get("_cailloux") != null:
			var cailloux: CPUParticles3D = noeud.get("_cailloux")
			cailloux.global_position = ici
			cailloux.emission_sphere_radius = 0.8  # pour la photo : tous près de l'appareil
			cailloux.emitting = true
			RenderingServer.render_loop_enabled = true
			await _images(50)
			RenderingServer.render_loop_enabled = false
			await _photo_de("cailloux-orage", ici + Vector3(1.1, 0.7, 1.1), ici + Vector3(0, 0.5, 0))
			return
	print("pas de cercle des orages chargé : pas de photo des cailloux")


# Dans une tour du dôme : trois torches des murs, vues de face.
func _dome() -> void:
	_cacher_l_interface()
	var tour: Node3D = null
	for noeud: Node in root.find_children("*", "Node3D", true, false):
		if noeud.scene_file_path == "res://scenes/tour_du_dome.tscn":
			tour = noeud
			break
	if tour == null:
		print("introuvable : tour du dôme")
		return
	for nom: String in ["TorcheSalle", "TorcheTour1", "TorcheTour3"]:
		var torche: Node3D = tour.get_node("Salle/Decor/" + nom)
		print("torche ", nom, " : ", torche.scene_file_path, " visible ", torche.is_visible_in_tree())
		var ici := torche.global_position + torche.global_basis.z.normalized() * 2.2 + Vector3.UP * 0.4
		get_first_node_in_group("joueur").global_position = ici - Vector3.UP * 1.5
		await _images(10)
		await _photo_de("dome-" + nom, ici, torche.global_position)
	_dire_les_anciens("dome")


func _dire_les_anciens(ou: String) -> void:
	var trouves: Dictionary = load("res://scripts/anciens_affiches.gd").chercher(root)
	for chemin: String in trouves:
		if not chemin.begins_with("res://assets/icones/objets/"):
			print("ANCIEN ", ou, " : ", chemin, " <- ", trouves[chemin])


# Chaque sort du héros sur un squelette, peu après le départ puis à l'arrivée.
func _sorts() -> void:
	_cacher_l_interface()
	var heros: CharacterBody3D = current_scene.get_node("Player")
	var donnees := root.get_node("Joueur")
	var combat: Node = heros.get_node("CombatJoueur")
	for sort: Dictionary in Catalogue.lister_capacites():
		heros.global_position = Vector3(30, 0.1, 0)
		var arme := "epee"
		for essai: String in ["epee", "arc", "baton", "dague", "hache", "arbalete"]:
			donnees.equiper("arme", essai)
			await _images(6)
			var cible: CharacterBody3D = load("res://scripts/apparition.gd").creer("squelette_guerrier")
			cible.set_meta("poste_bulle", true)
			cible.position = heros.global_position + Vector3(0, 0.3, 6)
			current_scene.add_child(cible)
			await _images(12)
			donnees.personnage.restaurer_tout()
			combat._recharges.clear()
			arme = essai
			var parti: bool = combat.lancer(sort["id"])
			if parti:
				for temps: int in [14, 30, 50]:
					await _images(temps)
					await _photo_de("%s-%s-%d" % [sort["id"], arme, temps], heros.global_position + Vector3(7, 3, 1), heros.global_position + Vector3(0, 1.2, 3.5))
			if is_instance_valid(cible):
				cible.queue_free()
			await _images(30)
			if parti:
				break
		if arme == "arbalete":
			print("pas parti ou dernier essai : ", sort["id"])


func _cacher_l_interface() -> void:
	for couche: Node in root.find_children("*", "CanvasLayer", true, false):
		couche.visible = false


# De trois quarts, du premier côté d'où rien ne cache la chose.
func _cadrer(nom: String, noeud: Node3D) -> void:
	var boite := AABB(noeud.global_position, Vector3.ZERO)
	for m: GeometryInstance3D in noeud.find_children("*", "GeometryInstance3D", true, false):
		if m.is_visible_in_tree() and m.layers != 0 and not m is GPUParticles3D and not m is CPUParticles3D:
			boite = boite.merge(m.global_transform * m.get_aabb())
	if not noeud.find_children("*", "Skeleton3D", true, false).is_empty() and boite.size.length() > 60.0:
		boite = AABB(noeud.global_position - Vector3(2, 0, 2), Vector3(4, 4, 4))
	if boite.size.length() < 0.05 or boite.size.length() > 260.0:
		return
	var centre := boite.get_center()
	var recul := maxf(boite.size.length() * 0.95, 1.6)
	var espace: PhysicsDirectSpaceState3D = current_scene.get_world_3d().direct_space_state
	var face := noeud.global_basis.z.normalized()
	var choix := centre + (face + Vector3(0, 0.35, 0)).normalized() * recul
	for i in 8:
		var cote := face.rotated(Vector3.UP, i * PI / 4.0 + 0.5)
		var ici := centre + (cote + Vector3(0, 0.35, 0)).normalized() * recul
		var rayon := PhysicsRayQueryParameters3D.create(ici, centre + (ici - centre).normalized() * boite.size.length() * 0.5)
		if espace.intersect_ray(rayon).is_empty():
			choix = ici
			break
	await _photo_de(nom, choix, centre)


func _photo_de(nom: String, ici: Vector3, vise: Vector3) -> void:
	_camera.look_at_from_position(ici, vise)
	_camera.make_current()
	await _prendre(nom)


func _prendre(nom: String) -> void:
	RenderingServer.render_loop_enabled = true
	await _images(2)
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	RenderingServer.render_loop_enabled = false
	image.resize(640, 360, Image.INTERPOLATE_LANCZOS)
	image.save_jpg(_dossier.path_join("%03d-%s.jpg" % [_nb, nom.validate_filename()]), 0.8)
	_nb += 1


func _images(nombre: int) -> void:
	for i in nombre:
		await process_frame
