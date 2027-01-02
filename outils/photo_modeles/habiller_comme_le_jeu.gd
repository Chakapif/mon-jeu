extends SceneTree
## =============================================================================
## habiller_comme_le_jeu.gd — Les modèles sans image, avec la matière que le jeu leur donne
## =============================================================================
##   godot --headless --path . -s res://outils/photo_modeles/habiller_comme_le_jeu.gd -- <dossier> <liste.txt>
## Certains modèles n'ont aucune image dans leur fichier : l'import (matières .tres) ou le code
## du jeu (nature.gd, iles_decor.gd, les plateformes du combat final…) les habille au chargement.
## On ouvre la carte d'essai, les plateformes du combat final et le grand siège, comme
## lister_lieu.gd et tour.gd ; on relève la matière de chaque maillage posé ; puis chaque modèle
## de la liste est chargé comme le jeu le charge, reçoit ces matières, et part en .scn complet
## (images comprises, sans script) dans <dossier>/<n>.scn, pour photo_modeles.py.
## Une ligne par modèle : « HABILLE <chemin> : … ».

const CombatFinal := preload("res://scripts/boss_final/ossature/combat_final.gd")
const Nature := preload("res://scripts/nature.gd")
const HabitsMaison := preload("res://scripts/habits_maison.gd")
const MatieresPierre := preload("res://scripts/lieux/matieres_pierre.gd")
## Posées un moment sur la carte d'essai, pour relever ce qu'elles habillent.
const SCENES := ["res://scenes/canon_realiste.tscn", "res://scenes/meubles/brasero.tscn", "res://scenes/meubles/armoire.tscn",
	"res://scenes/meubles/lustre.tscn"]
const TEXTURE_MAX := 2048
const LIEUX := ["air", "eau", "feu", "terre", "foudre", "sauron"]
# Ceux que seul le jeu en marche habille : on n'ouvre la carte que s'il y en a dans la liste.
const SUR_LA_CARTE := ["assets/iles/", "assets/canon/", "assets/nature/muraille", "assets/portes/", "assets/maison/couverture", "assets/lieux/gnipa/maillon", "assets/lieux/orages/", "assets/dragons/na3ee1/",
	"assets/dragons/vorndrak/yeux", "assets/planeur/"]
const AU_COMBAT_FINAL := ["assets/boss_final/monde/", "assets/boss_final/neant/", "assets/boss_final/terre/", "assets/boss_final/foudre/",
	"assets/boss_final/ver/", "assets/boss_final/roi_dechu/"]
const AU_SIEGE := ["assets/grand_siege/foule", "assets/grand_siege/cavaliers/"]
# Les mondes à part, ouverts comme le grand siège.
const AUX_MONDES := {"assets/lieux/pont_des_sabres/": "res://scenes/mondes/pont_des_sabres.tscn",
	"assets/lieux/arene_vide/": "res://scenes/mondes/arene_vide.tscn", "assets/lieux/gnipa/": "res://scenes/mondes/cour_de_garm.tscn"}

var _par_maille := {}     # Mesh -> [matières, lieu]
var _par_signature := {}  # signature -> [matières, lieu]
var _images := {}         # Texture2D -> ImageTexture
var _shaders := {}        # Shader -> le même, ses #include recopiés dedans
var _nature               # nature.gd hors de la carte : il habille les arbres et les rochers
var _maison               # habits_maison.gd, l'ensemble de la carte d'essai


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	var args := OS.get_cmdline_user_args()
	var dossier: String = args[0]
	var liste := FileAccess.get_file_as_string(args[1]).split("\n", false)
	DirAccess.make_dir_recursive_absolute(dossier)
	# Une fenêtre pour que Godot compile les shaders (sans elle, leurs réglages ne s'enregistrent pas),
	# mais rien n'est dessiné : la carte rendue en logiciel prenait 20 s par image.
	RenderingServer.render_loop_enabled = false
	root.get_node("Sauvegarde").actif = false
	Catalogue.choisir_reglages("essai")
	print("HABILLER : %d modèles" % liste.size())
	var combat_final := _un_de(liste, AU_COMBAT_FINAL)
	var siege := _un_de(liste, AU_SIEGE)
	var mondes: Array = AUX_MONDES.keys().filter(func(d: String) -> bool: return _un_de(liste, [d]))
	var carte := combat_final or siege or not mondes.is_empty() or _un_de(liste, SUR_LA_CARTE)
	print("HABILLER : carte %s, combat final %s, siège %s" % [carte, combat_final, siege])
	if carte:
		await _ouvrir_les_lieux(combat_final, siege)
	for d: String in mondes:
		change_scene_to_file(AUX_MONDES[d])
		await _attendre_la_scene()
		for i in 300:
			await process_frame
		_relever(AUX_MONDES[d].get_file())
	_nature = Nature.new()
	var reglages: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(HabitsMaison.REGLAGES))
	_maison = HabitsMaison.new(reglages, reglages["ensemble"])
	var n := 0
	for ligne: String in liste:
		var chemin := ligne.strip_edges()
		if chemin != "":
			_sauver(chemin, "%s/%d.scn" % [dossier, n])
		n += 1
	print("HABILLER FINI")
	_nature.free()
	quit()


