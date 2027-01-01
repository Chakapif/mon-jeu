extends SceneTree
## Squelettes et draugrs réalistes, dans la vraie carte d'essai : photos (jour, nuit, de près, à 20 m)
## et images par seconde avec vingt à l'écran, nouveaux corps puis anciens. Photos dans
## photos_squelettes/. Lancé par FILM_SANS_VIDEO=1 filmer <copie> squelettes-photos ; « -- --lent » sans
## carte graphique : ne dessine que les photos, ne mesure rien ; « --silhouette=<fichier.glb> » : un homme
## de 1,80 m à côté d'eux, sur la photo de groupe ; « --compte » : vingt à l'écran, de 8 à 22 m, combien de
## triangles et de dessins, et la version simple à côté de la détaillée (marche aussi sans carte graphique) ;
## « --lent --seigneur » : les trois coups du seigneur draugr, contre le héros ; « --lent --charge » : sa charge,
## lancée (le signe doré), sur le héros (l'impact), puis parée (il chancelle).
const DOSSIER := "res://photos_squelettes/"
const MODELES := "res://assets/creatures/squelettes/"
const Etourdissement := preload("res://scripts/etourdissement.gd")
const CINQ := ["squelette_bretteur", "squelette_hache", "squelette_guerrier", "squelette_arbaletrier", "squelette_mage_feu"]
const MUR := [Vector3(90.0, 0, 35.5), Vector3(0, 0, 1)]  # milieu du groupe, côté de l'appareil

var _carte: Node3D
var _joueur: CharacterBody3D
var _cam: Camera3D
var _tous := {}
var _origine: Vector3
var _avant: Vector3
var _droite: Vector3
var _lent := OS.get_cmdline_user_args().has("--lent")


