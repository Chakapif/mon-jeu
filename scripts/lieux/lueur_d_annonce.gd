extends Node3D
## =============================================================================
## lueur_d_annonce.gd — Dans le noir, le sol rougeoie là où le coup va tomber
## =============================================================================
## L'annonce en relief a besoin de lumière pour se lire. Quelques lampes rasantes, posées
## dans la zone et pas plus loin qu'elle, montent jusqu'au coup puis meurent aussitôt.
##     var lueur := LueurDAnnonce.poser(lieu, [centre], 2.9, fiche["lueur"], false)
##     lueur.suivre(0.4)      de 0, elle commence, à 1, il frappe
##     lueur.finir()
##     LueurDAnnonce.epargner(ennemi)      il garde ses couleurs : seul le sol rougeoie
## Réglages : « lueur » d'un lieu. Couleurs : comme le liseré, braise ou doré.

const MEURT_S := 0.25
const EPARGNES := 1 << 16  # calque d'affichage que ces lampes n'éclairent pas

var _energie := 1.0
var _lampes: Array[OmniLight3D] = []


## [param points] : dans le monde, au sol. [param rayon] : ce qu'éclaire chaque lampe (m).
static func poser(parent: Node3D, points: Array, rayon: float, reglage: Dictionary, se_pare: bool) -> Node3D:
	var lueur: Node3D = (load("res://scripts/lieux/lueur_d_annonce.gd") as GDScript).new()
	parent.add_child(lueur)
	lueur._energie = reglage["energie"]
	for point: Vector3 in points:
		var lampe := OmniLight3D.new()
		lampe.light_color = Color(str(reglage["parer" if se_pare else "esquiver"]))
		lampe.light_specular = 0.2
		lampe.light_cull_mask = ~EPARGNES
		lampe.omni_range = rayon * float(reglage["portee"])
		lampe.omni_attenuation = 0.8
		lueur.add_child(lampe)
		lampe.global_position = point + Vector3.UP * float(reglage["hauteur_m"])
		lueur._lampes.append(lampe)
	lueur.suivre(0.0)
	return lueur


## Le corps et les armes de [param qui] : les autres lampes les éclairent comme avant.
static func epargner(qui: Node) -> void:
	for piece: GeometryInstance3D in qui.find_children("*", "GeometryInstance3D", true, false):
		piece.layers = EPARGNES


func suivre(part: float) -> void:
	for lampe in _lampes:
		lampe.light_energy = _energie * lerpf(0.45, 1.0, clampf(part, 0.0, 1.0))


## Celle d'un coup qui suit son porteur.
func aller(point: Vector3) -> void:
	for lampe in _lampes:
		lampe.global_position.x = point.x
		lampe.global_position.z = point.z


func finir() -> void:
	var fin := create_tween().set_parallel()
	for lampe in _lampes:
		fin.tween_property(lampe, "light_energy", 0.0, MEURT_S)
	fin.chain().tween_callback(queue_free)
