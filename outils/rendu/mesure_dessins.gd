extends SceneTree
## =============================================================================
## mesure_dessins.gd — Ce que chaque lieu donne à dessiner, aux cinq vues
## =============================================================================
##   godot --path . --resolution 480x254 --rendering-method gl_compatibility \
##         -s res://outils/rendu/mesure_dessins.gd -- <dossier> [vue…]
## Sur le serveur (llvmpipe), une image prend une seconde : peu d'images par mesure, les comptes
## d'une image à l'autre ne bougent pas tant que rien ne bouge.
## Partie neuve sur la carte d'essai, vrai rendu en petite image, mêmes caméras d'une version
## à l'autre : départ, cour, marché, porte du nord, église. À chaque vue, le tout, puis chaque
## décor caché à son tour (les enfants de la carte, d'« Essais », des lieux, puis les enfants de
## ceux qui coûtent beaucoup) : ce qu'il ajoute en appels de dessin, objets, triangles et
## ombres. Les comptes viennent de RenderingServer, après le tri de la caméra : rien n'est
## estimé dans l'arbre. Une ligne « DESSINS » par mesure, tout dans <dossier>/dessins.json,
## une image par vue. Rien n'est changé dans le jeu.

const CARTE := "res://scenes/essai.tscn"
## Au-delà, le décor caché n'est plus noté.
const NOTE_DES := 6
## Au-delà, on regarde aussi ses enfants.
const DESCEND_DES := 40
const AU_PLUS := 120

var _dossier := ""
var _cam: Camera3D
var _joueur: Node3D
var _resultat := {}
var _t0 := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	_t0 = Time.get_ticks_msec()
	seed(7)
	var mots := OS.get_cmdline_user_args()
	_dossier = mots[0]
	var seules := mots.slice(1)
	DirAccess.make_dir_recursive_absolute(_dossier)
	root.get_node("Sauvegarde").actif = false
	Catalogue.choisir_reglages("essai")
	root.get_node("Joueur").reinitialiser()
	change_scene_to_file(CARTE)
	while current_scene == null or current_scene.scene_file_path != CARTE:
		await process_frame
	await _images(30)
	root.scaling_3d_scale = 1.0
	_joueur = current_scene.get_node("Player")
	root.get_node("Joueur").personnage.immortel = true
	var depart := _joueur.global_position
	for e in get_nodes_in_group("ennemis"):
		e.queue_free()
	for poste in get_nodes_in_group("postes_ennemis"):
		poste.set_physics_process(false)
		poste.set_process(false)
	var jeu_cam := root.get_camera_3d()
	_cam = Camera3D.new()
	_cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	if jeu_cam != null:
		_cam.fov = jeu_cam.fov
		_cam.far = jeu_cam.far
		_cam.near = jeu_cam.near
	current_scene.add_child(_cam)
	_cam.make_current()
	_resultat["camera"] = {"fov": _cam.fov, "far": _cam.far, "near": _cam.near}
	var vues := _vues(depart)
	_noter("vues %s" % JSON.stringify(vues.keys()))
	for nom: String in vues:
		if not seules.is_empty() and nom not in seules:
			continue
		var de: Vector3 = vues[nom][0]
		var vers: Vector3 = vues[nom][1]
		_joueur.global_position = _sol(de.lerp(vers, 0.3)) + Vector3.UP * 0.2
		await _images(20)  # les décors proches se posent autour du héros
		_cam.look_at_from_position(de, vers)
		await _images(4)
		var base := await _mesurer(3)
		_noter("%s tout %s" % [nom, JSON.stringify(base)])
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_jpg(_dossier.path_join("vue_%s.jpg" % nom), 0.85)
		_resultat[nom] = {"de": str(de), "vers": str(vers), "tout": base, "decors": await _decors(nom, base)}
		_ecrire()
	_noter("finie en %d s" % ((Time.get_ticks_msec() - _t0) / 1000))
	quit()