# Un homme de 1,80 m, gris, pour l'échelle : seulement si on donne son fichier.
func _silhouette(ici: Vector3) -> Node3D:
	for mot in OS.get_cmdline_user_args():
		if not mot.begins_with("--silhouette="):
			continue
		var document := GLTFDocument.new()
		var etat := GLTFState.new()
		if document.append_from_file(mot.get_slice("=", 1), etat) != OK:
			return null
		var homme: Node3D = document.generate_scene(etat)
		var gris := StandardMaterial3D.new()
		gris.albedo_color = Color(0.16, 0.16, 0.17)
		for m: MeshInstance3D in homme.find_children("*", "MeshInstance3D", true, false):
			m.material_override = gris
		_carte.add_child(homme)
		homme.global_position = ici
		homme.look_at(ici - _avant, Vector3.UP)
		return homme
	return null


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	seed(5)
	Engine.max_fps = 0
	RenderingServer.render_loop_enabled = not _lent
	Catalogue.choisir_reglages("essai")
	for nom in ["vagues", "terminal", "tout_perdu_a_la_mort", "quete_refaite_a_la_mort"]:
		Catalogue.forcer_systeme(nom, false)
	change_scene_to_file(load("res://scripts/cartes.gd").CARTES["essai"]["scene"])
	for i in 900:
		await process_frame
		if i > 10 and current_scene != null and current_scene.is_node_ready():
			break
	_carte = current_scene
	_joueur = _carte.get_node("Player")
	_joueur.get_node("StatsVitales").invincible = true
	print("FILM debut %d" % Engine.get_process_frames())
	for i in 120:
		await physics_frame
	await process_frame  # jamais pendant le calcul de la physique
	for e in get_nodes_in_group("ennemis"):
		e.queue_free()
	for poste in get_nodes_in_group("postes_ennemis"):
		poste.set_physics_process(false)
	await process_frame
	print("[%s] squelettes réalistes allumés" % ("OK" if Catalogue.systeme_actif("squelettes_realistes") else "ECHEC"))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DOSSIER))
	for calque: CanvasLayer in _carte.find_children("*", "CanvasLayer", true, false):
		calque.visible = false
	for genre in ["Sprite3D", "Label3D"]:
		for repere: Node3D in _carte.find_children("*", genre, true, false):
			repere.visible = false
	_cam = Camera3D.new()
	_cam.far = 900.0
	_carte.add_child(_cam)
	_cam.make_current()
	_origine = MUR[0]
	_avant = MUR[1]
	_droite = Vector3.UP.cross(_avant)
	_joueur.global_position = _place(0.0, 24.0) + Vector3.UP * 0.05
	_joueur.set_physics_process(false)
	if OS.get_cmdline_user_args().has("--compte"):
		RenderingServer.render_loop_enabled = true
		await _compter()
		print("[OK] compte fini")
		quit()
		return
	if OS.get_cmdline_user_args().has("--charge"):
		await _charge_du_seigneur()
		print("[OK] charge finie")
		quit()
		return
	if OS.get_cmdline_user_args().has("--seigneur"):
		await _coups_du_seigneur()
		print("[OK] seigneur fini")
		quit()
		return
	_ajouter("photo_brute", "brute-draugr", 0.6)
	_ajouter("photo_chef", "chef-draugr", 1.0)
	var x := -5.4
	for cas in [[CINQ[0], 0.0], [CINQ[1], 1.35], [CINQ[2], 1.35], [CINQ[3], 1.35], [CINQ[4], 1.6], ["photo_brute", 1.9], ["photo_chef", 1.9]]:
		x += cas[1]
		_tous[cas[0]] = _creer(cas[0], _place(x, 0.0))
	await _attendre(60)
	var homme := _silhouette(_place(-6.9, 0.0))
	await _photo("jour-sept", _place(-1.1, 0.0) + Vector3.UP * 1.45, Vector3(0, 0.3, 9.9), 40.0)
	if homme != null:
		homme.queue_free()
	for cas in [[CINQ[0], "epee", 1.0, -0.15], [CINQ[1], "hache", 1.0, -0.15], [CINQ[3], "archer", 2.4, -0.5], [CINQ[4], "mage", 2.7, -0.45], ["photo_brute", "brute", 1.9, -0.4], ["photo_brute", "brute-mains", 1.5, -1.15]]:
		await _photo("pres-" + cas[1], _tete(_tous[cas[0]]) + Vector3.UP * cas[3], Vector3(0.32, 0.04, 1.0).normalized() * cas[2] * 1.35, 40.0)
	for id: String in _tous:   # en course, tous ensemble : le tissu, la fumée, la posture
		_geste(_tous[id], "Running_B")
	for i in 40:
		for id: String in _tous:
			_tous[id].global_position += _avant * 5.0 / 60.0
		await process_frame
	await _photo("course", _place(-0.6, 3.3) + Vector3.UP * 1.3, Vector3(5.5, 0.5, 8.0), 40.0)
	for cas in [[CINQ[0], "1H_Melee_Attack_Chop"], [CINQ[1], "1H_Melee_Attack_Slice_Diagonal"], [CINQ[2], "Blocking"], [CINQ[3], "Ranged_Bow_Aiming_Idle"], [CINQ[4], "Spellcast_Raise"], ["photo_brute", "2H_Melee_Attack_Chop"], ["photo_chef", "2H_Melee_Attack_Slice"]]:
		_geste(_tous[cas[0]], cas[1])
	await _attendre(16)
	await _photo("coups", _place(-0.6, 3.3) + Vector3.UP * 1.45, Vector3(0, 0.3, 9.0), 40.0)
	await _photo("jour-20m", _place(-0.6, 3.3) + Vector3.UP * 1.3, Vector3(1.5, 2.2, 20.0), 70.0)  # la distance d'un tireur
	_nuit()
	var rang := 0
	for id: String in _tous:
		var e: Node3D = _tous[id]
		e.visible = id in CINQ
		if e.visible:
			e.global_position = _place((rang - 2) * 1.9, 0.0) + Vector3.UP * 0.03
			e.lecteur.play("ennemi/" + e.anim_repos if e.lecteur.has_animation("ennemi/" + e.anim_repos) else e.anim_repos)
			rang += 1
	await _attendre(150)  # le temps que l'ancienne fumée retombe
	await _photo("nuit-20m", _place(0.0, 0.0) + Vector3.UP * 1.3, Vector3(1.5, 2.2, 20.0), 70.0)
	await _photo("nuit-20m-zoom", _place(0.0, 0.0) + Vector3.UP * 1.1, Vector3(1.5, 2.2, 20.0), 24.0)
	await _photo("nuit-6m", _place(0.0, 0.0) + Vector3.UP * 1.3, Vector3(0.8, 0.8, 7.0), 50.0)
	if not _lent:
		await _mesurer()
	print("[OK] photos finies")
	print("FILM fin %d" % Engine.get_process_frames())
	quit()


