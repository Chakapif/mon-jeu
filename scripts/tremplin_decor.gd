extends Node3D
## =============================================================================
## tremplin_decor.gd — Le tremplin sans son anneau lumineux (système iles_realistes)
## =============================================================================
## Posé par tremplin.gd, qui garde la zone et l'envol. Deux dessins au choix dans
## bdd/data/iles_realistes.json, « tremplin / version » :
##   a : la pierre du vent, un disque gravé et sa langue de pierre tournée vers le vide ;
##   b : les mâts du vent, une couronne de mâts dont le souffle dresse les toiles.
## D'autres attendent un choix (« idees ») : c, la faille et son geyser ; d, le trébuchet ; e, la main
## du géant (outils/iles/tremplins_idees.py) ; f, le geyser entre des rochers numérisés
## (outils/iles/tremplins_trouves.py) ; g, une catapulte ; h, un trébuchet (outils/iles/engins.py).
## d, e, g et h bougent quand le héros part.
## Dans a, b et c, une colonne de poussière et de feuilles monte : on la voit de loin. Dans f, de la vapeur seule. Éteint,
## plus rien ne monte et les toiles pendent. Rien de solide.

const CHEMIN := "res://scripts/bdd/data/iles_realistes.json"
const Decor := preload("res://scripts/iles_decor.gd")

static var _matieres := {}

var version := ""  # vide : celle des réglages
var _souffle: MeshInstance3D
var _feuilles: MeshInstance3D
var _toiles: ShaderMaterial
var _vapeur: CPUParticles3D
var _mobile: Node3D  # ce qui bouge au départ du héros
var _pendus := {}  # contrepoids et fronde, toujours d'aplomb : nom -> nœud
var _idee := {}
var _elan: Tween


func _ready() -> void:
	var tout: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN))
	var r: Dictionary = tout["tremplin"]
	if version == "":
		version = r["version"]
	_preparer(tout)
	_idee = r["idees"].get(version, {})
	if not _idee.is_empty():
		_poser_l_idee(tout, r)
		return
	var modele := MeshInstance3D.new()
	modele.name = "Modele"
	modele.mesh = Decor._lire(tout["dossier"] + "tremplin_%s.glb" % version)
	for s in modele.mesh.get_surface_count():
		var nom := ["pierre", "ouvrage", "ruban"][s] as String
		var matiere: ShaderMaterial = _matieres[nom]
		if nom == "ruban":
			matiere = matiere.duplicate()  # chaque tremplin s'éteint seul
			_toiles = matiere
		modele.set_surface_override_material(s, matiere)
	modele.extra_cull_margin = 1.0
	add_child(modele)
	_faire_monter_l_air(r)


func _faire_monter_l_air(r: Dictionary) -> void:
	_souffle = MeshInstance3D.new()
	_souffle.name = "Colonne"
	_souffle.mesh = _colonne(r["colonne"][0], r["colonne"][1], r["colonne"][2])
	_souffle.material_override = _matieres["souffle"]
	_souffle.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_souffle)
	_feuilles = MeshInstance3D.new()
	_feuilles.name = "Feuilles"
	_feuilles.mesh = _des_feuilles(r)
	_feuilles.material_override = _matieres["feuilles"]
	_feuilles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_feuilles.custom_aabb = AABB(Vector3(-3, 0, -3), Vector3(6, r["colonne"][2], 6))
	_feuilles.visibility_range_end = 90.0
	add_child(_feuilles)


## c, d ou e : un modèle fixe et, pour les deux derniers, ce qui tourne autour d'un pivot.
func _poser_l_idee(tout: Dictionary, r: Dictionary) -> void:
	var base: String = tout["dossier"] + "tremplin_%s" % version
	add_child(_morceau(base + ".glb"))
	if _idee.has("pivot"):
		_mobile = _morceau(base + "_mobile.glb")
		_mobile.position = _vecteur(_idee["pivot"])
		add_child(_mobile)
	for nom: String in ["pendu", "fronde"]:
		if _idee.has(nom):
			_pendus[nom] = _morceau(base + "_%s.glb" % nom)
			add_child(_pendus[nom])
	if _mobile != null:
		_tourner(0.0)
	if _idee["souffle"]:
		_faire_monter_l_air(r)
	if _idee.has("vapeur"):
		_vapeur = _geyser(tout["dossier"], _idee["vapeur"])
		add_child(_vapeur)


static func _vecteur(v: Array) -> Vector3:
	return Vector3(v[0], v[1], v[2])


