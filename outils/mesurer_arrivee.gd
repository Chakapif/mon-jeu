extends SceneTree
## =============================================================================
## mesurer_arrivee.gd — Ce que dessine la première image entière en arrivant dans un lieu
## =============================================================================
##   XDG_DATA_HOME=/tmp/mesure godot --path . --resolution 1280x720 \
##       --script outils/mesurer_arrivee.gd -- eau
## Lieux : eau, terre, air, feu, foudre (une plateforme), ou sauron (la dalle).
## Carte d'essai, héros neuf (les données vont dans XDG_DATA_HOME : la sauvegarde n'est pas lue).
##
## Juste après les petits lots de l'écran de passage (premiere_vue.gd), tout ce qui n'est pas le
## lieu est caché ; puis chaque morceau revient seul, une image chacun : son temps, ses
## triangles, ses appels de dessin et les matières compilées pour lui. Ensuite le jeu tourne
## 20 s : chaque image lente nomme ce qui vient d'apparaître dans le lieu.
## Les secondes dépendent de la machine ; les comptes (objets, triangles, matières, textures),
## non. Rien d'ici ne sert au jeu.

const Cartes := preload("res://scripts/cartes.gd")
const PremiereVue := preload("res://scripts/premiere_vue.gd")
const Heros := preload("res://outils/films/heros_film.gd")
const LENTE_MS := 250.0
const JEU_S := 20.0
const GROUPES_SEULS := 14  # les plus gros morceaux de la carte, un par image ; le reste ensemble
const PIPELINES := ["PIPELINE_COMPILATIONS_CANVAS", "PIPELINE_COMPILATIONS_MESH",
	"PIPELINE_COMPILATIONS_SURFACE", "PIPELINE_COMPILATIONS_DRAW", "PIPELINE_COMPILATIONS_SPECIALIZATION"]

var lieu_voulu := "eau"
var _boss: Node
var _lieu: Node3D
var _etape := "carte"
var _avant_us := 0
var _images: Array[Dictionary] = []
var _prevus := {}          # ce que premiere_vue a préparé
var _vus := {}             # ce qui s'est déjà montré dans le lieu
var _caches: Array = []    # [nom, [dessins]]
var _calques: Array[CanvasLayer] = []
var _vues: Array = []      # [SubViewport, mode d'avant]
var _decompose := false
var _fini := false
var _triangles_par_maillage := {}


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	for mot in OS.get_cmdline_user_args():
		lieu_voulu = mot
	print("MESURE lieu : %s, rendu %s, %s" % [lieu_voulu, RenderingServer.get_current_rendering_method(),
		RenderingServer.get_video_adapter_name()])
	RenderingServer.frame_post_draw.connect(_apres_image)
	var donnees := root.get_node("Joueur")
	var fiche: Dictionary = Cartes.CARTES["essai"]
	Catalogue.choisir_reglages(fiche["reglages"])
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	Catalogue.forcer_systeme("boss_final", true)
	donnees.reinitialiser()
	change_scene_to_file(fiche["scene"])
	for i in 3000:
		await process_frame
		if i > 10 and current_scene != null and current_scene.is_node_ready() and current_scene.has_node("Player"):
			break
	while get_first_node_in_group("prechauffage") != null:
		await process_frame
	for i in 90:
		await process_frame
	print("MESURE carte prête, image %d" % Engine.get_frames_drawn())
	Heros.preparer(donnees, 60, "rare", ["arc"] + Heros.TENUE)
	_boss = get_first_node_in_group("boss_final")
	node_added.connect(_sur_ajout)
	node_removed.connect(_sur_retrait)
	_etape = "dalle"
	_boss.entrer()
	await _attendre_les_ecrans()
	if lieu_voulu != "sauron":
		for i in 30:
			await process_frame
		_etape = "lecture"
		_boss.aller_a_la_plateforme(lieu_voulu)
	while not _fini:
		await process_frame
	_bilan()
	quit()


func _attendre_les_ecrans() -> void:
	for i in 3:
		await process_frame
	while current_scene.find_child("EcranDePassage", true, false) != null:
		await process_frame


func _cible() -> bool:
	return (lieu_voulu == "sauron" and _etape == "dalle") or (lieu_voulu != "sauron" and _etape == "lecture")


