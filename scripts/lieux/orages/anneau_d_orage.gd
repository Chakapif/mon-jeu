extends Node3D
## =============================================================================
## anneau_d_orage.gd — Le rayon d'une lance plantée, au sol : l'herbe grésille
## =============================================================================
## Autour de la lance plantée par le héros, tant qu'elle attend la foudre : de petits éclairs
## courent sur l'herbe, sur le cercle exact où la foudre fendra le gardien (« rayon_m »), et plus
## serrés au pied, là où elle blessera qui s'y tient (« rayon_heros_m »). Pas de disque plat.
## Le cercle (cercle_des_orages.gd) le pose et l'enlève.

const FoudreDuCiel := preload("res://scripts/lieux/foudre_du_ciel.gd")
const TEINTE := Color(0.7, 0.82, 1.0)
const PAR_SECONDE := 50.0     # petits éclairs sur le grand cercle
const AU_PIED := 20.0         # sur le petit

var suivi: Node3D
var rayon_m := 12.0
var rayon_heros_m := 4.0

var _a_tracer := 0.0
var _au_pied := 0.0


static func creer(lance: Node3D, rayon: float, rayon_heros: float) -> Node3D:
	var anneau: Node3D = (load("res://scripts/lieux/orages/anneau_d_orage.gd") as GDScript).new()
	anneau.suivi = lance
	anneau.rayon_m = rayon
	anneau.rayon_heros_m = rayon_heros
	anneau.name = "RayonDeLaLance"
	return anneau


func _ready() -> void:
	top_level = true
	get_node("/root/Sons").attacher("orage_herbe", self)


func _process(delta: float) -> void:
	if not is_instance_valid(suivi):
		return
	global_position = suivi.global_position
	_a_tracer += delta * PAR_SECONDE
	_au_pied += delta * AU_PIED
	while _a_tracer >= 1.0:
		_a_tracer -= 1.0
		_crepiter(rayon_m)
	while _au_pied >= 1.0:
		_au_pied -= 1.0
		_crepiter(rayon_heros_m)


# Un petit éclair qui court sur l'herbe, le long du cercle de ce rayon.
func _crepiter(rayon: float) -> void:
	var angle := randf() * TAU
	var long := randf_range(0.5, 1.2) / rayon
	var de := _au_sol(Vector2.from_angle(angle) * rayon)
	var a := _au_sol(Vector2.from_angle(angle + long) * rayon)
	var milieu := (de + a) / 2.0 + Vector3.UP * randf_range(0.05, 0.3)
	FoudreDuCiel.arc(get_parent(), de, milieu, TEINTE, 0.05)
	FoudreDuCiel.arc(get_parent(), milieu, a, TEINTE, 0.05)


func _au_sol(ou: Vector2) -> Vector3:
	var point := Vector3(global_position.x + ou.x, global_position.y, global_position.z + ou.y)
	var lieu := get_parent()
	var y: Variant = lieu.sol(point) if lieu.has_method("sol") else null
	return Vector3(point.x, (y if y != null else global_position.y) + 0.08, point.z)