# Vingt debout, figés à leur place, gestes en marche : nouveaux corps, puis anciens, à tour de rôle.
func _mesurer() -> void:
	for id: String in _tous:
		_tous[id].visible = false
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var groupes := _vingt()
	_cam.fov = 70.0
	_cam.look_at_from_position(_place(0.0, 12.0) + Vector3.UP * 3.0, _place(0.0, 0.0) + Vector3.UP * 1.2)
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	print("ECRAN %s, %s" % [root.size, RenderingServer.get_video_adapter_name()])
	var temps := {}
	var carte := {}
	var rendu := {}
	var par_tour := {}
	var dessins := {}
	for tour in 21:
		var quoi: String = ["nouveaux", "anciens", "personne"][tour % 3]
		for autre: String in groupes:
			for e: Node3D in groupes[autre]:
				e.visible = autre == quoi
				e.process_mode = Node.PROCESS_MODE_INHERIT if autre == quoi else Node.PROCESS_MODE_DISABLED
		for i in 20:
			await process_frame
		var debut := Time.get_ticks_usec()
		var premiere: int = temps.get(quoi, []).size()
		var avant := debut
		while avant - debut < 3000000:
			await process_frame
			var t := Time.get_ticks_usec()
			temps.get_or_add(quoi, []).append(t - avant)
			carte.get_or_add(quoi, []).append(RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid()))
			rendu.get_or_add(quoi, []).append(RenderingServer.viewport_get_measured_render_time_cpu(root.get_viewport_rid())
				+ RenderingServer.get_frame_setup_time_cpu())
			avant = t
		par_tour.get_or_add(quoi, []).append([_milieu(temps[quoi].slice(premiere)) / 1000.0, _milieu(carte[quoi].slice(premiere)),
			_milieu(rendu[quoi].slice(premiere))])
		dessins[quoi] = [RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED) / 1048576]
		if tour < 2:
			root.get_texture().get_image().save_png(DOSSIER + "vingt-%s.png" % quoi)
	# Perte en millisecondes, tour par tour : image entière, carte graphique, dessin côté processeur.
	for contre: String in ["anciens", "personne"]:
		for k in 3:
			var pertes := []
			for i in par_tour["nouveaux"].size():
				pertes.append(par_tour["nouveaux"][i][k] - par_tour[contre][i][k])
			print("PERTE nouveaux contre %s, %s : milieu %.2f ms, au pire %.2f ms, tours %s" % [contre,
				["image entière", "carte graphique", "dessin processeur"][k], _milieu(pertes), pertes.max(),
				", ".join(pertes.map(func(p: float) -> String: return "%.2f" % p))])
	for quoi: String in temps:
		temps[quoi].sort()
		carte[quoi].sort()
		var n: int = temps[quoi].size()
		print("BILAN IPS vingt %s : médiane %.1f images/s, au plus lent (1 %%) %.1f, carte graphique %.2f ms, %d dessins, %d triangles, %d Mo d'images" % [quoi,
			1000000.0 / temps[quoi][n / 2], 1000000.0 / temps[quoi][int(n * 0.99)], carte[quoi][n / 2], dessins[quoi][0], dessins[quoi][1], dessins[quoi][2]])


# Vingt nouveaux et vingt anciens, aux mêmes places ; « personne » pour ce que coûte le décor seul.
func _vingt() -> Dictionary:
	var groupes := {"personne": []}
	for quoi: String in ["nouveaux", "anciens"]:
		Catalogue.forcer_systeme("squelettes_realistes", quoi == "nouveaux")
		Catalogue.choisir_reglages("essai")
		groupes[quoi] = []
		for i in 20:
			groupes[quoi].append(_creer(CINQ[i % 5], _place((i % 5 - 2) * 1.8, -(i / 5) * 1.8 + 4.0)))
		print("MESURE %s : %s" % [quoi, groupes[quoi][0].donnees["modele"].get_file()])
	return groupes