func _sur_ajout(noeud: Node) -> void:
	if str(noeud.name).contains("Ecran") or str(noeud.name).contains("PremiereVue"):
		print("MESURE ajouté : %s, étape %s, cible %s" % [noeud.name, _etape, _cible()])


# La première vue des petits lots (premiere_vue.gd), posée sur la carte : quand elle s'en va, tout
# ce qui n'est pas le lieu se cache, avant la première image entière.
func _guetter_les_lots() -> void:
	if not _cible() or current_scene == null:
		return
	for enfant in current_scene.get_children():
		if not str(enfant.name).contains("PremiereVue"):
			continue
		_lieu = _boss.dalle if lieu_voulu == "sauron" else _boss.plateforme
		if _lieu == null or not _lieu.is_inside_tree():
			return
		for dessin in PremiereVue.dessins(_lieu):
			_prevus[dessin] = true
			_vus[dessin] = true
		print("MESURE petits lots : %d dessins préparés, sous %s" % [_prevus.size(), _lieu.name])
		_etape = "petits lots"
		enfant.tree_exiting.connect(_sur_fin_des_lots, CONNECT_ONE_SHOT)
		return


func _sur_fin_des_lots() -> void:
	if _decompose:
		return
	_decompose = true
	_cacher_le_reste()
	_etape = "le lieu seul"
	_remontrer.call_deferred()


func _sur_retrait(_noeud: Node) -> void:
	pass


# --- Chaque image ---------------------------------------------------------------------

func _apres_image() -> void:
	var maintenant := Time.get_ticks_usec()
	var ms := (maintenant - _avant_us) / 1000.0 if _avant_us > 0 else 0.0
	_avant_us = maintenant
	var image := {"etape": _etape, "ms": ms,
		"objets": int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)),
		"triangles": int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)),
		"appels": int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
		"textures_mo": Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0,
		"pipelines": _pipelines()}
	_images.append(image)
	_guetter_les_lots()
	if _etape == "jeu" and ms > LENTE_MS and is_instance_valid(_lieu):
		image["nouveaux"] = _nouveaux_dans_le_lieu()
	if _etape == "carte" or (_etape in ["dalle", "lecture", "petits lots", "jeu"] and ms < LENTE_MS):
		return
	print("MESURE image %-28s %8.0f ms  %5d objets  %8d triangles  %5d appels  tex %.0f Mo  pipelines %s%s" % [
		_etape, ms, image["objets"], image["triangles"], image["appels"], image["textures_mo"],
		str(image["pipelines"]), "  nouveaux : " + str(image.get("nouveaux", [])) if image.has("nouveaux") else ""])


func _pipelines() -> Array:
	var valeurs := []
	for nom: String in PIPELINES:
		if ClassDB.class_has_integer_constant("Performance", nom):
			valeurs.append(int(Performance.get_monitor(ClassDB.class_get_integer_constant("Performance", nom))))
	return valeurs


func _nouveaux_dans_le_lieu() -> Array:
	var noms := []
	for dessin in PremiereVue.dessins(_lieu):
		if not _vus.has(dessin):
			_vus[dessin] = true
			noms.append("%s (%s)" % [dessin.name, _lieu.get_path_to(dessin.get_parent())])
	return noms.slice(0, 8) + ([] if noms.size() <= 8 else ["… %d en tout" % noms.size()])


# --- Décomposer la première image entière --------------------------------------------

