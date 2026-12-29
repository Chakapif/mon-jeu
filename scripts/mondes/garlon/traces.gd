extends MultiMeshInstance3D
## =============================================================================
## traces.gd — Des empreintes en relief dans la neige, qui se referment avec le temps
## =============================================================================
##     traces.marquer(ou, cap, Vector2(0.5, 0.5), profondeur, duree_s, sang)
## C'est par elles qu'on suit celui qu'on ne voit pas. Un seul dessin pour toutes, la plus
## ancienne laisse sa place à la nouvelle. Rien n'est peint à plat : le bourrelet dépasse
## de la neige, le creux est au milieu.

const TOUR_S := 256.0  # comme tour_s dans traces.gdshader
const MATIERE := preload("res://scripts/mondes/garlon/traces.gdshader")

var _suivante := 0
var _fins := PackedFloat64Array()  # quand chacune se referme
var _temps := 0.0


func _init(combien := 640) -> void:
	name = "Traces"
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = _empreinte()
	multimesh.instance_count = combien
	_fins.resize(combien)
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb = AABB(Vector3(-60, -5, -60), Vector3(120, 30, 120))
	var m := ShaderMaterial.new()
	m.shader = MATIERE
	material_override = m
	effacer()


## [param ou] et [param droit] (la normale du sol) dans le repère du monde ; [param taille] :
## largeur et longueur (m). [param sang], de 0 à 1.
func marquer(ou: Vector3, droit: Vector3, cap: float, taille: Vector2, profondeur: float, duree_s: float, sang := 0.0) -> void:
	var avant := Vector3(cos(cap), 0.0, sin(cap))
	var cote := droit.cross(avant).normalized()
	var base := Basis(cote * taille.x, droit, cote.cross(droit) * taille.y)
	multimesh.set_instance_transform(_suivante, Transform3D(base, ou + droit * 0.012))
	multimesh.set_instance_custom_data(_suivante, Color(fmod(_temps, TOUR_S), duree_s, profondeur, sang))
	_fins[_suivante] = _temps + duree_s
	_suivante = (_suivante + 1) % multimesh.instance_count


## Combien se voient encore.
func visibles() -> int:
	return Array(_fins).filter(func(fin: float) -> bool: return fin > _temps).size()


func effacer() -> void:
	_fins.fill(0.0)
	for i in multimesh.instance_count:
		multimesh.set_instance_transform(i, Transform3D(Basis(), Vector3.DOWN * 50.0))
		multimesh.set_instance_custom_data(i, Color(0.0, 0.0, 0.0, 0.0))


func _process(delta: float) -> void:
	_temps += delta
	(material_override as ShaderMaterial).set_shader_parameter("maintenant", fmod(_temps, TOUR_S))


# Un creux entouré d'un bourrelet cassé, large de 1 m, haut de 1 : à mettre à l'échelle.
# UV.x : la part du creux. Pas dans la couleur : sans « use_colors », le rendu du jeu la multiplie
# par n'importe quoi quand une donnée par exemplaire est allumée (empreintes noires ou éblouissantes).
static func _empreinte() -> ArrayMesh:
	var anneaux := [[0.2, 0.0, 1.0], [0.27, 0.06, 1.0], [0.31, 0.7, 0.45], [0.36, 1.0, 0.0], [0.42, 0.45, 0.0], [0.5, -0.12, 0.0]]
	var cotes := 18
	var outil := SurfaceTool.new()
	outil.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hasard := RandomNumberGenerator.new()
	hasard.seed = 5
	var bosses: Array[float] = []
	for i in cotes:
		bosses.append(hasard.randf_range(0.65, 1.25))
	for anneau: Array in anneaux:
		for i in cotes:
			var angle := TAU * i / cotes
			var bosse := bosses[i]
			outil.set_uv(Vector2(anneau[2], 0.0))
			var long: float = sin(angle) * anneau[0]
			var cambre := 1.0 - 0.3 * exp(-pow((sin(angle) + 0.25) / 0.3, 2.0))  # une semelle, pas un rond
			outil.add_vertex(Vector3(cos(angle) * anneau[0] * cambre * lerpf(1.0, bosse, 0.18), anneau[1] * bosse, long))
	for a in anneaux.size() - 1:
		for i in cotes:
			var j := (i + 1) % cotes
			for point: int in [a * cotes + i, (a + 1) * cotes + i, a * cotes + j, a * cotes + j, (a + 1) * cotes + i, (a + 1) * cotes + j]:
				outil.add_index(point)
	outil.set_uv(Vector2(1.0, 0.0))
	outil.add_vertex(Vector3.ZERO)
	for i in cotes:
		for point: int in [anneaux.size() * cotes, i, (i + 1) % cotes]:
			outil.add_index(point)
	outil.generate_normals()
	return outil.commit()