func _morceau(chemin: String) -> MeshInstance3D:
	var noeud := MeshInstance3D.new()
	noeud.mesh = Decor._lire(chemin)
	for s in noeud.mesh.get_surface_count():
		var origine := noeud.mesh.surface_get_material(s)
		var nom: String = {"roche": "brute"}.get(origine.resource_name, origine.resource_name)
		noeud.set_surface_override_material(s, _matieres[nom] if _matieres.has(nom) else _assombrir(origine))
	return noeud


## La matière d'un modèle trouvé, mise dans la lumière des îles.
func _assombrir(origine: BaseMaterial3D) -> BaseMaterial3D:
	var matiere: BaseMaterial3D = origine.duplicate()
	var t: Array = _idee["teinte"]
	matiere.albedo_color = origine.albedo_color * Color(t[0], t[1], t[2])
	matiere.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT_WRAP
	matiere.metallic_specular = 0.2
	matiere.emission_enabled = true
	matiere.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
	matiere.emission_texture = matiere.albedo_texture
	matiere.emission = matiere.albedo_color
	matiere.emission_energy_multiplier = 0.18
	return matiere


## Des bouffées de vapeur, poussées par la pression.
static func _geyser(dossier: String, r: Dictionary) -> CPUParticles3D:
	var matiere := StandardMaterial3D.new()
	matiere.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	matiere.vertex_color_use_as_albedo = true
	matiere.albedo_texture = load(dossier + "vapeur.webp")
	matiere.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	matiere.billboard_keep_scale = true
	matiere.particles_anim_h_frames = 2
	matiere.particles_anim_v_frames = 2
	var carre := QuadMesh.new()
	carre.material = matiere
	var jet := CPUParticles3D.new()
	jet.name = "Geyser"
	jet.mesh = carre
	jet.amount = int(r["nombre"])
	jet.lifetime = r["duree"]
	jet.preprocess = r["duree"]
	jet.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	jet.emission_box_extents = _vecteur(r["bouche"])
	jet.position = _vecteur(r["place"])
	jet.direction = Vector3.UP
	jet.spread = 7.0
	jet.gravity = Vector3(0, -1.0, 0)
	jet.damping_min = 1.5
	jet.damping_max = 3.0
	jet.initial_velocity_min = r["vitesse"][0]
	jet.initial_velocity_max = r["vitesse"][1]
	jet.angle_max = 360.0
	jet.angular_velocity_min = -30.0
	jet.angular_velocity_max = 30.0
	jet.anim_offset_max = 1.0
	jet.scale_amount_min = r["taille"][0]
	jet.scale_amount_max = r["taille"][1]
	var grossit := Curve.new()
	grossit.add_point(Vector2(0, 0.25))
	grossit.add_point(Vector2(1, 1))
	jet.scale_amount_curve = grossit
	var teinte := Color(r["teinte"][0], r["teinte"][1], r["teinte"][2])
	var passage := Gradient.new()
	passage.offsets = PackedFloat32Array([0.0, 0.08, 0.45, 1.0])
	passage.colors = PackedColorArray([Color(teinte, 0.0), Color(teinte, r["teinte"][3]), Color(teinte * 0.85, r["teinte"][3] * 0.55), Color(teinte * 0.7, 0.0)])
	jet.color_ramp = passage
	return jet


## Le héros part : la machine ou le géant donne le coup, attend, puis revient lentement.
func lancer() -> void:
	if _mobile == null:
		return
	if _elan != null:
		_elan.kill()
	_elan = create_tween()
	_elan.tween_method(_tourner, 0.0, 1.0, _idee["monte"]).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_elan.tween_interval(_idee["reste"])
	_elan.tween_method(_tourner, 1.0, 0.0, _idee["retour"]).set_trans(Tween.TRANS_SINE)


func _tourner(part: float) -> void:
	_mobile.basis = Basis(_vecteur(_idee["axe"]), deg_to_rad(_idee["angle"]) * part)
	for nom: String in _pendus:
		_pendus[nom].position = _mobile.position + _mobile.basis * _vecteur(_idee[nom])


