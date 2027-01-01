extends MultiMeshInstance3D
## =============================================================================
## troupe_a_cheval.gd — Des cavaliers, ou des chevaux sans cavalier, dessinés d'un coup
## =============================================================================
## Le même dessin que la charge de l'aube (charge.gd, cavalier.gdshader) : ni squelette ni corps, un
## dessin pour toute la troupe. « sans_cavalier » : on ne garde que le cheval, sa housse et son
## chanfrein ; c'est le cheval du héros et celui du roi, avec une robe à eux.
##     var troupe := Troupe.new()
##     troupe.preparer(nuit, 10)
##     troupe.poser(i, place, "galop", vitesse, delta)

const Charge := preload("res://scripts/grand_siege/charge.gd")
const Monde := preload("res://scripts/monde/monde.gd")
const CAVALIER := preload("res://scripts/grand_siege/cavalier.gdshader")
const FONDU_S := 0.25
const AU_GALOP := 13.0   # m/s : l'allure du geste
## L'alpha de la couleur dit ce qu'est chaque point (outils/grand_siege/cavalier.py).
const PAS_LE_CHEVAL := 0.6   # en dessous : cape, fanion, lance
const ACIER := Vector2(0.75, 0.85)
const TETE_Z := 1.0          # m : l'acier devant, c'est le chanfrein du cheval ; derrière, le cavalier

static var _nus: Mesh        # le cheval seul, fait une fois

var _gestes: Dictionary
var _matiere: ShaderMaterial
var _etats: Array[Dictionary] = []


## [param robe], [param housse] : leurs couleurs ; noires, celles de la troupe.
func preparer(nuit: Node3D, nombre: int, sans_cavalier := false, robe := Color.BLACK, housse := Color.BLACK) -> void:
	_gestes = JSON.parse_string(FileAccess.get_file_as_string(Charge.GESTES))
	var tas := MultiMesh.new()
	tas.transform_format = MultiMesh.TRANSFORM_3D
	tas.use_colors = true  # sans elle, le rendu compatible lit n'importe quoi à sa place
	tas.use_custom_data = true
	tas.mesh = _cheval_seul() if sans_cavalier else _maille()
	tas.instance_count = nombre
	tas.custom_aabb = AABB(Vector3(-200, -40, -200), Vector3(400, 120, 400))  # le dessin les place
	multimesh = tas
	var fiche: Dictionary = _gestes["pres"]
	var image := Monde.image(nuit.MONDE, "cavaliers_pres.exr")
	image.convert(Image.FORMAT_RGBAH)
	_matiere = ShaderMaterial.new()
	_matiere.shader = CAVALIER
	_matiere.set_shader_parameter("gestes", ImageTexture.create_from_image(image))
	_matiere.set_shader_parameter("lignes", int(fiche["lignes"]))
	var main := int(fiche["points"])
	_matiere.set_shader_parameter("la_main", Vector2i(main % int(_gestes["large"]), main / int(_gestes["large"])))
	_matiere.set_shader_parameter("robe", Vector3(robe.r, robe.g, robe.b))
	_matiere.set_shader_parameter("couleur_housse", Vector3(housse.r, housse.g, housse.b))
	_matiere.set_shader_parameter("usure", 1.0)
	material_override = _matiere
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_etats.clear()
	for i in nombre:
		tas.set_instance_color(i, Color.WHITE)
		_etats.append({"phase": nuit.hasard.randf(), "image": 0, "quoi": "attente", "depuis": 0, "fondu": 1.0})
		cacher(i)


static func _maille() -> Mesh:
	var modele: Node = (load(Charge.PIECES + "pres.glb") as PackedScene).instantiate()
	var maille: Mesh = (modele.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh
	modele.free()
	return maille


# Les mêmes points (le dessin les retrouve par leur case), moins les triangles du cavalier.
static func _cheval_seul() -> Mesh:
	if _nus != null:
		return _nus
	var tableaux := _maille().surface_get_arrays(0)
	var points: PackedVector3Array = tableaux[Mesh.ARRAY_VERTEX]
	var couleurs: PackedColorArray = tableaux[Mesh.ARRAY_COLOR]
	var triangles: PackedInt32Array = tableaux[Mesh.ARRAY_INDEX]
	var gardes := PackedInt32Array()
	for t in range(0, triangles.size(), 3):
		var garde := true
		for k in 3:
			var i := triangles[t + k]
			var sorte := couleurs[i].a
			if sorte < PAS_LE_CHEVAL or sorte > ACIER.x and sorte < ACIER.y and points[i].z < TETE_Z:
				garde = false
				break
		if garde:
			gardes.append_array(triangles.slice(t, t + 3))
	tableaux[Mesh.ARRAY_INDEX] = gardes
	var maille := ArrayMesh.new()
	maille.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, tableaux)
	_nus = maille
	return _nus


## À chaque image : le vent dans les étoffes, de 0 (arrêtés) à 1 (au galop).
func souffler(part: float) -> void:
	_matiere.set_shader_parameter("horloge", Time.get_ticks_msec() / 1000.0)
	_matiere.set_shader_parameter("vent", clampf(part, 0.0, 1.0))


func cacher(i: int) -> void:
	multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * 0.001), Vector3(0, -60, 0)))


## [param quoi] : « galop », « attente » ou « cabre » (une fois). [param lance] : 0 couchée, 1 dressée.
func poser(i: int, place: Transform3D, quoi: String, vitesse: float, delta: float, lance := 1.0) -> void:
	var etat: Dictionary = _etats[i]
	var fiche: Dictionary = _gestes["gestes"][quoi]
	if quoi != etat["quoi"]:
		etat["quoi"] = quoi
		etat["depuis"] = etat["image"]
		etat["fondu"] = 0.0
		if quoi == "cabre":
			etat["phase"] = 0.0
	etat["phase"] += delta / float(fiche["duree_s"]) * (clampf(vitesse / AU_GALOP, 0.5, 1.15) if quoi == "galop" else 1.0)
	var combien := int(fiche["images"])
	var image: float = (minf(etat["phase"], 0.98) if quoi == "cabre" else fposmod(etat["phase"], 1.0)) * combien
	var debut := int(fiche["debut"])
	var a := debut + int(image) % combien
	var b := mini(a + 1, debut + combien - 1) if quoi == "cabre" else debut + (int(image) + 1) % combien
	var m := image - int(image)
	etat["image"] = a
	if etat["fondu"] < 1.0:
		etat["fondu"] = minf(etat["fondu"] + delta / FONDU_S, 1.0)
		b = a
		a = etat["depuis"]
		m = etat["fondu"]
	multimesh.set_instance_transform(i, place)
	multimesh.set_instance_custom_data(i, Color(a, b, m, lance))