func _cacher_le_reste() -> void:
	var camera := root.get_viewport().get_camera_3d()
	var par_groupe := {}
	for dessin: GeometryInstance3D in root.find_children("*", "GeometryInstance3D", true, false):
		if not dessin.is_visible_in_tree() or dessin.layers == 0 or _lieu.is_ancestor_of(dessin) or _dans_le_heros(dessin):
			continue
		var nom := _groupe(dessin)
		if not par_groupe.has(nom):
			par_groupe[nom] = []
		par_groupe[nom].append(dessin)
	print("MESURE --- ce qui est visible hors du lieu, au moment de la première image entière ---")
	print("MESURE caméra à %s, vue à %d m" % [str(camera.global_position.round()), roundi(camera.far)])
	var lignes := []
	for nom: String in par_groupe:
		lignes.append([nom, par_groupe[nom], _recenser(par_groupe[nom], camera)])
	lignes.sort_custom(func(a: Array, b: Array) -> bool: return a[2]["triangles_champ"] > b[2]["triangles_champ"])
	var total := {}
	for ligne: Array in lignes:
		var r: Dictionary = ligne[2]
		for cle in r:
			total[cle] = total.get(cle, 0) + r[cle]
		print("MESURE groupe %-34s %5d dessins (%4d dans le champ)  %9d triangles dans le champ  %4d matières  %3d shaders  %4d textures %6.1f Mpx" % [
			ligne[0], r["dessins"], r["champ"], r["triangles_champ"], r["matieres"], r["shaders"], r["textures"], r["mpx"]])
	print("MESURE total hors du lieu : %s (matières et textures comptées par groupe)" % str(total))
	print("MESURE le lieu : %s" % str(_recenser(PremiereVue.dessins(_lieu), camera)))
	for i in lignes.size():
		var ligne: Array = lignes[i]
		if i < GROUPES_SEULS:
			_caches.append([ligne[0], ligne[1]])
		elif _caches.size() == GROUPES_SEULS:
			_caches.append(["(reste de la carte)", ligne[1].duplicate()])
		else:
			_caches[GROUPES_SEULS][1].append_array(ligne[1])
	for groupe: Array in _caches:
		for dessin: GeometryInstance3D in groupe[1]:
			dessin.visible = false
	for vue: SubViewport in root.find_children("*", "SubViewport", true, false):
		if vue.render_target_update_mode != SubViewport.UPDATE_DISABLED and not _lieu.is_ancestor_of(vue):
			print("MESURE vue à part : %s %s, mode %d" % [vue.get_path(), str(vue.size), vue.render_target_update_mode])
			_vues.append([vue, vue.render_target_update_mode])
			vue.render_target_update_mode = SubViewport.UPDATE_DISABLED
	for calque: CanvasLayer in root.find_children("*", "CanvasLayer", true, false):
		if calque.visible and not str(calque.name).contains("EcranDePassage") and not str(calque.get_parent().name).contains("EcranDePassage"):
			_calques.append(calque)
			calque.visible = false
	print("MESURE calques d'écran cachés : %s" % ", ".join(_calques.map(func(c: CanvasLayer) -> String: return "%s (%d)" % [c.name, c.layer])))


func _dans_le_heros(dessin: Node) -> bool:
	var heros := current_scene.get_node_or_null("Player")
	return heros != null and heros.is_ancestor_of(dessin)


# Le nom d'un morceau : l'enfant de la carte (ou du combat) qui le porte.
func _groupe(dessin: Node) -> String:
	var noeud := dessin
	while noeud.get_parent() != null and noeud.get_parent() != current_scene and noeud.get_parent() != root \
			and noeud.get_parent() != _boss:
		noeud = noeud.get_parent()
	return ("combat/" if noeud.get_parent() == _boss else "") + str(noeud.name)


func _recenser(dessins: Array, camera: Camera3D) -> Dictionary:
	var plans := camera.get_frustum()
	var matieres := {}
	var shaders := {}
	var textures := {}
	var r := {"dessins": 0, "champ": 0, "triangles_champ": 0}
	for dessin in dessins:
		if not is_instance_valid(dessin):
			continue
		r["dessins"] += 1
		if not _dans_le_champ(dessin, plans):
			continue
		r["champ"] += 1
		r["triangles_champ"] += _triangles(dessin)
		for matiere in _matieres(dessin):
			matieres[matiere] = true
			if matiere is ShaderMaterial and matiere.shader != null:
				shaders[matiere.shader] = true
			for propriete in matiere.get_property_list():
				var valeur = matiere.get(propriete["name"])
				if valeur is Texture2D:
					textures[valeur] = true
	var pixels := 0
	for texture: Texture2D in textures:
		pixels += texture.get_width() * texture.get_height()
	r["matieres"] = matieres.size()
	r["shaders"] = shaders.size()
	r["textures"] = textures.size()
	r["mpx"] = pixels / 1.0e6
	return r


func _dans_le_champ(dessin: Variant, plans: Array[Plane]) -> bool:
	var boite: AABB = dessin.global_transform * dessin.get_aabb()
	boite = boite.grow(dessin.extra_cull_margin)
	for plan in plans:
		var dedans := false
		for i in 8:
			if not plan.is_point_over(boite.get_endpoint(i)):
				dedans = true
				break
		if not dedans:
			return false
	return true


