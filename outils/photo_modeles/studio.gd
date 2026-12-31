extends SceneTree
## =============================================================================
## studio.gd — Une planche de modèles .glb, photographiés par la carte graphique
## =============================================================================
## Ne se lance pas à la main : photo_modeles.py le copie dans un projet jetable, écrit
## res://demandes/<n>.json et le lance ; chaque planche finit dans res://demandes/<n>.jpg.
## Chaque modèle est chargé sans import
## (GLTFDocument), posé à sa taille à côté d'une silhouette de 1,80 m, puis photographié
## dans une lumière sombre et froide, la même pour tous.

const BANDE := 58          # pixels du bas, pour le numéro et le nom
const TEXTURE_MAX := 2048  # au-delà, inutile ici, et la carte a peu de mémoire
# La brume est aussi la couleur de l'horizon : le sol s'y perd. Contour : le soleil de dos, qui
# détache la silhouette.
const JOUR := {"brume": Color(0.30, 0.335, 0.37), "haut": Color(0.13, 0.155, 0.19), "bas": Color(0.06, 0.06, 0.065),
	"ambiante": 2.4, "soleil": 2.0, "contour": 1.3}  # ombres un peu plus douces
# De nuit, le ciel est uni : aussi sombre, un dégradé se découpe en marches visibles.
const NUIT := {"brume": Color(0.075, 0.09, 0.12), "haut": Color(0.075, 0.09, 0.12), "bas": Color(0.02, 0.022, 0.028),
	"ambiante": 2.2, "soleil": 1.1, "contour": 3.0}
# Un jour clair et neutre (--clair) : pour comparer des modèles, rien de bleu ni de sombre.
const CLAIR := {"brume": Color(0.60, 0.61, 0.62), "haut": Color(0.46, 0.48, 0.51), "bas": Color(0.30, 0.30, 0.30),
	"ambiante": 1.1, "soleil": 1.5, "contour": 0.7}
const ELEVATION := 5.0     # degrés : la caméra regarde un peu d'en haut
const OUVERTURE := 24.0    # degrés : une focale longue déforme peu les tailles
const ECART := 0.35        # mètres entre le modèle et la silhouette

var _case := Vector2i(520, 480)
var _vue: SubViewport
var _scene: Node3D
var _camera: Camera3D
var _numero: Label
var _nom: Label
var _fichier := ""  # le modèle resté chargé : il peut revenir sous un autre angle
var _modele: Node3D
var _temoin: Node3D  # la silhouette grise (1,80 m), pour l'échelle
var _torche: OmniLight3D
var _ambiance: Environment
var _soleil_devant: DirectionalLight3D
var _soleil_de_dos: DirectionalLight3D
var _roche: StandardMaterial3D
var _monde: WorldEnvironment
var _jeu: Node3D  # la lumière de la carte d'essai (lumiere_jeu.py), si une planche la demande


func _initialize() -> void:
	_photographier.call_deferred()


func _photographier() -> void:
	_monter_le_studio()
	print("carte : " + RenderingServer.get_video_adapter_name())
	for fichier in DirAccess.get_files_at("res://demandes"):
		if fichier.ends_with(".json"):
			await _planche(fichier.get_basename())
	quit()