# Triangles et dessins de vingt ennemis, décor et ombres compris, puis le décor retiré.
func _compter() -> void:
	var groupes := _vingt()
	print("ECRAN %s, %s" % [root.size, RenderingServer.get_video_adapter_name()])
	_cam.fov = 70.0
	for loin: float in [8.0, 17.0, 22.0]:   # du milieu du groupe
		_cam.look_at_from_position(_place(0.0, loin + 1.3) + Vector3.UP * 3.0, _place(0.0, 0.0) + Vector3.UP * 1.2)
		var vus := {}
		for quoi: String in ["personne", "anciens", "nouveaux"]:
			for autre: String in groupes:
				for e: Node3D in groupes[autre]:
					e.visible = autre == quoi
			for i in 6:
				await RenderingServer.frame_post_draw
			vus[quoi] = [RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
				RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)]
			if quoi != "personne":
				root.get_texture().get_image().save_png(DOSSIER + "%s-%dm.png" % [quoi, loin])
		if loin == 17.0:   # de tout près à la longue focale, avec la version simple puis sans : on doit à peine voir la différence
			_cam.fov = 22.0
			await _prendre("nouveaux-17m-zoom")
			_detailler(groupes["nouveaux"], true)
			await _prendre("nouveaux-17m-zoom-detailles")
			_detailler(groupes["nouveaux"], false)
			_cam.fov = 70.0
		var a: Array = vus["anciens"]
		var n: Array = vus["nouveaux"]
		var p: Array = vus["personne"]
		print("COMPTE à %d m : triangles anciens %d, nouveaux %d, décor %d, rapport %.2f (sans le décor %.2f) ; dessins anciens %d, nouveaux %d, décor %d" % [
			loin, a[0], n[0], p[0], float(n[0]) / a[0], float(n[0] - p[0]) / maxi(a[0] - p[0], 1), a[1], n[1], p[1]])


# Ses trois coups, joués pour de vrai contre le héros immobile : juste avant l'impact, puis à l'impact.
func _coups_du_seigneur() -> void:
	_joueur.global_position = _place(0.0, 2.3) + Vector3.UP * 0.05
	_joueur.knight.global_rotation.y = atan2(-_avant.x, -_avant.z)
	var chef := _creer("seigneur_draugr", _place(0.0, 0.0))
	var coup: Node = chef.get_node("CoupAnnonce")
	chef.set_physics_process(true)
	for nom: String in ["fauche", "fendoir", "tournoiement"]:
		var depuis := Engine.get_physics_frames()
		while coup.annonce <= 0.0 and Engine.get_physics_frames() - depuis < 900:
			await physics_frame
		print("COUP %s : %s, %s, annoncé %.2f s" % [nom, coup.fiche.get("nom", "?"), chef.lecteur.current_animation, coup.annonce])
		while coup.annonce > 0.12:
			await physics_frame
		await _photo("seigneur-" + nom, _place(0.0, 1.0) + Vector3.UP * 1.1, Vector3(5.6, 2.2, 3.6), 52.0)
		while coup.annonce > 0.0:
			await physics_frame


# Sa charge, deux fois : la première sur le héros immobile (lancée, puis l'impact), la seconde parée.
func _charge_du_seigneur() -> void:
	for paree in [false, true]:
		_joueur.global_position = _place(0.0, 2.0) + Vector3.UP * 0.05
		_joueur.knight.global_rotation.y = atan2(_avant.x, _avant.z)  # face à lui
		var chef := _creer("seigneur_draugr", _place(0.0, 13.0))
		chef.modele_racine.global_rotation.y = atan2(-_avant.x, -_avant.z)
		var charge: Node = chef.get_node("ChargeParable")
		chef.set_physics_process(true)
		charge.attendre(0.5)
		var depuis := Engine.get_physics_frames()
		while not charge.fonce() and Engine.get_physics_frames() - depuis < 600:
			await physics_frame
		print("CHARGE %s, %s" % [charge.variante, chef.lecteur.current_animation])
		if not paree:
			while charge.fonce() and chef.global_position.distance_to(_joueur.global_position) > 5.0:
				await physics_frame
			await _photo("charge-lancee", _place(0.0, 5.0) + Vector3.UP * 1.0, Vector3(6.5, 2.4, 1.5), 55.0)
			while charge.fonce() and not Etourdissement.est_etourdi(_joueur):
				await physics_frame
			await _attendre(24)  # il a fini d'être projeté : la jauge est sur lui
			await _photo("charge-impact", _joueur.global_position + Vector3.UP * 1.0, Vector3(5.0, 1.6, 2.0), 55.0)
		else:
			var combat := _joueur.get_node("CombatJoueur")
			while charge.fonce():
				if chef.global_position.distance_to(_joueur.global_position) < 3.4 and not combat.bouclier_leve():
					combat.lancer("blocage")
				await physics_frame
			await _attendre(10)
			await _photo("charge-paree", _place(0.0, 3.0) + Vector3.UP * 1.1, Vector3(4.5, 1.4, 1.0), 55.0)
		Etourdissement.lever(_joueur)
		chef.queue_free()
		await _attendre(30)


