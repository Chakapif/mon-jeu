extends Node3D
## =============================================================================
## tremplin_decor.gd — Le tremplin sans son anneau lumineux (système iles_realistes)
## =============================================================================
## Posé par tremplin.gd, qui garde la zone et l'envol. Deux dessins au choix dans
## bdd/data/iles_realistes.json, « tremplin / version » :
##   a : la pierre du vent, un disque gravé et sa langue de pierre tournée vers le vide ;
##   b : les mâts du vent, une couronne de mâts dont le souffle dresse les toiles.
## Dans les deux, une colonne de poussière et de feuilles monte : on la voit de loin. Éteint,
## plus rien ne monte et les toiles pendent. Rien de solide.

const CHEMIN := "res://scripts/bdd/data/iles_realistes.json"
const Decor := preload("res://scripts/iles_decor.gd")

static var _matieres := {}

var version := ""  # vide : celle des réglages
var _souffle: MeshInstance3D
var _feuilles: CPUParticles3D
var _toiles: ShaderMaterial


func _ready() -> void:
	var tout: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN))
	var r: Dictionary = tout["tremplin"]
	if version == "":
		version = r["version"]
	_preparer(tout)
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
	_souffle = MeshInstance3D.new()
	_souffle.name = "Colonne"
	_souffle.mesh = _colonne(r["colonne"][0], r["colonne"][1], r["colonne"][2])
	_souffle.material_override = _matieres["souffle"]
	_souffle.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_souffle)
	_feuilles = _des_feuilles(r)
	add_child(_feuilles)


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


func _des_feuilles(r: Dictionary) -> CPUParticles3D:
	var feuille := QuadMesh.new()
	feuille.size = Vector2(0.11, 0.07)
	var matiere := StandardMaterial3D.new()
	matiere.cull_mode = BaseMaterial3D.CULL_DISABLED
	matiere.vertex_color_use_as_albedo = true
	matiere.roughness = 1.0
	feuille.material = matiere
	var p := CPUParticles3D.new()
	p.name = "Feuilles"
	p.mesh = feuille
	p.amount = int(r["feuilles"])
	p.lifetime = 2.6
	p.preprocess = 2.6
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	p.emission_ring_axis = Vector3.UP
	p.emission_ring_radius = 1.3
	p.emission_ring_inner_radius = 0.2
	p.emission_ring_height = 0.1
	p.direction = Vector3.UP
	p.spread = 7.0
	p.gravity = Vector3.ZERO
	p.initial_velocity_min = 2.6
	p.initial_velocity_max = 6.0
	p.orbit_velocity_min = 0.10
	p.orbit_velocity_max = 0.30
	p.angular_velocity_min = -420.0
	p.angular_velocity_max = 420.0
	p.angle_max = 360.0
	p.particle_flag_rotate_y = true
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.7
	var teintes := Gradient.new()
	var a: Array = r["teintes_feuilles"]
	teintes.offsets = PackedFloat32Array(range(a.size()).map(func(k: int) -> float: return float(k) / maxi(a.size() - 1, 1)))
	teintes.colors = PackedColorArray(a.map(func(c: Array) -> Color: return Color(c[0], c[1], c[2])))
	p.color_initial_ramp = teintes
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p


## Le souffle monte, ou non.
func montrer(allume: bool) -> void:
	_souffle.visible = allume
	_feuilles.emitting = allume
	if _toiles != null:
		_toiles.set_shader_parameter("souffle", 1.0 if allume else 0.0)
