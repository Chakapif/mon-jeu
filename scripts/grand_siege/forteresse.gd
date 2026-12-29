extends Node3D
## =============================================================================
## forteresse.gd — Le Verrou : pose les pièces, leurs collisions et les torches
## =============================================================================
## La liste est dans data/mondes/grand_siege/forteresse.json. Chaque pièce est un modèle de
## assets/grand_siege/, avec ses collisions dans un .json du même nom (tous deux
## faits par outils/grand_siege/forteresse.py).

const Flamme := preload("res://scripts/grand_siege/flamme.gd")
const Calques := preload("res://scripts/calques.gd")
const PIECES := "res://assets/grand_siege/"
const DONNEES := "res://scripts/bdd/data/mondes/grand_siege/forteresse.json"

static var _chocs := {}  # pièce -> ses formes, lues une fois

var torches: Array[Node3D] = []


func _init() -> void:
	name = "Forteresse"


func _ready() -> void:
	var donnees: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DONNEES))
	for p: Array in donnees["pieces"]:
		if p[0] == "herse":
			continue  # elle bouge : nuit.gd la pose
		var piece := poser(self, p[0], Vector3(p[1], p[2], p[3]), p[4])
		piece.name = "%s_%d_%d" % [p[0], int(p[1]), int(p[3])]
	for t: Array in donnees["torches"]:
		var torche := poser(self, "torche", Vector3(t[0], t[1], t[2]), t[3])
		torches.append(Flamme.poser(torche, Vector3.ZERO, 0.55, 9.0, 1.7))


## Une pièce posée là, avec ses collisions si elle en a.
static func poser(parent: Node3D, piece: String, ou: Vector3, angle := 0.0) -> Node3D:
	var objet := StaticBody3D.new()
	objet.collision_layer = Calques.DECOR
	objet.collision_mask = 0
	objet.position = ou
	objet.rotation_degrees.y = angle
	objet.add_child(vue(piece))
	for choc: Dictionary in _formes(piece):
		var forme := CollisionShape3D.new()
		forme.name = choc["nom"]
		if choc.has("points"):
			var plein := ConvexPolygonShape3D.new()
			var points := PackedVector3Array()
			for q: Array in choc["points"]:
				points.append(Vector3(q[0], q[1], q[2]))
			plein.points = points
			forme.shape = plein
		else:
			var boite := BoxShape3D.new()
			boite.size = Vector3(choc["taille"][0], choc["taille"][1], choc["taille"][2])
			forme.shape = boite
			forme.position = Vector3(choc["milieu"][0], choc["milieu"][1], choc["milieu"][2])
			forme.rotation.y = choc["angle"]
		objet.add_child(forme)
	parent.add_child(objet)
	return objet


## Le modèle seul, sans collision.
static func vue(piece: String) -> Node3D:
	var modele: Node3D = (load(PIECES + piece + ".glb") as PackedScene).instantiate()
	modele.name = "Modele"
	return modele


## Le maillage d'une pièce, pour ce qui le pose à sa façon.
static func maille(piece: String) -> Mesh:
	var modele := vue(piece)
	var trouvee: Mesh = (modele.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh
	modele.free()
	return trouvee


static func _formes(piece: String) -> Array:
	if not _chocs.has(piece):
		var chemin := PIECES + piece + ".json"
		_chocs[piece] = JSON.parse_string(FileAccess.get_file_as_string(chemin)) if FileAccess.file_exists(chemin) else []
	return _chocs[piece]
