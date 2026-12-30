extends Node3D
## =============================================================================
## traces.gd — Ce que la nuit laisse derrière elle : flèches, armes brisées, corps, fumées
## =============================================================================
## Rien n'est effacé : ce qui tombe pendant un acte est encore là à l'aube. Chaque lot de
## « traces » (data/mondes/grand_siege/nuit.json) est un seul dessin, quel que soit son nombre :
## MultiMesh sait n'en montrer qu'une partie, c'est ainsi qu'elles s'accumulent.
## Aucune collision : elles ne gênent ni le héros ni les ennemis.

const Forteresse := preload("res://scripts/grand_siege/forteresse.gd")
const FUMEE := preload("res://scripts/grand_siege/fumee.gdshader")

## Ce qui est couché repose sur le sol, pas dedans (m).
const EPAIS := {"couchee": 0.035, "corps": 0.15, "a_plat": 0.02}

var nuit: Node3D
## Combien de traces sont visibles : lu par les tests.
var visibles := 0

var _lots: Array[Dictionary] = []  # {tas, vue, acte, en_s, depuis}
var _objets: Array[Dictionary] = []  # {objet, acte}
var _fumees: Array[ShaderMaterial] = []


func _ready() -> void:
	name = "Traces"
	var hasard := RandomNumberGenerator.new()
	hasard.seed = 41  # les mêmes à chaque nuit : elles sont posées à la main, par zones
	for lot: Dictionary in nuit.reglages["traces"]["lots"]:
		_semer(lot, hasard)
	for o: Dictionary in nuit.reglages["traces"]["objets"]:
		var objet := Forteresse.vue(o["piece"])
		var ou: Array = o["ou"]
		objet.position = Vector3(ou[0], ou[1] if ou[1] != null else nuit.hauteur(ou[0], ou[2]), ou[2])
		objet.rotation_degrees = _point(o["angles"])
		objet.visible = false
		add_child(objet)
		_objets.append({"objet": objet, "acte": int(o["acte"])})
	for f: Dictionary in nuit.reglages["traces"]["fumees"]:
		_fumer(f)


func _point(p: Array) -> Vector3:
	return Vector3(p[0], p[1], p[2])


func _semer(lot: Dictionary, hasard: RandomNumberGenerator) -> void:
	var zone: Array = lot["zone"]  # x, z d'un coin ; x, z de l'autre
	var maille := Forteresse.maille(lot["piece"])
	if lot["pose"] == "corps":
		maille = maille.duplicate()
		var matiere := StandardMaterial3D.new()
		matiere.vertex_color_use_as_albedo = true
		matiere.albedo_color = Color(0.7, 0.68, 0.66)
		matiere.roughness = 0.9
		maille.surface_set_material(0, matiere)
	var tas := MultiMesh.new()
	tas.transform_format = MultiMesh.TRANSFORM_3D
	tas.mesh = maille
	tas.instance_count = int(lot["nombre"])
	for i in tas.instance_count:
		var ou := Vector3(hasard.randf_range(zone[0], zone[2]), 0.0, hasard.randf_range(zone[1], zone[3]))
		ou.y = float(lot["y"]) if lot.has("y") else nuit.hauteur(ou.x, ou.z)
		ou.y += EPAIS.get(lot["pose"], 0.0)
		tas.set_instance_transform(i, Transform3D(_pose(lot["pose"], hasard), ou))
	tas.visible_instance_count = 0
	var vue := MultiMeshInstance3D.new()
	vue.multimesh = tas
	vue.visible = false
	vue.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(vue)
	_lots.append({"tas": tas, "vue": vue, "acte": int(lot["acte"]), "en_s": float(lot.get("en_s", 0.0)), "depuis": 0.0})


func _pose(pose: String, hasard: RandomNumberGenerator) -> Basis:
	var tour := Basis(Vector3.UP, hasard.randf() * TAU)
	match pose:
		"tiree":  # une flèche venue de l'armée, au nord : elle penche vers elle
			return Basis(Vector3.UP, hasard.randf_range(-0.5, 0.5)) * Basis(Vector3.RIGHT, hasard.randf_range(-0.9, -0.35))
		"plantee":
			return tour * Basis(Vector3.RIGHT, hasard.randf_range(0.05, 0.45))
		"a_plat":  # déjà à plat dans son modèle : un bouclier
			return tour * Basis(Vector3.RIGHT, hasard.randf_range(-0.12, 0.12))
		_:  # couchée : une arme, un corps
			return tour * Basis(Vector3.RIGHT, PI / 2.0 * (1.0 if hasard.randf() < 0.5 else -1.0)) * Basis(Vector3.UP, hasard.randf_range(-0.25, 0.25))


# Une colonne de fumée : une image debout, tournée vers l'œil, que fumee.gdshader fait monter.
func _fumer(f: Dictionary) -> void:
	var matiere := ShaderMaterial.new()
	matiere.shader = FUMEE
	matiere.set_shader_parameter("bruit", nuit.bruit())
	matiere.set_shader_parameter("decale", _fumees.size() * 0.37)
	var carre := QuadMesh.new()
	carre.size = Vector2(f["taille"][0], f["taille"][1])
	carre.center_offset = Vector3(0, carre.size.y * 0.5, 0)
	carre.material = matiere
	var vue := MeshInstance3D.new()
	vue.mesh = carre
	vue.position = _point(f["ou"])
	vue.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	vue.extra_cull_margin = carre.size.x
	vue.visible = false
	add_child(vue)
	_fumees.append(matiere)
	_objets.append({"objet": vue, "acte": int(f["acte"])})


## Le jour se lève, [param part] de 0 à 1 : la fumée prend sa couleur.
func eclairer(part: float) -> void:
	for matiere in _fumees:
		matiere.set_shader_parameter("teinte", Vector3(0.10, 0.12, 0.155).lerp(Vector3(0.40, 0.29, 0.21), part))


func _venu(acte: int) -> bool:
	return nuit.acte >= acte and nuit.acte != nuit.Acte.PERDU


func _process(_delta: float) -> void:
	visibles = 0
	for o in _objets:
		if _venu(o["acte"]):
			o["objet"].visible = true
	for lot in _lots:
		var tas: MultiMesh = lot["tas"]
		if tas.visible_instance_count < tas.instance_count and _venu(lot["acte"]):
			if lot["depuis"] == 0.0:
				lot["depuis"] = nuit.heure
			var part := 1.0 if lot["en_s"] <= 0.0 or nuit.acte > lot["acte"] else clampf((nuit.heure - lot["depuis"]) / lot["en_s"], 0.0, 1.0)
			tas.visible_instance_count = maxi(tas.visible_instance_count, ceili(part * tas.instance_count))
			lot["vue"].visible = tas.visible_instance_count > 0
		visibles += maxi(tas.visible_instance_count, 0)