static func _preparer(tout: Dictionary) -> void:
	if not _matieres.is_empty():
		return
	var dossier: String = tout["dossier"]
	var nature: String = tout["nature"]
	var r: Dictionary = tout["roche"]
	var usine := Decor.new()
	var ouvrages: Texture2D = load(dossier + "ouvrages.webp")
	_matieres["pierre"] = usine._shader("roche_iles", {
		"roche": load(nature + "lichen.webp"), "roche_relief": load(nature + "lichen_relief.webp"),
		"terre": load(nature + "terre_battue.webp"), "variation": load(nature + "variation.png"),
		"reglage_roche": Decor._quatre(r["roche"]), "reglage_taillee": Decor._quatre(r["taillee"]),
		"reglage_terre": Decor._quatre(r["terre"]), "mousse": Decor._rvb(r["mousse"]),
		"lueur": tout["lueur"], "taillee": 1.0,
	})
	_matieres["brute"] = _matieres["pierre"].duplicate()
	_matieres["brute"].set_shader_parameter("taillee", 0.0)
	var gouffre := StandardMaterial3D.new()
	gouffre.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gouffre.albedo_color = Color(0.006, 0.007, 0.010)
	_matieres["gouffre"] = gouffre
	var gris: Array = tout["tremplin"]["rochers"]
	for k: int in [1, 2]:
		if not ResourceLoader.exists(dossier + "rocher_mousse_%d.webp" % k):
			continue
		var rocher := StandardMaterial3D.new()
		rocher.albedo_texture = load(dossier + "rocher_mousse_%d.webp" % k)
		rocher.albedo_color = Color(gris[0], gris[1], gris[2])
		rocher.vertex_color_use_as_albedo = true
		rocher.normal_enabled = true
		rocher.normal_texture = load(dossier + "rocher_mousse_%d_relief.webp" % k)
		rocher.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT_WRAP
		rocher.roughness = 1.0
		rocher.metallic_specular = 0.15
		rocher.emission_enabled = true
		rocher.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
		rocher.emission_texture = rocher.albedo_texture
		rocher.emission = rocher.albedo_color
		rocher.emission_energy_multiplier = tout["lueur"] * 0.6
		_matieres["rocher_%d" % k] = rocher
	_matieres["ouvrage"] = usine._shader("ouvrage", {
		"image": ouvrages, "relief": load(dossier + "ouvrages_relief.webp"),
		"teinte": Decor._rvb(tout["ouvrage"]["teinte"]), "lueur": tout["lueur"],
	})
	var ruban := ShaderMaterial.new()
	ruban.shader = preload("res://scripts/iles_ruban.gdshader")
	ruban.set_shader_parameter("image", ouvrages)
	ruban.set_shader_parameter("teinte", Decor._rvb(tout["tremplin"]["toiles"]))
	ruban.set_shader_parameter("lueur", tout["lueur"])
	_matieres["ruban"] = ruban
	var souffle := ShaderMaterial.new()
	souffle.shader = preload("res://scripts/iles_souffle.gdshader")
	souffle.set_shader_parameter("filets", load(dossier + "filets.webp"))
	souffle.set_shader_parameter("teinte", Decor._rvb(tout["tremplin"]["poussiere"]))
	souffle.set_shader_parameter("force", tout["tremplin"]["force"])
	_matieres["souffle"] = souffle
	var feuilles := ShaderMaterial.new()
	feuilles.shader = preload("res://scripts/iles_feuilles.gdshader")
	var teintes := PackedVector3Array()
	for c: Array in tout["tremplin"]["teintes_feuilles"]:
		teintes.append(Decor._rvb(c))
	feuilles.set_shader_parameter("teintes", teintes)
	feuilles.set_shader_parameter("lueur", tout["lueur"])
	_matieres["feuilles"] = feuilles


## Un cornet ouvert, plus large en haut.
static func _colonne(bas: float, haut: float, hauteur: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tours := 20
	var rangs := 6
	for k in rangs:
		for j in tours:
			for c: Array in [[k, j], [k + 1, j + 1], [k, j + 1], [k, j], [k + 1, j], [k + 1, j + 1]]:
				var part := float(c[0]) / rangs
				var a: float = TAU * c[1] / tours
				var dehors := Vector3(cos(a), 0, sin(a))
				st.set_normal(dehors)
				st.set_uv(Vector2(float(c[1]) / tours, part))
				st.add_vertex(dehors * lerpf(bas, haut, pow(part, 0.7)) + Vector3.UP * hauteur * part)
	return st.commit()


## Toutes les feuilles en un seul maillage ; iles_feuilles.gdshader les fait voler.
static func _des_feuilles(r: Dictionary) -> ArrayMesh:
	var alea := RandomNumberGenerator.new()
	alea.seed = 5
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in int(r["feuilles"]):
		st.set_color(Color(alea.randf(), alea.randf(), alea.randf()))
		st.set_uv2(Vector2(alea.randf_range(0.10, 0.24), k % 4))
		for coin: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]:
			st.set_normal(Vector3.UP)
			st.set_uv(coin)
			st.add_vertex(Vector3.ZERO)
	return st.commit()


## Le souffle monte, ou non.
func montrer(allume: bool) -> void:
	if _souffle != null:
		_souffle.visible = allume
		_feuilles.visible = allume
	if _vapeur != null:
		_vapeur.emitting = allume
	if _toiles != null:
		_toiles.set_shader_parameter("souffle", 1.0 if allume else 0.0)