static func _un_de(liste: PackedStringArray, debuts: Array) -> bool:
	for chemin: String in liste:
		for debut: String in debuts:
			if chemin.begins_with(debut):
				return true
	return false


func _ouvrir_les_lieux(combat_final: bool, siege: bool) -> void:
	change_scene_to_file("res://scenes/essai.tscn")
	await _attendre_la_scene()
	_relever("essai")
	for chemin: String in SCENES:
		if not ResourceLoader.exists(chemin):
			continue
		var posee := (load(chemin) as PackedScene).instantiate()
		current_scene.add_child(posee)
		for i in 30:
			await process_frame
		_relever(chemin.get_file())
		posee.queue_free()
	for lieu: String in (LIEUX if combat_final else []):
		var combat := CombatFinal.new()
		current_scene.add_child(combat)
		combat.essai.commencer()
		if lieu == "sauron":
			combat.aller_a_la_phase(1)
		else:
			combat.aller_a_la_plateforme(lieu)
		for i in 400:
			await physics_frame
		_relever(lieu)
		combat.arreter()
		combat.free()
		for i in 10:
			await process_frame
	if siege:
		change_scene_to_file("res://scenes/mondes/grand_siege.tscn")
		await _attendre_la_scene()
		for i in 300:
			await process_frame
		_relever("grand_siege")


func _attendre_la_scene() -> void:
	for i in 1500:
		await process_frame
		if current_scene != null and current_scene.is_node_ready() and i > 120:
			break


# --- Ce que le jeu a posé -------------------------------------------------------------

func _relever(lieu: String) -> void:
	var avant := _par_maille.size()
	for g: Node in root.find_children("*", "GeometryInstance3D", true, false):
		var maille: Mesh = null
		if g is MeshInstance3D:
			maille = (g as MeshInstance3D).mesh
		elif g is MultiMeshInstance3D and (g as MultiMeshInstance3D).multimesh != null:
			maille = (g as MultiMeshInstance3D).multimesh.mesh
		if maille == null or _par_maille.has(maille):
			continue
		var matieres := []
		for i in maille.get_surface_count():
			var m: Material = null
			if g is MeshInstance3D:
				m = (g as MeshInstance3D).get_active_material(i)
			else:
				m = (g as GeometryInstance3D).material_override
				if m == null:
					m = maille.surface_get_material(i)
			matieres.append(m)
		_par_maille[maille] = [matieres, lieu]
		var sig := _signature(maille)
		if not _par_signature.has(sig) or _habille(_par_signature[sig][0]) < _habille(matieres):
			_par_signature[sig] = [matieres, lieu]
	print("RELEVE %s : %d maillages de plus" % [lieu, _par_maille.size() - avant])


func _signature(maille: Mesh) -> String:
	var mots := PackedStringArray([str(maille.get_surface_count())])
	if maille is ArrayMesh:
		for i in maille.get_surface_count():
			mots.append(str((maille as ArrayMesh).surface_get_array_len(i)))
	var b := maille.get_aabb()
	mots.append("%.3f,%.3f,%.3f,%.3f,%.3f,%.3f" % [b.position.x, b.position.y, b.position.z, b.size.x, b.size.y, b.size.z])
	return "|".join(mots)


# Combien de surfaces ont une vraie matière : une image, ou une matière du jeu (shader).
static func _habille(matieres: Array) -> int:
	var n := 0
	for m: Variant in matieres:
		if m is ShaderMaterial or (m is BaseMaterial3D and (m as BaseMaterial3D).albedo_texture != null):
			n += 1
	return n


# --- Un modèle, comme le jeu le pose ---------------------------------------------------