func _planche(numero: String) -> void:
	var debut := Time.get_ticks_msec()
	print("PLANCHE " + numero)
	var commande: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://demandes/%s.json" % numero))
	_case = Vector2i(int(commande["case"][0]), int(commande["case"][1]))
	_vue.size = _case
	_placer(_numero, _case.y - BANDE)
	_placer(_nom, _case.y - 22)
	var modeles: Array = commande["modeles"]
	var colonnes := mini(int(commande["colonnes"]), modeles.size())
	var lignes := ceili(float(modeles.size()) / colonnes)
	var planche := Image.create_empty(_case.x * colonnes, _case.y * lignes, false, Image.FORMAT_RGB8)
	_allumer(commande.get("jeu", false))
	planche.fill(_regler(commande.get("sombre", false), commande.get("halo", false), commande.get("sans-feu", false) or commande.get("clair", false),
		commande.get("clair", false), commande.get("reflets", false)))
	for j in 3:
		await RenderingServer.frame_post_draw
	var rates := 0
	for i in modeles.size():
		var t := Time.get_ticks_msec()
		var fiche: Dictionary = modeles[i]
		var quoi := _poser(fiche, 0 if commande.get("separees", false) else i + 1, bool(commande["heros"]))
		var charge := Time.get_ticks_msec() - t
		if quoi != "":
			rates += 1
			_nom.text = "%s : %s" % [fiche["nom"], quoi]
		var images := PackedStringArray()
		for j in 3:
			var avant := Time.get_ticks_msec()
			await RenderingServer.frame_post_draw
			images.append("%.1f" % ((Time.get_ticks_msec() - avant) / 1000.0))
		print("   images : " + ", ".join(images))
		var photo := _vue.get_texture().get_image()
		photo.convert(Image.FORMAT_RGB8)
		if commande.get("separees", false):
			photo.save_jpg(ProjectSettings.globalize_path("res://demandes/%s-%d.jpg" % [numero, i + 1]), 0.93)
		planche.blit_rect(photo, Rect2i(Vector2i.ZERO, _case), Vector2i(i % colonnes * _case.x, i / colonnes * _case.y))
		print("[%s] photo %d, %s : chargé en %.1f s, photo en %.1f s%s" % ["OK" if quoi == "" else "ECHEC", i + 1, fiche["nom"],
			charge / 1000.0, (Time.get_ticks_msec() - t - charge) / 1000.0, "" if quoi == "" else " ; " + quoi])
	planche.save_jpg(ProjectSettings.globalize_path("res://demandes/%s.jpg" % numero), 0.93)
	print("BILAN %d photos, %d ratées, %.1f s" % [modeles.size(), rates, (Time.get_ticks_msec() - debut) / 1000.0])


# --- Le studio --------------------------------------------------------------------

func _monter_le_studio() -> void:
	_vue = SubViewport.new()
	_vue.size = _case
	_vue.own_world_3d = true
	_vue.msaa_3d = Viewport.MSAA_4X
	_vue.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_vue)
	RenderingServer.directional_shadow_atlas_set_size(4096, true)
	RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_ULTRA)
	var ciel := ProceduralSkyMaterial.new()  # un vrai ciel : le métal a besoin de quelque chose à refléter
	ciel.sky_curve = 0.09
	ciel.ground_curve = 0.6
	ciel.sun_angle_max = 0.0
	var e := Environment.new()
	e.background_mode = Environment.BG_SKY
	e.sky = Sky.new()
	e.sky.sky_material = ciel
	e.sky.process_mode = Sky.PROCESS_MODE_QUALITY  # les reflets justes dès l'image suivante
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	e.fog_enabled = true
	e.fog_mode = Environment.FOG_MODE_DEPTH
	e.fog_density = 1.0
	e.fog_sky_affect = 0.0
	e.adjustment_enabled = true  # presque comme scripts/ambiance.gd
	e.adjustment_contrast = 1.08
	e.adjustment_saturation = 0.88
	_monde = WorldEnvironment.new()
	_monde.environment = e
	_ambiance = e
	_vue.add_child(_monde)
	_soleil_devant = _soleil(Vector3(-26, 44, 0), Color(0.9, 0.94, 1.0), true)  # rasante, à droite
	_soleil_de_dos = _soleil(Vector3(-28, -140, 0), Color(0.66, 0.78, 1.0), false)
	_torche = OmniLight3D.new()  # un feu qu'on ne voit pas, en bas à gauche
	_torche.light_color = Color(1.0, 0.5, 0.2)
	_torche.light_specular = 0.3
	_vue.add_child(_torche)
	_roche = StandardMaterial3D.new()
	_roche.albedo_texture = _image("res://roche.webp")
	_roche.albedo_color = Color(0.42, 0.5, 0.62)
	_roche.normal_enabled = true
	_roche.normal_texture = _image("res://roche_relief.webp")
	_roche.normal_scale = 1.2
	_roche.roughness = 0.95
	_roche.metallic_specular = 0.2
	_roche.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_camera = Camera3D.new()
	_camera.fov = OUVERTURE
	_vue.add_child(_camera)
	var couche := CanvasLayer.new()
	_vue.add_child(couche)
	_numero = _ligne(couche, 34)
	_nom = _ligne(couche, 15)