## [d'où, vers où] pour chaque vue.
func _vues(depart: Vector3) -> Dictionary:
	var v := {}
	v["depart"] = [depart + Vector3(0, 3.2, 6), depart + Vector3(0, 1.2, -10)]
	var cour := _sol(Vector3(88, 0, 5))
	v["cour"] = [cour + Vector3(-6, 3.2, 0), cour + Vector3(10, 1.2, 0)]
	var marche := _sol(Vector3(77, 0, -9))
	v["marche"] = [marche + Vector3(-7, 3.2, 4), marche + Vector3(4, 1.0, -3)]
	for p: Node3D in get_nodes_in_group("portes_de_guerre"):
		if "fiche" in p and String(p.fiche.get("nom", "")) == "Porte du Nord":
			v["porte_nord"] = [p.to_global(Vector3(0, 3.2, 16)), p.to_global(Vector3(0, 2.0, 0))]
	if not v.has("porte_nord"):
		_noter("porte du nord absente : vue sautée")
	var eglise := _par_script(current_scene, "lieux/eglise/eglise.gd")
	if eglise != null:
		v["eglise"] = [Vector3(36, 4, -162), eglise.global_position + Vector3.UP * 3.0]
	else:
		_noter("église absente : vue sautée")
	return v


## Chaque décor caché à son tour : ce qu'il ajoute.
func _decors(vue: String, base: Dictionary) -> Array:
	var sortie := []
	var a_voir: Array[Node3D] = []
	var deja := {}
	var parents: Array[Node] = [current_scene, current_scene.get_node_or_null("Essais")]
	parents.append_array(get_nodes_in_group("lieux"))
	for parent: Node in parents:
		if parent == null:
			continue
		for n in parent.get_children():
			if n is Node3D and n.visible and n != _cam and n != _joueur and not deja.has(n):
				deja[n] = true
				a_voir.append(n)
	var vus := 0
	while not a_voir.is_empty() and vus < AU_PLUS:
		var n: Node3D = a_voir.pop_front()
		if not is_instance_valid(n) or not n.is_visible_in_tree():
			continue
		vus += 1
		n.visible = false
		await _images(2)
		var m := await _mesurer(1)
		n.visible = true
		var d := {"decor": str(current_scene.get_path_to(n)), "appels": base["appels"] - m["appels"],
			"objets": base["objets"] - m["objets"], "triangles": base["triangles"] - m["triangles"],
			"appels_ombres": base["appels_ombres"] - m["appels_ombres"],
			"maillages": n.find_children("*", "MeshInstance3D", true, false).size(),
			"paquets": n.find_children("*", "MultiMeshInstance3D", true, false).size(),
			"script": n.get_script().resource_path if n.get_script() != null else ""}
		if vus % 10 == 0:
			_noter("%s : %d décors regardés" % [vue, vus])
		if d["appels"] > NOTE_DES:
			sortie.append(d)
			_noter("%s decor %s" % [vue, JSON.stringify(d)])
			if d["appels"] > DESCEND_DES and n.get_child_count() > 1:
				for c in n.get_children():
					if c is Node3D and c.visible and not deja.has(c):
						deja[c] = true
						a_voir.append(c)
	sortie.sort_custom(func(x, y) -> bool: return x["appels"] > y["appels"])
	_noter("%s : %d décors regardés" % [vue, vus])
	return sortie


func _mesurer(n: int) -> Dictionary:
	var somme := {}
	var cles := {
		"appels": RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME,
		"objets": RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME,
		"triangles": RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME,
	}
	var vues := {
		"appels_vus": [Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME],
		"appels_ombres": [Viewport.RENDER_INFO_TYPE_SHADOW, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME],
		"triangles_ombres": [Viewport.RENDER_INFO_TYPE_SHADOW, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME],
	}
	for i in n:
		await process_frame
		for k: String in cles:
			somme[k] = somme.get(k, 0.0) + RenderingServer.get_rendering_info(cles[k])
		for k: String in vues:
			somme[k] = somme.get(k, 0.0) + root.get_render_info(vues[k][0], vues[k][1])
	var m := {}
	for k: String in somme:
		m[k] = snappedf(somme[k] / n, 0.1)
	return m


func _ecrire() -> void:
	var f := FileAccess.open(_dossier.path_join("dessins.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify(_resultat, "\t"))
	f.close()


func _noter(texte: String) -> void:
	print("DESSINS [%ds] %s" % [(Time.get_ticks_msec() - _t0) / 1000, texte])


func _par_script(carte: Node, fin: String) -> Node3D:
	for n in carte.find_children("*", "Node3D", true, false):
		var s: Script = n.get_script()
		if s != null and s.resource_path.ends_with(fin):
			return n
	return null


func _sol(p: Vector3) -> Vector3:
	var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 60, p + Vector3.DOWN * 60)
	q.collision_mask = 1
	var h: Dictionary = (current_scene as Node3D).get_world_3d().direct_space_state.intersect_ray(q)
	return h["position"] if h else p


func _images(n: int) -> void:
	for i in n:
		await process_frame