func _sauver(chemin: String, sortie: String) -> void:
	var modele := _instancier(chemin)
	if modele == null:
		print("HABILLE %s : ECHEC illisible" % chemin)
		return
	var total := 0
	var vues := 0
	var colores := 0  # surfaces qui ne sont pas blanches ou grises sans rien
	var lieux := {}
	var geste := _repos(modele)
	if geste != "":
		FileAccess.open(sortie.get_basename() + ".anim", FileAccess.WRITE).store_string(geste)
	for vue: MeshInstance3D in modele.find_children("*", "MeshInstance3D", true, false):
		if vue.mesh == null:
			continue
		var trouve: Variant = _par_maille.get(vue.mesh, _par_signature.get(_signature(vue.mesh)))
		var a_soi: Variant = vue.get_meta("habit", null)  # posé par un habilleur du jeu, ci-dessous
		if a_soi != null:
			trouve = a_soi
		for i in vue.mesh.get_surface_count():
			total += 1
			var m: Material = vue.get_active_material(i)
			if trouve != null and i < trouve[0].size() and trouve[0][i] != null:
				m = trouve[0][i]
				lieux[trouve[1]] = true
			if m is ShaderMaterial or (m is BaseMaterial3D and (m as BaseMaterial3D).albedo_texture != null):
				vues += 1
			if not _sans_matiere(m):
				colores += 1
			vue.set_surface_override_material(i, _portable(m))
		vue.material_override = null
		vue.remove_meta("habit")
	for n: Node in [modele] + modele.find_children("*", "", true, false):
		n.set_script(null)
		if n != modele:
			n.owner = modele
	modele.scene_file_path = ""
	var paquet := PackedScene.new()
	var etat := paquet.pack(modele)
	if etat == OK:
		etat = ResourceSaver.save(paquet, sortie, ResourceSaver.FLAG_BUNDLE_RESOURCES | ResourceSaver.FLAG_COMPRESS)
	modele.free()
	if colores == 0:  # tout blanc ou gris uni : il fausserait le classement
		FileAccess.open(sortie.get_basename() + ".blanc", FileAccess.WRITE).store_string(
			"sans matière : %d surfaces, aucune image, aucune couleur, rien relevé dans le jeu" % total)
	print("HABILLE %s : %s, %d surfaces sur %d avec une matière, %d colorées, geste « %s », relevées dans : %s" % [chemin,
		"OK" if etat == OK else "ECHEC sauvegarde %d" % etat, vues, total, colores, geste,
		", ".join(lieux.keys()) if not lieux.is_empty() else "rien (import ou fichier seuls)"])


# Une matière qui se suffit : ses images en ImageTexture, pour un .scn lu hors du jeu.
func _portable(m: Material) -> Material:
	if m == null:
		return null
	var copie := m.duplicate() as Material
	if copie is BaseMaterial3D:
		for t in BaseMaterial3D.TEXTURE_MAX:
			var tex := (copie as BaseMaterial3D).get_texture(t)
			if tex != null:
				(copie as BaseMaterial3D).set_texture(t, _image(tex))
	elif copie is ShaderMaterial and (copie as ShaderMaterial).shader != null:
		(copie as ShaderMaterial).shader = _shader_seul((copie as ShaderMaterial).shader)
		# Sans fenêtre, Godot ne compile pas le shader et ne donne pas ses uniformes : on les lit dans son code.
		var code := _deplier((m as ShaderMaterial).shader.code, (m as ShaderMaterial).shader.resource_path.get_base_dir())
		var noms := RegEx.create_from_string("uniform\\s+(?:\\w+\\s+)*?\\w+\\s+(\\w+)\\s*[:;=\\[]")
		for trouve: RegExMatch in noms.search_all(code):
			var nom := trouve.get_string(1)
			var v: Variant = (copie as ShaderMaterial).get_shader_parameter(nom)
			if v is Texture2D:
				(copie as ShaderMaterial).set_shader_parameter(nom, _image(v))
			elif v is TextureLayered and (v as TextureLayered).get_layered_type() == TextureLayered.LAYERED_TYPE_2D_ARRAY:
				(copie as ShaderMaterial).set_shader_parameter(nom, _couches(v))
	if copie.next_pass != null:
		copie.next_pass = _portable(copie.next_pass)
	return copie


