extends MeshInstance3D
## Le cœur continu d'un feu craché, tendu à chaque image entre la gueule et le sol. Un seul
## tube, partagé par tous ; tout le dessin est dans rayon.gdshader.

const Nuees := preload("res://scripts/effets_dragons/nuees.gd")
const RAYON := preload("res://scripts/effets_dragons/rayon.gdshader")
const COTES := 20
const TRANCHES := 24

static var _tube: ArrayMesh


## [param reglages] : « bouche_m » et « bout_m », ses rayons ; [param matiere] : celle du dragon.
## Plus son feu est teinté, moins le cœur blanchit : le vert de Vorndrak reste vert.
func allumer(reglages: Dictionary, matiere: Dictionary) -> void:
	var teinter := float(matiere["teinter"])
	mesh = tube()
	material_override = Nuees.matiere(RAYON, {"teinte": Color(matiere["feu"]), "coeur": Color(matiere["coeur"]),
		"blanc": 0.75 * (1.0 - teinter), "energie": lerpf(1.6, 1.05, teinter)}.merged(reglages))
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb = AABB(Vector3(-60, -30, -60), Vector3(120, 60, 120))
	visible = false


## [param tete] : la part du trajet que le feu a atteinte ; [param queue] : celle qu'il a quittée.
func tendre(bouche: Vector3, impact: Vector3, temps: float, tete := 1.0, queue := 0.0) -> void:
	visible = tete > 0.0 and queue < 1.0
	if not visible or material_override == null:
		return
	for reglage: Array in [["bouche", bouche], ["impact", impact], ["temps", temps], ["tete", minf(tete, 1.0)], ["queue", maxf(queue, 0.0)]]:
		material_override.set_shader_parameter(reglage[0], reglage[1])


## Un tube ouvert de rayon 1 et de longueur 1, vers +Z. UV.x fait le tour.
static func tube() -> ArrayMesh:
	if _tube == null:
		var outil := SurfaceTool.new()
		outil.begin(Mesh.PRIMITIVE_TRIANGLES)
		for t in TRANCHES + 1:
			for c in COTES + 1:
				var angle := TAU * c / COTES
				outil.set_uv(Vector2(float(c) / COTES, float(t) / TRANCHES))
				outil.add_vertex(Vector3(cos(angle), sin(angle), float(t) / TRANCHES))
		for t in TRANCHES:
			for c in COTES:
				var i := t * (COTES + 1) + c
				for k: int in [i, i + COTES + 1, i + 1, i + 1, i + COTES + 1, i + COTES + 2]:
					outil.add_index(k)
		_tube = outil.commit()
	return _tube
