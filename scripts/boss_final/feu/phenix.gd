extends Node3D
## =============================================================================
## phenix.gd — Un grand oiseau de feu : son corps, son reflet, sa lueur
## =============================================================================
## Des formes simples, à remplacer un jour par un vrai modèle : seule corps() est
## à changer. Le même oiseau sert au vrai Phénix, à ses mirages et au fantôme. Il ne
## décide rien : plateforme_feu.gd et attaques_feu.gd le déplacent.
##
## « reflet » : seul le vrai en a un, posé à plat sur la lave.

enum Pose { PLANE, FLECHE, A_TERRE }

const LUEUR := "shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never;
uniform vec4 couleur : source_color;
void fragment() {
	float r = distance(UV, vec2(0.5)) * 2.0;
	float bat = 0.85 + 0.15 * sin(TIME * 4.0);
	ALBEDO = mix(vec3(1.0), couleur.rgb, smoothstep(0.0, 0.5, r));
	ALPHA = (1.0 - smoothstep(0.35, 1.0, r / bat)) * 0.95;
}"

var pose := Pose.PLANE
var sous_la_lave := false
var a_un_reflet := true
## Hauteur de la surface de la lave, dans le repère du parent.
var surface := 0.0

var _corps: Node3D
var _ailes: Array[Node3D] = []
var _reflet: Node3D
var _lueur: MeshInstance3D
var _matieres: Array[StandardMaterial3D] = []
var _temps := 0.0


func preparer(envergure: float, couleur: Color, opacite := 1.0) -> void:
	_corps = corps(envergure, _matieres, _ailes)
	add_child(_corps)
	# Le reflet : le même oiseau, écrasé sur la lave.
	var reflets: Array[StandardMaterial3D] = []
	var rien: Array[Node3D] = []
	_reflet = corps(envergure, reflets, rien)
	for m in reflets:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_color = Color(1.0, 0.95, 0.75, 0.55)
		m.emission_enabled = false
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_reflet.scale.y = 0.01
	_reflet.top_level = true
	add_child(_reflet)
	var plan := PlaneMesh.new()
	plan.size = Vector2.ONE * envergure * 0.6
	var m := ShaderMaterial.new()
	m.shader = Shader.new()
	m.shader.code = LUEUR
	plan.material = m
	_lueur = MeshInstance3D.new()
	_lueur.mesh = plan
	_lueur.top_level = true
	_lueur.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_lueur)
	colorer(couleur, opacite)
	_placer_au_sol()


func colorer(couleur: Color, opacite := 1.0) -> void:
	for m in _matieres:
		m.albedo_color = Color(couleur, opacite)
		m.emission = couleur
		m.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED if opacite >= 1.0 \
			else BaseMaterial3D.TRANSPARENCY_ALPHA
	((_lueur.mesh as PlaneMesh).material as ShaderMaterial).set_shader_parameter("couleur", couleur)


func _process(delta: float) -> void:
	if _corps == null:
		return
	_temps += delta
	var battement := sin(_temps * 5.0) * 0.45
	if pose == Pose.FLECHE:
		battement = -0.9
	elif pose == Pose.A_TERRE:
		battement = -0.35 + sin(_temps * 11.0) * 0.06
	for i in _ailes.size():
		_ailes[i].rotation.z = lerp_angle(_ailes[i].rotation.z,
			battement if i == 0 else -battement, clampf(12.0 * delta, 0.0, 1.0))
	_corps.visible = not sous_la_lave
	_lueur.visible = sous_la_lave and visible
	_reflet.visible = a_un_reflet and not sous_la_lave and pose != Pose.A_TERRE and visible
	_placer_au_sol()


func _placer_au_sol() -> void:
	var parent := get_parent() as Node3D
	var haut := (parent.global_position.y if parent != null else 0.0) + surface
	var ici := global_position
	_lueur.global_position = Vector3(ici.x, haut - 0.05, ici.z)
	_reflet.global_transform = Transform3D(
		global_basis.scaled(Vector3(1.0, 0.01, 1.0)), Vector3(ici.x, haut + 0.05, ici.z))


## Regarde vers [param direction] (à plat).
func se_tourner(direction: Vector3) -> void:
	if Vector2(direction.x, direction.z).length() > 0.01:
		global_basis = Basis.looking_at(Vector3(direction.x, 0.0, direction.z).normalized())


# Le bec vers -Z. Deux pivots pour les ailes.
static func corps(envergure: float, matieres: Array[StandardMaterial3D], ailes: Array[Node3D]) -> Node3D:
	var racine := Node3D.new()
	var plume := StandardMaterial3D.new()
	plume.emission_enabled = true
	plume.emission_energy_multiplier = 1.6
	plume.cull_mode = BaseMaterial3D.CULL_DISABLED
	matieres.append(plume)
	var e := envergure / 9.0
	var ventre := CapsuleMesh.new()
	ventre.radius = 0.7 * e
	ventre.height = 3.4 * e
	_maille(racine, ventre, plume, Vector3.ZERO, Vector3(PI / 2.0, 0.0, 0.0))
	var tete := SphereMesh.new()
	tete.radius = 0.5 * e
	tete.height = 1.0 * e
	_maille(racine, tete, plume, Vector3(0.0, 0.55, -1.9) * e)
	var bec := CylinderMesh.new()
	bec.top_radius = 0.0
	bec.bottom_radius = 0.22 * e
	bec.height = 0.8 * e
	_maille(racine, bec, plume, Vector3(0.0, 0.5, -2.6) * e, Vector3(-PI / 2.0, 0.0, 0.0))
	# Trois longues plumes de queue.
	for i in 3:
		var queue := PrismMesh.new()
		queue.size = Vector3(0.7, 3.6, 0.1) * e
		_maille(racine, queue, plume, Vector3((i - 1) * 0.6, 0.0, 3.0) * e,
			Vector3(PI / 2.0, (i - 1) * 0.3, 0.0))
	for cote: float in [1.0, -1.0]:
		var pivot := Node3D.new()
		pivot.position = Vector3(cote * 0.5, 0.3, -0.4) * e
		racine.add_child(pivot)
		ailes.append(pivot)
		var points := PackedVector3Array([Vector3.ZERO, Vector3(cote * 2.2, 0.0, -1.0) * e,
			Vector3(cote * 4.1, 0.0, 0.3) * e, Vector3(cote * 3.0, 0.0, 1.1) * e,
			Vector3(cote * 1.8, 0.0, 1.5) * e, Vector3(0.0, 0.0, 1.6) * e])
		var normales := PackedVector3Array()
		normales.resize(points.size())
		normales.fill(Vector3.UP)
		var tableau := []
		tableau.resize(Mesh.ARRAY_MAX)
		tableau[Mesh.ARRAY_VERTEX] = points
		tableau[Mesh.ARRAY_NORMAL] = normales
		tableau[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 5, 1, 4, 5, 1, 3, 4, 1, 2, 3])
		var aile := ArrayMesh.new()
		aile.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, tableau)
		_maille(pivot, aile, plume, Vector3.ZERO)
	return racine


static func _maille(parent: Node3D, forme: Mesh, matiere: Material, place: Vector3,
		tour := Vector3.ZERO) -> void:
	var visuel := MeshInstance3D.new()
	visuel.mesh = forme
	visuel.material_override = matiere
	visuel.position = place
	visuel.rotation = tour
	visuel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(visuel)