# La lumière du jeu à la place des lampes du studio : le vrai soleil, le vrai ciel, la vraie
# exposition. Le modèle est tourné comme s'il regardait le sud, dans la direction de la caméra.
func _allumer(jeu: bool) -> void:
	for lampe: Node3D in [_soleil_devant, _soleil_de_dos, _torche]:
		lampe.visible = not jeu
	if jeu == (_jeu != null and _jeu.is_inside_tree()):
		return
	if jeu:
		_vue.remove_child(_monde)
		if _jeu == null:
			_jeu = load("res://jeu/lumiere.tscn").instantiate()
		_vue.add_child(_jeu)
		var e: Environment = _jeu.get_node("WorldEnvironment").environment
		var soleil: DirectionalLight3D = _jeu.get_node("Sun")
		print("LUMIERE DU JEU %s : soleil %.2f, ambiante %.2f %s, contraste %.2f, saturation %.2f, halo %.2f" % [
			FileAccess.get_file_as_string("res://jeu/version.txt"), soleil.light_energy, e.ambient_light_energy, e.ambient_light_color,
			e.adjustment_contrast, e.adjustment_saturation, e.glow_intensity if e.glow_enabled else 0.0])
	else:
		_vue.remove_child(_jeu)
		_vue.add_child(_monde)


# Les réglages d'une planche : elles peuvent se suivre dans le même lancement.
func _regler(sombre: bool, halo: bool, sans_feu: bool, clair := false, reflets := false) -> Color:
	var r: Dictionary = CLAIR if clair else (NUIT if sombre else JOUR)
	_soleil_devant.light_color = Color(1.0, 0.99, 0.97) if clair else Color(0.9, 0.94, 1.0)
	_soleil_de_dos.light_color = Color(1.0, 1.0, 1.0) if clair else Color(0.66, 0.78, 1.0)
	_roche.albedo_color = Color(0.56, 0.56, 0.56) if clair else Color(0.42, 0.5, 0.62)
	_ambiance.adjustment_saturation = 1.0 if clair else 0.88
	_ambiance.adjustment_contrast = 1.0 if clair else 1.08
	var ciel: ProceduralSkyMaterial = _ambiance.sky.sky_material
	ciel.sky_top_color = r["haut"]
	ciel.sky_horizon_color = r["brume"]
	ciel.ground_horizon_color = r["brume"]
	ciel.ground_bottom_color = r["bas"]
	_ambiance.fog_light_color = r["brume"]
	_ambiance.ambient_light_energy = r["ambiante"] / (2.0 if reflets else 1.0)
	ciel.energy_multiplier = 2.0 if reflets else 1.0  # le fer sombre reflète un ciel plus clair
	_torche.visible = _torche.visible and not sans_feu
	_soleil_devant.light_energy = r["soleil"]
	_soleil_de_dos.light_energy = r["contour"]
	_ambiance.glow_enabled = halo  # les valeurs du jeu : « halo » dans scripts/bdd/data/ambiance.json
	_ambiance.glow_intensity = 0.35
	_ambiance.glow_hdr_threshold = 1.0
	_ambiance.glow_bloom = 0.0
	return r["brume"]


func _soleil(angles: Vector3, teinte: Color, ombre: bool) -> DirectionalLight3D:
	var soleil := DirectionalLight3D.new()
	soleil.rotation_degrees = angles
	soleil.light_specular = 0.4  # sinon les peaux lisses deviennent blanches
	soleil.light_color = teinte
	soleil.shadow_enabled = ombre
	soleil.shadow_blur = 2.5
	soleil.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	_vue.add_child(soleil)
	return soleil


func _image(chemin: String) -> ImageTexture:
	var image := Image.load_from_file(ProjectSettings.globalize_path(chemin))
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


func _ligne(couche: CanvasLayer, taille: int) -> Label:
	var ligne := Label.new()
	ligne.add_theme_font_size_override("font_size", taille)
	ligne.add_theme_color_override("font_outline_color", Color(0.1, 0.1, 0.1))
	ligne.add_theme_constant_override("outline_size", 6)
	ligne.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	couche.add_child(ligne)
	return ligne