func _prendre(nom: String) -> void:
	for i in 6:
		await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(DOSSIER + nom + ".png")


func _detailler(ennemis: Array, detail: bool) -> void:
	for e: Node3D in ennemis:
		for m: MeshInstance3D in e.find_children("*", "MeshInstance3D", true, false):
			if m.visibility_range_begin > 0.0:
				m.visible = not detail
			elif m.visibility_range_end > 0.0:
				m.visibility_range_end = 100.0 if detail else 15.0


func _milieu(valeurs: Array) -> float:
	var triees := valeurs.duplicate()
	triees.sort()
	return triees[triees.size() / 2]


func _nuit() -> void:
	for soleil: DirectionalLight3D in root.find_children("*", "DirectionalLight3D", true, false):
		soleil.light_energy *= 0.08
	for ciel: WorldEnvironment in root.find_children("*", "WorldEnvironment", true, false):
		ciel.environment = ciel.environment.duplicate()
		ciel.environment.background_energy_multiplier *= 0.06
		ciel.environment.ambient_light_energy *= 0.15
		ciel.environment.fog_light_energy *= 0.1


func _place(cote: float, devant: float) -> Vector3:
	return _sol(_origine + _droite * cote + _avant * devant)


func _attendre(images: int) -> void:
	for i in images:
		await process_frame


func _photo(nom: String, but: Vector3, recul: Vector3, champ: float) -> void:
	_cam.fov = champ
	_cam.global_position = but + _droite * recul.x + Vector3.UP * recul.y + _avant * recul.z
	_cam.look_at(but)
	RenderingServer.render_loop_enabled = true
	for i in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(DOSSIER + nom + ".png")
	RenderingServer.render_loop_enabled = not _lent
	print("PHOTO ", nom)


func _ajouter(id: String, modele: String, fumee: float) -> void:
	Catalogue.obtenir_pnj("squelette_hache")
	Catalogue._pnjs[id] = Catalogue.completer_pnj({"id": id, "nom": id, "famille": "squelette", "attitude": "hostile",
		"modele": MODELES + modele + ".glb", "fumee": fumee, "armes_dans_le_modele": true, "points_de_vie": 1000,
		"animations": {"repos": "2H_Melee_Idle", "attaque": "2H_Melee_Attack_Chop"}})


func _sol(lieu: Vector3) -> Vector3:
	var rayon := PhysicsRayQueryParameters3D.create(Vector3(lieu.x, 60, lieu.z), Vector3(lieu.x, -60, lieu.z), 1)
	rayon.exclude = [_joueur.get_rid()]
	var touche := root.world_3d.direct_space_state.intersect_ray(rayon)
	return lieu if touche.is_empty() else touche.position


func _creer(id: String, ou: Vector3) -> CharacterBody3D:
	var e: CharacterBody3D = load("res://scenes/ennemi.tscn").instantiate()
	e.id_pnj = id
	e.set_meta("poste_bulle", true)
	_carte.add_child(e)
	e.set_physics_process(false)
	e.get_node("BarreVie").visible = false
	e.global_position = ou + Vector3.UP * 0.03
	e.poste = e.global_position
	e.modele_racine.global_rotation.y = atan2(_avant.x, _avant.z)
	return e


func _geste(e: Node, clip: String) -> void:
	var nom := "ennemi/" + clip
	if not e.lecteur.has_animation(nom):
		var autre: AnimationPlayer = e.modele_racine.find_children("*", "AnimationPlayer", true, false)[0]
		if not autre.has_animation(clip):
			print("[ECHEC] pas de geste ", clip)
			return
		var copie := autre.get_animation(clip).duplicate() as Animation
		copie.loop_mode = Animation.LOOP_LINEAR if clip.begins_with("Running") else Animation.LOOP_NONE
		e.lecteur.get_animation_library("ennemi").add_animation(clip, copie)
	e.lecteur.play(nom, 0.15)


func _tete(e: Node3D) -> Vector3:
	var os: Skeleton3D = e.modele_racine.find_children("*", "Skeleton3D", true, false)[0]
	return os.global_transform * os.get_bone_global_pose(os.find_bone("head")).origin + Vector3.UP * 0.12
