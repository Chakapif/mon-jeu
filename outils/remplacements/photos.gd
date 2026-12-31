extends SceneTree
## =============================================================================
## photos.gd — Les gros blocs, les souches et le marché, avant et après leur remplacement
## =============================================================================
##   godot --path . --resolution 960x540 -s res://outils/remplacements/photos.gd -- <dossier>
## Ouvre deux fois la carte d'essai : sans remplacement (« avant »), puis avec (« apres »).
## Cinq vues, les mêmes : le gros bloc de près, une souche, la lande au loin, deux étals du marché. Pour chacune, une image et les comptes (appels de dessin, triangles, ombres comprises)
## dans <dossier>/mesure.json et une ligne « MESURE » par vue.

const Remplacements := preload("res://scripts/remplacements.gd")
const ObjetsRealistes := preload("res://scripts/objets_realistes.gd")
const CARTE := "res://scenes/essai.tscn"
## Les places des étals refaites par les remplacements : « avant », elles gardent l'ancien.
const ETALS_CHANGES := ["EtalArmures/Tonneau", "EtalArmures/Tonneau2", "EtalPotions/Caisse", "EtalPotions/Tonneau", "EtalArmes/Epee"]

var _dossier := ""
var _resultat := {}
var _vues := {}  # nom -> [d'où, vers où], choisies à la première ouverture


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	_dossier = OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute(_dossier)
	seed(3)
	root.get_node("Sauvegarde").actif = false
	var etals: Dictionary = ObjetsRealistes.fiche()["etals"]
	var gardes := {}
	for place: String in ETALS_CHANGES:
		gardes[place] = etals[place]
	for temps: String in ["avant", "apres"]:
		Remplacements.coupe = temps == "avant"
		for place: String in ETALS_CHANGES:
			if temps == "avant":
				etals.erase(place)
			else:
				etals[place] = gardes[place]
		await _photographier(temps)
	var f := FileAccess.open(_dossier.path_join("mesure.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify(_resultat, "\t"))
	f.close()
	print("MESURE finie")
	quit()


func _photographier(temps: String) -> void:
	Catalogue.choisir_reglages("essai")
	root.get_node("Joueur").reinitialiser()
	var avant := current_scene
	change_scene_to_file(CARTE)
	for i in 1800:
		await process_frame
		if current_scene != null and current_scene != avant and current_scene.scene_file_path == CARTE:
			break
	var nature: Node = current_scene.get_node("Essais/Nature")
	for i in 900:
		await process_frame
		if nature.groupes.has("bloc_b") and not nature.groupes["bloc_b"].niveaux.is_empty():
			break
	for e in get_nodes_in_group("ennemis"):
		e.queue_free()
	if _vues.is_empty():
		_choisir(nature)
	var cam := Camera3D.new()
	cam.fov = 70.0
	cam.far = 400.0
	cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	current_scene.add_child(cam)
	cam.make_current()
	for nom: String in _vues:
		cam.look_at_from_position(_vues[nom][0], _vues[nom][1])
		nature.set("_oeil", Vector3.INF)  # refaire le tri depuis la nouvelle place
		for i in 40:
			await process_frame
		var m := await _mesurer(20)
		_resultat["%s_%s" % [temps, nom]] = m
		print("MESURE %s %s %s" % [temps, nom, JSON.stringify(m)])
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_jpg(_dossier.path_join("%s_%s.jpg" % [nom, temps]), 0.88)
	cam.queue_free()


# Le gros bloc qui a le plus de cailloux et de souches autour de lui, et la souche la plus proche.
func _choisir(nature: Node) -> void:
	var blocs: Array = nature.groupes["bloc_b"].reperes
	var autour: Array[Transform3D] = []
	for m: String in ["caillou_a", "caillou_b", "caillou_c", "souche"]:
		if nature.groupes.has(m):
			autour.append_array(nature.groupes[m].reperes)
	var meilleur: Transform3D = blocs[0]
	var compte := -1
	for b: Transform3D in blocs:
		var n := autour.filter(func(c: Transform3D) -> bool: return c.origin.distance_to(b.origin) < 14.0).size()
		if n > compte:
			compte = n
			meilleur = b
	var ici := meilleur.origin
	_vues["bloc"] = [ici + Vector3(6.5, 2.6, 4.0), ici + Vector3(0, 0.9, 0)]
	var souches: Array = nature.groupes["souche"].reperes if nature.groupes.has("souche") else [meilleur]
	var petit: Transform3D = souches[0]
	for c: Transform3D in souches:
		if c.origin.distance_to(ici) < petit.origin.distance_to(ici):
			petit = c
	_vues["souche"] = [petit.origin + Vector3(2.2, 1.5, 1.6), petit.origin + Vector3(0, 0.2, 0)]
	_vues["lande"] = [ici + Vector3(22.0, 7.0, 16.0), ici + Vector3(0, 1.0, 0)]
	# Le marché est posé aux coordonnées du monde (scenes/marche.tscn).
	_vues["etals_armes"] = [Vector3(80.5, 2.4, -8.0), Vector3(80.5, 0.8, -15.4)]
	_vues["etal_potions"] = [Vector3(65.7, 2.0, 1.3), Vector3(65.7, 0.6, -3.4)]
	print("MESURE places : bloc %s (%d cailloux et souches autour), souche %s" % [ici, compte, petit.origin])


func _mesurer(n: int) -> Dictionary:
	var somme := {}
	var cles := {
		"appels": [Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME],
		"triangles": [Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME],
		"appels_ombres": [Viewport.RENDER_INFO_TYPE_SHADOW, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME],
		"triangles_ombres": [Viewport.RENDER_INFO_TYPE_SHADOW, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME],
	}
	for i in n:
		await process_frame
		for k: String in cles:
			somme[k] = somme.get(k, 0.0) + root.get_render_info(cles[k][0], cles[k][1])
	var m := {}
	for k: String in somme:
		m[k] = roundi(somme[k] / n)
	m["memoire_images_mio"] = snappedf(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED) / 1048576.0, 0.1)
	return m