func _image(tex: Texture2D) -> Texture2D:
	if tex is ImageTexture or tex is NoiseTexture2D or tex is GradientTexture1D or tex is GradientTexture2D:
		return tex
	if _images.has(tex):
		return _images[tex]
	var image: Image = null
	var source := tex.resource_path
	if source != "" and not "::" in source and source.get_extension() in ["png", "jpg", "jpeg", "webp"]:
		image = Image.load_from_file(ProjectSettings.globalize_path(source))
	if image == null:
		image = tex.get_image()
	if image == null:
		print("   image illisible : ", source)
		_images[tex] = tex
		return tex
	if image.is_compressed():
		image.decompress()
	var trop := maxi(image.get_width(), image.get_height()) / float(TEXTURE_MAX)
	if trop > 1.0:
		image.resize(maxi(int(image.get_width() / trop), 1), maxi(int(image.get_height() / trop), 1), Image.INTERPOLATE_BILINEAR)
	image.generate_mipmaps()
	_images[tex] = ImageTexture.create_from_image(image)
	return _images[tex]


# Hors du jeu, un #include ne trouverait pas son fichier : on le recopie dans le code.
func _shader_seul(shader: Shader) -> Shader:
	if not "#include" in shader.code:
		return shader
	if not _shaders.has(shader):
		var seul := Shader.new()
		seul.code = _deplier(shader.code, shader.resource_path.get_base_dir())
		_shaders[shader] = seul
	return _shaders[shader]


func _deplier(code: String, dossier: String) -> String:
	var lignes := PackedStringArray()
	for ligne: String in code.split("\n"):
		var propre := ligne.strip_edges()
		if propre.begins_with("#include"):
			var nom := propre.get_slice("\"", 1)
			var chemin := nom if nom.begins_with("res://") else dossier.path_join(nom)
			lignes.append(_deplier(FileAccess.get_file_as_string(chemin), chemin.get_base_dir()))
		else:
			lignes.append(ligne)
	return "\n".join(lignes)


# --- Ceux que le jeu habille sans les poser sur la carte au départ --------------------

func _instancier(chemin: String) -> Node3D:
	if chemin.begins_with("banque/"):  # hors du jeu (.gdignore) : lu comme le fichier
		return _banque(chemin)
	var scene := load("res://" + chemin) as PackedScene
	if scene == null:
		return null
	var modele := scene.instantiate() as Node3D
	var nom := chemin.get_file().get_basename()
	if chemin.begins_with("assets/nature/"):
		_nature.maillage(nom)  # nature.gd met sa matière sur le maillage même
		_habit(modele, "nature.gd")
	elif chemin.begins_with("assets/maison/"):
		_par_nom(modele, _maison._matieres, "habits_maison.gd")
	elif chemin.begins_with("assets/lieux/arene_vide/"):
		MatieresPierre.habiller(modele)
		_habit(modele, "matieres_pierre.gd")
	return modele


# La matière active de chaque surface, notée comme si on l'avait relevée sur la carte.
func _habit(modele: Node, qui: String) -> void:
	for vue: MeshInstance3D in modele.find_children("*", "MeshInstance3D", true, false):
		if vue.mesh != null:
			var matieres := []
			for i in vue.mesh.get_surface_count():
				matieres.append(vue.get_active_material(i))
			vue.set_meta("habit", [matieres, qui])


# Comme habits_maison.gd : chaque surface prend la matière qui porte son nom.
func _par_nom(modele: Node, matieres: Dictionary, qui: String) -> void:
	for vue: MeshInstance3D in modele.find_children("*", "MeshInstance3D", true, false):
		if vue.mesh == null:
			continue
		var liste := []
		for i in vue.mesh.get_surface_count():
			var m := vue.mesh.surface_get_material(i)
			liste.append(matieres.get(m.resource_name) if m != null and matieres.has(m.resource_name) else m)
		vue.set_meta("habit", [liste, qui])


