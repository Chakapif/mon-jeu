extends Node
## La roche d'un dragon ouverte quelque temps : la braise à nu dit « frappe maintenant ».
## Pose un calque sur toute sa peau, puis le retire. Voir EffetsDragons.ouvrir_la_roche().

const FENTES := preload("res://scripts/effets_dragons/fentes.gdshader")
const Nuees := preload("res://scripts/effets_dragons/nuees.gd")
const OUVRE_S := 0.35
const FERME_S := 0.8

var duree := 3.0
var _temps := 0.0
var _calque: ShaderMaterial
var _peaux: Array[GeometryInstance3D] = []


func ouvrir(corps: Node3D, matiere: Dictionary, combien_s: float) -> void:
	duree = combien_s
	_calque = Nuees.matiere(FENTES, {"braise": Color(matiere["braise"]), "vive": Color(matiere["sol"]["vive"])})
	for peau: MeshInstance3D in corps.find_children("*", "MeshInstance3D", true, false):
		if peau.is_visible_in_tree() and peau.material_overlay == null and not _est_un_effet(peau):
			peau.material_overlay = _calque
			_peaux.append(peau)


## Rouvre ou prolonge sans repartir de zéro.
func prolonger(combien_s: float) -> void:
	duree = maxf(duree, _temps + combien_s)


func _est_un_effet(noeud: Node) -> bool:
	while noeud != null:
		if noeud.is_in_group("effets_dragons"):
			return true
		noeud = noeud.get_parent()
	return false


func _process(delta: float) -> void:
	_temps += delta
	_calque.set_shader_parameter("ouverte", smoothstep(0.0, OUVRE_S, _temps) * (1.0 - smoothstep(duree, duree + FERME_S, _temps)))
	if _temps > duree + FERME_S:
		queue_free()


func _exit_tree() -> void:
	for peau in _peaux:
		if is_instance_valid(peau) and peau.material_overlay == _calque:
			peau.material_overlay = null