func _placer(ligne: Label, haut: int) -> void:
	ligne.position = Vector2(0, haut)
	ligne.size = Vector2(_case.x, 20)


# --- Un modèle ----------------------------------------------------------------------

# Rend ce qui ne va pas, ou "".
func _poser(fiche: Dictionary, numero: int, avec_heros: bool) -> String:
	for garde: Node3D in [_modele, _temoin]:
		if garde != null and garde.get_parent() != null:
			garde.get_parent().remove_child(garde)
	if _scene != null:
		_scene.free()
	_scene = Node3D.new()
	_vue.add_child(_scene)
	_numero.text = str(numero) if numero > 0 else ""
	_nom.text = fiche["nom"]
	if _fichier != fiche["fichier"]:
		if _modele != null:
			_modele.free()
		_fichier = fiche["fichier"]
		_modele = _charger("res://modeles/" + _fichier)
	if _modele == null:
		return "illisible"
	var modele := _modele
	var tourne := Node3D.new()  # la taille et l'angle, sans toucher au modèle
	_scene.add_child(tourne)
	tourne.add_child(modele)
	if fiche.has("axe"):  # un modèle couché : on le redresse
		var axe: Array = fiche["axe"]
		modele.rotation_degrees = Vector3(axe[0], axe[1], axe[2])
	for os: Skeleton3D in modele.find_children("*", "Skeleton3D", true, false):
		os.reset_bone_poses()  # il a pu servir pour un autre geste
	var caches: Array = fiche.get("sans", [])
	var noms := PackedStringArray()
	for maille: MeshInstance3D in _mailles(modele):
		maille.visible = not caches.has(str(maille.name))
		noms.append(maille.name)
	if noms.size() > 1:
		print("   morceaux de %s : %s" % [fiche["nom"], ", ".join(noms.slice(0, 30))])
	var probleme := _animer(modele, fiche.get("anim", ""), float(fiche.get("instant", 0.0)))
	var points := _contour(modele)
	if points.is_empty():
		return "rien à voir dedans"
	var boite := _boite(points)
	var facteur := 1.0
	if fiche.has("haut"):
		facteur = float(fiche["haut"]) / maxf(boite.size.y, 0.0001)
	elif fiche.has("long"):
		facteur = float(fiche["long"]) / maxf(maxf(boite.size.x, boite.size.z), 0.0001)
	elif boite.size.y < 0.2 or boite.size.y > 40.0:  # pas en mètres : ramené à 2 m
		facteur = 2.0 / maxf(boite.size.y, 0.0001)
	var angle := deg_to_rad(float(fiche.get("angle", 25.0)))
	tourne.transform = Transform3D(Basis(Vector3.UP, angle).scaled(Vector3.ONE * facteur), Vector3.ZERO)
	points = _contour(modele)
	boite = _boite(points)
	tourne.position = -Vector3(boite.get_center().x, boite.position.y, boite.get_center().z)
	for i in points.size():
		points[i] += tourne.position
	boite.position += tourne.position
	var zoom := float(fiche.get("zoom", 1.0))
	if avec_heros and zoom <= 1.0:
		points.append_array(_poser_le_temoin(boite))
	_cadrer(points, zoom, float(fiche.get("vise", 0.5)), boite)
	_sol(boite)
	_nom.text = "%s   haut %.1f m, long %.1f m%s" % [fiche["nom"], boite.size.y, maxf(boite.size.x, boite.size.z),
		"" if fiche.get("anim", "") == "" else "   %s à %.1f s" % [fiche["anim"], float(fiche.get("instant", 0.0))]]
	return probleme


func _charger(chemin: String) -> Node3D:
	if chemin.ends_with(".scn"):  # habillé par le jeu (habiller_comme_le_jeu.gd)
		var paquet := load(chemin) as PackedScene
		var habille := paquet.instantiate() as Node3D if paquet != null else null
		if habille != null:
			_alleger(habille)
		return habille
	var etat := GLTFState.new()
	etat.set("handle_binary_image", 3)  # textures gardées telles quelles : les compresser prend des secondes
	etat.set("handle_binary_image_mode", 3)
	var document := GLTFDocument.new()
	if document.append_from_file(ProjectSettings.globalize_path(chemin), etat) != OK:
		return null
	var scene := document.generate_scene(etat) as Node3D
	if scene != null:
		_alleger(scene)
	return scene


