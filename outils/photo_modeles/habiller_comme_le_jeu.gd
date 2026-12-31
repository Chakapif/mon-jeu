extends SceneTree
## =============================================================================
## habiller_comme_le_jeu.gd — Les modèles sans image, avec la matière que le jeu leur donne
## =============================================================================
##   godot --path . -s res://outils/photo_modeles/habiller_comme_le_jeu.gd -- <dossier> <liste.txt>
## Certains modèles n'ont aucune image dans leur fichier : l'import (matières .tres) ou le code
## du jeu (nature.gd, iles_decor.gd, les plateformes du combat final…) les habille au chargement.
## On ouvre la carte d'essai, les plateformes du combat final et le grand siège, comme
## lister_lieu.gd et tour.gd ; on relève la matière de chaque maillage posé ; puis chaque modèle
## de la liste est chargé comme le jeu le charge, reçoit ces matières, et part en .scn complet
## (images comprises, sans script) dans <dossier>/<n>.scn, pour photo_modeles.py.
## Une ligne par modèle : « HABILLE <chemin> : … ».

const CombatFinal := preload("res://scripts/boss_final/ossature/combat_final.gd")
const TEXTURE_MAX := 2048
const LIEUX := ["air", "eau", "feu", "terre", "foudre", "sauron"]

var _par_maille := {}     # Mesh -> [matières, lieu]
var _par_signature := {}  # signature -> [matières, lieu]
var _images := {}         # Texture2D -> ImageTexture
var _shaders := {}        # Shader -> le même, ses #include recopiés dedans


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	var args := OS.get_cmdline_user_args()
	var dossier: String = args[0]
	var liste := FileAccess.get_file_as_string(args[1]).split("\n", false)
	DirAccess.make_dir_recursive_absolute(dossier)
	root.get_node("Sauvegarde").actif = false
	Catalogue.choisir_reglages("essai")
	print("HABILLER : %d modèles" % liste.size())
	change_scene_to_file("res://scenes/essai.tscn")
	await _attendre_la_scene()
	_relever("essai")
	for lieu: String in LIEUX:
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
	change_scene_to_file("res://scenes/mondes/grand_siege.tscn")
	await _attendre_la_scene()
	for i in 300:
		await process_frame
	_relever("grand_siege")
	var n := 0
	for ligne: String in liste:
		var chemin := ligne.strip_edges()
		if chemin != "":
			_sauver(chemin, "%s/%d.scn" % [dossier, n])
		n += 1
	print("HABILLER FINI")
	quit()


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
	var res := "res://" + chemin
	var scene := load(res) as PackedScene
	if scene == null:
		print("HABILLE %s : ECHEC illisible" % chemin)
		return
	var modele := scene.instantiate() as Node3D
	var total := 0
	var vues := 0
	var lieux := {}
	for vue: MeshInstance3D in modele.find_children("*", "MeshInstance3D", true, false):
		if vue.mesh == null:
			continue
		var trouve: Variant = _par_maille.get(vue.mesh, _par_signature.get(_signature(vue.mesh)))
		for i in vue.mesh.get_surface_count():
			total += 1
			var m: Material = vue.get_active_material(i)
			if trouve != null and i < trouve[0].size() and trouve[0][i] != null:
				m = trouve[0][i]
				lieux[trouve[1]] = true
			if m is ShaderMaterial or (m is BaseMaterial3D and (m as BaseMaterial3D).albedo_texture != null):
				vues += 1
			vue.set_surface_override_material(i, _portable(m))
		vue.material_override = null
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
	print("HABILLE %s : %s, %d surfaces sur %d avec une matière, relevées dans : %s" % [chemin,
		"OK" if etat == OK else "ECHEC sauvegarde %d" % etat, vues, total, ", ".join(lieux.keys()) if not lieux.is_empty() else "rien (import ou fichier seuls)"])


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
		for u: Dictionary in (copie as ShaderMaterial).shader.get_shader_uniform_list():
			var v: Variant = (copie as ShaderMaterial).get_shader_parameter(u["name"])
			if v is Texture2D:
				(copie as ShaderMaterial).set_shader_parameter(u["name"], _image(v))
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