func _matieres(dessin: Variant) -> Array:
	var liste := []
	if dessin.material_override != null:
		liste.append(dessin.material_override)
	if dessin.material_overlay != null:
		liste.append(dessin.material_overlay)
	var maillage: Variant = null
	if dessin is MeshInstance3D:
		maillage = dessin.mesh
	elif dessin is MultiMeshInstance3D and dessin.multimesh != null:
		maillage = dessin.multimesh.mesh
	if maillage != null and dessin.material_override == null:
		for i in maillage.get_surface_count():
			var matiere: Variant = dessin.get_surface_override_material(i) if dessin is MeshInstance3D else null
			if matiere == null:
				matiere = maillage.surface_get_material(i)
			if matiere != null:
				liste.append(matiere)
	var suite := []
	for matiere: Material in liste:
		var prochaine: Material = matiere.next_pass
		while prochaine != null and suite.size() < 16:
			suite.append(prochaine)
			prochaine = prochaine.next_pass
	return liste + suite


func _triangles(dessin: Variant) -> int:
	if dessin is MeshInstance3D and dessin.mesh != null:
		return _triangles_de(dessin.mesh)
	if dessin is MultiMeshInstance3D and dessin.multimesh != null and dessin.multimesh.mesh != null:
		var combien: int = dessin.multimesh.visible_instance_count
		if combien < 0:
			combien = dessin.multimesh.instance_count
		return _triangles_de(dessin.multimesh.mesh) * combien
	return 0


func _triangles_de(maillage: Variant) -> int:
	if not _triangles_par_maillage.has(maillage):
		var n := 0
		if maillage is ArrayMesh:
			for i in maillage.get_surface_count():
				var index: int = maillage.surface_get_array_index_len(i)
				n += (index if index > 0 else maillage.surface_get_array_len(i)) / 3
		else:
			n = maillage.get_faces().size() / 3
		_triangles_par_maillage[maillage] = n
	return _triangles_par_maillage[maillage]


func _remontrer() -> void:
	await RenderingServer.frame_post_draw  # l'image du lieu seul
	for groupe: Array in _caches:
		for dessin in groupe[1]:
			if is_instance_valid(dessin):
				dessin.visible = true
		_etape = "+ " + str(groupe[0])
		await RenderingServer.frame_post_draw
	for vue: Array in _vues:
		if is_instance_valid(vue[0]):
			vue[0].render_target_update_mode = vue[1]
	_etape = "+ vues à part"
	await RenderingServer.frame_post_draw
	for calque in _calques:
		if is_instance_valid(calque):
			calque.visible = true
	_etape = "+ calques d'écran"
	await RenderingServer.frame_post_draw
	for i in 3:
		_etape = "image ordinaire %d" % (i + 1)
		await RenderingServer.frame_post_draw
	_etape = "jeu"
	var fin := Time.get_ticks_msec() + int(JEU_S * 1000.0)
	while Time.get_ticks_msec() < fin:
		await process_frame
	_fini = true


func _bilan() -> void:
	var par_etape := {}
	var ordre := []
	for image in _images:
		var etape: String = image["etape"]
		if not par_etape.has(etape):
			par_etape[etape] = {"images": 0, "ms": 0.0, "pire_ms": 0.0}
			ordre.append(etape)
		par_etape[etape]["images"] += 1
		par_etape[etape]["ms"] += image["ms"]
		par_etape[etape]["pire_ms"] = maxf(par_etape[etape]["pire_ms"], image["ms"])
	var pire := {"ms": 0.0}
	for image in _images:
		if image["etape"] != "carte" and image["ms"] > pire["ms"]:
			pire = image
	print("MESURE plus long arrêt : %.0f ms (%s), %d objets, %d triangles, %d appels" % [pire["ms"], pire.get("etape", "-"),
		pire.get("objets", 0), pire.get("triangles", 0), pire.get("appels", 0)])
	print("MESURE --- bilan par étape ---")
	for etape: String in ordre:
		var e: Dictionary = par_etape[etape]
		print("MESURE bilan %-30s %5d images  %9.0f ms en tout  la pire %8.0f ms" % [etape, e["images"], e["ms"], e["pire_ms"]])