# Des textures plus petites et avec leurs réductions : la photo est nette et tient dans la carte.
func _alleger(scene: Node) -> void:
	var faites := {}
	for maille: MeshInstance3D in _mailles(scene):
		for i in maille.mesh.get_surface_count():
			var matiere := maille.get_active_material(i) as BaseMaterial3D
			if matiere == null or faites.has(matiere):
				continue
			faites[matiere] = true
			for t in BaseMaterial3D.TEXTURE_MAX:
				var texture := matiere.get_texture(t)
				if texture == null:
					continue
				if not faites.has(texture):
					var image := texture.get_image()
					if image == null:
						continue
					if image.is_compressed():
						image.decompress()
					var trop := maxi(image.get_width(), image.get_height()) / float(TEXTURE_MAX)
					if trop > 1.0:
						image.resize(maxi(int(image.get_width() / trop), 1), maxi(int(image.get_height() / trop), 1), Image.INTERPOLATE_BILINEAR)
					image.generate_mipmaps()
					faites[texture] = ImageTexture.create_from_image(image)
				matiere.set_texture(t, faites[texture])


func _mailles(scene: Node) -> Array:
	return scene.find_children("*", "MeshInstance3D", true, false).filter(func(m: MeshInstance3D) -> bool: return m.mesh != null)


func _animer(modele: Node, anim: String, instant: float) -> String:
	if anim == "":
		return ""
	for lecteur: AnimationPlayer in modele.find_children("*", "AnimationPlayer", true, false):
		for nom in lecteur.get_animation_list():
			# Godot change les points et les barres des noms en tirets bas.
			if nom == anim or nom.validate_node_name().to_lower() == anim.validate_node_name().to_lower():
				lecteur.play(nom)
				lecteur.seek(instant, true)
				lecteur.pause()
				return ""
		return "pas d'animation « %s ». Il a : %s" % [anim, ", ".join(lecteur.get_animation_list())]
	return "aucune animation dans ce fichier"


# Les points du modèle dans sa pose. Trop lourd à calculer : la boîte de ce que porte chaque os.
func _contour(modele: Node) -> PackedVector3Array:
	var points := PackedVector3Array()
	for maille: MeshInstance3D in _mailles(modele):
		if not maille.is_visible_in_tree():
			continue
		var os := maille.get_node_or_null(maille.skeleton) as Skeleton3D
		if os == null or maille.skin == null:
			_coins(points, maille.global_transform, maille.get_aabb())
			continue
		os.notification(Skeleton3D.NOTIFICATION_UPDATE_SKELETON)  # la pose, tout de suite
		var fige := maille.bake_mesh_from_current_skeleton_pose()
		if fige != null and fige.get_surface_count() > 0:
			for i in fige.get_surface_count():
				var sommets: PackedVector3Array = fige.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]
				var pas := ceili(sommets.size() / 60000.0)
				for s in range(0, sommets.size(), maxi(pas, 1)):
					points.append(maille.global_transform * sommets[s])
			continue
		for i in maille.mesh.get_surface_count():
			var boites: Array = RenderingServer.mesh_get_surface(maille.mesh.get_rid(), i).get("bone_aabbs", [])
			for b in mini(boites.size(), maille.skin.get_bind_count()):
				if boites[b].size.x < 0.0 or boites[b].size == Vector3.ZERO:
					continue
				var rang := maille.skin.get_bind_bone(b)
				if rang < 0:
					rang = os.find_bone(maille.skin.get_bind_name(b))
				if rang >= 0:
					_coins(points, os.global_transform * os.get_bone_global_pose(rang) * maille.skin.get_bind_pose(b), boites[b])
	return points


func _coins(points: PackedVector3Array, repere: Transform3D, boite: AABB) -> void:
	for c in 8:
		points.append(repere * boite.get_endpoint(c))