# La banque n'est pas importée : le fichier seul, puis l'habit décrit à côté de lui.
func _banque(chemin: String) -> Node3D:
	var etat := GLTFState.new()
	var document := GLTFDocument.new()
	if document.append_from_file(ProjectSettings.globalize_path("res://" + chemin), etat) != OK:
		return null
	var modele := document.generate_scene(etat) as Node3D
	if modele == null:
		return null
	if chemin.begins_with("banque/maison-torchis/"):
		_par_nom(modele, _torchis(), "banque/maison-torchis/habit.json")
	elif chemin.get_file().begins_with("sapin_vieux") or chemin.get_file().begins_with("buisson_sapin"):
		var arbre: Material = _nature._matiere("arbre")  # SOURCES.md : l'image des arbres de nature/
		for vue: MeshInstance3D in modele.find_children("*", "MeshInstance3D", true, false):
			vue.set_meta("habit", [range(vue.mesh.get_surface_count()).map(func(_i: int) -> Material: return arbre), "nature.gd, arbre"])
	elif chemin.get_file().begins_with("fougere"):
		var fougere := StandardMaterial3D.new()  # choix provisoire : son image, découpée, des deux côtés
		fougere.albedo_texture = ImageTexture.create_from_image(Image.load_from_file(ProjectSettings.globalize_path(
			"res://banque/polyhaven/foret-du-nord/fougere.webp")))
		fougere.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		fougere.cull_mode = BaseMaterial3D.CULL_DISABLED
		fougere.roughness = 0.9
		for vue: MeshInstance3D in modele.find_children("*", "MeshInstance3D", true, false):
			vue.set_meta("habit", [range(vue.mesh.get_surface_count()).map(func(_i: int) -> Material: return fougere), "fougere.webp"])
	return modele


# Les matières de la chaumière, comme habits_maison.gd les ferait si elle était branchée.
func _torchis() -> Dictionary:
	var habit: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://banque/maison-torchis/habit.json"))
	var teintes: Dictionary = habit["ensembles"]["torchis"]["teintes"]
	var matieres: Dictionary = _maison._matieres.duplicate()
	for nom: String in teintes:
		if matieres.has(nom):
			matieres[nom] = (matieres[nom] as StandardMaterial3D).duplicate()
			(matieres[nom] as StandardMaterial3D).albedo_color = Color(teintes[nom][0], teintes[nom][1], teintes[nom][2]).linear_to_srgb()
	for nom: String in habit["matieres"]:
		var r: Dictionary = habit["matieres"][nom]
		var m := StandardMaterial3D.new()
		m.resource_name = nom
		m.vertex_color_use_as_albedo = true
		m.roughness = 0.95
		m.metallic_specular = 0.25
		var teinte: Array = teintes.get(nom, [1.0, 1.0, 1.0])
		m.albedo_color = Color(teinte[0], teinte[1], teinte[2]).linear_to_srgb()
		var dossier := "res://banque/maison-torchis/images/"
		m.albedo_texture = ImageTexture.create_from_image(Image.load_from_file(ProjectSettings.globalize_path(dossier + r["image"] + ".webp")))
		m.normal_enabled = true
		m.normal_texture = ImageTexture.create_from_image(Image.load_from_file(ProjectSettings.globalize_path(dossier + r["image"] + "_relief.webp")))
		m.normal_scale = r["relief"]
		m.uv1_scale = Vector3(1.0 / float(r["metres"][0]), 1.0 / float(r["metres"][1]), 1.0)
		if r.get("deux_faces", false):
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
		matieres[nom] = m
	return matieres


func _couches(tex: TextureLayered) -> Variant:
	if not _images.has(tex):
		var images: Array[Image] = []
		for i in tex.get_layers():
			var image := tex.get_layer_data(i)
			if image == null:
				print("   couches illisibles : ", tex.resource_path)
				return null
			if image.is_compressed():
				image.decompress()
			images.append(image)
		var couches := Texture2DArray.new()
		couches.create_from_images(images)
		_images[tex] = couches
	return _images[tex]


# Blanche ou grise, sans image ni couleur des sommets : la matière n'est pas là.
static func _sans_matiere(m: Material) -> bool:
	if m == null:
		return true
	if not m is BaseMaterial3D:
		return false  # un shader du jeu
	var b := m as BaseMaterial3D
	if b.albedo_texture != null or b.vertex_color_use_as_albedo or (b.emission_enabled and b.emission_texture != null):
		return false
	var c := b.albedo_color
	return c.s < 0.12 and c.v > 0.55


# La pose de repos, si le fichier en a une : plutôt que les bras en croix.
static func _repos(modele: Node) -> String:
	var noms := PackedStringArray()
	for lecteur: AnimationPlayer in modele.find_children("*", "AnimationPlayer", true, false):
		noms.append_array(lecteur.get_animation_list())
	for mot: String in ["idle", "repos", "attente", "stand", "breath", "sol"]:
		for nom: String in noms:
			if mot in nom.to_lower() and not ":" in nom and not "attack" in nom.to_lower():
				return nom
	return ""