func _boite(points: PackedVector3Array) -> AABB:
	var boite := AABB(points[0], Vector3.ZERO)
	for p in points:
		boite = boite.expand(p)
	return boite


# La silhouette humaine de 1,80 m, debout à droite du modèle. Faite par silhouette.py.
func _poser_le_temoin(a_cote: AABB) -> PackedVector3Array:
	if _temoin == null:
		_temoin = _charger("res://silhouette.glb")
	_temoin.position = Vector3.ZERO
	_temoin.rotation.y = deg_to_rad(-12.0)
	_scene.add_child(_temoin)
	var boite := _boite(_contour(_temoin))
	_temoin.position = Vector3(a_cote.end.x + ECART - boite.position.x, -boite.position.y, a_cote.get_center().z)
	return _contour(_temoin)


# --- Le cadre et le sol ----------------------------------------------------------------

func _cadrer(points: PackedVector3Array, zoom: float, vise: float, boite: AABB) -> void:
	var repere := Basis.from_euler(Vector3(deg_to_rad(-ELEVATION), 0.0, 0.0))
	var pente := tan(deg_to_rad(OUVERTURE / 2.0))
	var utile := Vector2(pente * _case.x / _case.y, pente * (_case.y - BANDE) / _case.y) * 0.94
	var vus := PackedVector3Array()
	for p in points:
		vus.append(p * repere)  # dans les axes de la caméra
	# Le plus petit recul qui montre tout : pour chaque bord, le point qui le touche.
	var gauche := -INF
	var droite := -INF
	var dessous := -INF
	var dessus := -INF
	for p in vus:
		gauche = maxf(gauche, p.z - p.x / utile.x)
		droite = maxf(droite, p.z + p.x / utile.x)
		dessous = maxf(dessous, p.z - p.y / utile.y)
		dessus = maxf(dessus, p.z + p.y / utile.y)
	var recul := maxf((gauche + droite) / 2.0, (dessous + dessus) / 2.0)
	var centre := Vector2((droite - gauche) / 2.0 * utile.x, (dessus - dessous) / 2.0 * utile.y)
	_camera.fov = OUVERTURE
	if zoom > 1.0:
		var cible := Vector3(0.0, boite.position.y + boite.size.y * vise, 0.0) * repere
		centre = Vector2(cible.x, cible.y)
		_camera.fov = rad_to_deg(atan(pente / zoom)) * 2.0
	var loin := recul - (Vector3(boite.get_center()) * repere).z
	centre.y -= loin * tan(deg_to_rad(_camera.fov / 2.0)) * BANDE / _case.y  # la place du texte
	_camera.near = loin * 0.02
	_camera.far = loin * 60.0
	_camera.transform = Transform3D(repere, repere * Vector3(centre.x, centre.y, recul))
	print("CAMERA " + var_to_str({"fov": _camera.fov, "camera": _camera.transform, "pied": _modele.get_parent().position}).replace("\n", " "))
	_ambiance.fog_depth_begin = loin * 0.95
	_ambiance.fog_depth_end = loin * 3.2
	for soleil in _vue.find_children("*", "DirectionalLight3D", false, false):
		soleil.directional_shadow_max_distance = loin * 1.8
	if _jeu != null:  # 70 m comme dans le jeu, plus loin pour un géant photographié de loin
		_jeu.get_node("Sun").directional_shadow_max_distance = maxf(70.0, loin * 1.8)
	# Le feu suit la taille du modèle : même effet sur un loup et sur un dragon.
	var taille := boite.size.length()
	_torche.position = Vector3(-0.55 * taille, 0.12 * taille, 0.5 * taille)
	_torche.omni_range = taille * 1.6
	_torche.light_energy = taille * 0.12


func _sol(boite: AABB) -> void:
	var sol := MeshInstance3D.new()
	var plan := PlaneMesh.new()
	plan.size = Vector2.ONE * (boite.size.length() * 240.0 + 400.0)
	# Une image de roche couvre cinq mètres, plus sous un géant : sinon elle se répète à vue d'œil.
	_roche.uv1_scale = Vector3.ONE * plan.size.x / clampf(boite.size.length() * 0.7, 5.0, 16.0)
	plan.material = _roche
	sol.mesh = plan
	_scene.add_child(sol)
