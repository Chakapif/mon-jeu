extends Node3D
## =============================================================================
## forteresse.gd — Le Verrou : pose les pièces, leurs collisions et les torches
## =============================================================================
## La liste est dans data/mondes/grand_siege/forteresse.json. Chaque pièce est un modèle de
## assets/grand_siege/, avec ses collisions dans un .json du même nom (tous deux
## faits par outils/grand_siege/forteresse.py).

const Flamme := preload("res://scripts/grand_siege/flamme.gd")
const Calques := preload("res://scripts/calques.gd")
const MaillagesPleins := preload("res://scripts/maillages_pleins.gd")
const PAROI := preload("res://scripts/grand_siege/paroi.gdshader")
const PIECES := "res://assets/grand_siege/"
const DONNEES := "res://scripts/bdd/data/mondes/grand_siege/forteresse.json"

static var _chocs := {}  # pièce -> ses formes, lues une fois

var torches: Array[Node3D] = []

var _roches := {}  # matière du scan -> la nôtre


func _init() -> void:
	name = "Forteresse"


func _ready() -> void:
	var donnees: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DONNEES))
	for p: Array in donnees["pieces"]:
		if p[0] == "herse":
			continue  # elle bouge : nuit.gd la pose
		var piece := poser(self, p[0], Vector3(p[1], p[2], p[3]), p[4])
		piece.name = "%s_%d_%d" % [p[0], int(p[1]), int(p[3])]
	for f: Array in donnees["falaises"]:
		_poser_une_falaise(f[0], Vector3(f[1], f[2], f[3]), f[4], f[5], f.size() > 6)
	for b: Array in donnees["bouchons"]:
		_boucher(Vector3(b[0], b[2], b[1]), Vector3(b[3], b[2], b[4]), b[5])
	for t: Array in donnees["torches"]:
		var torche := poser(self, "torche", Vector3(t[0], t[1], t[2]), t[3])
		torche.set_meta("torche", true)
		torches.append(Flamme.poser(torche, Vector3.ZERO, 0.55, 9.0, 1.7))


# Une paroi contre le relief : elle cache sa grille, qui s'étire sur les pentes raides.
func _poser_une_falaise(modele: String, ou: Vector3, angle: float, echelle: float, solide: bool) -> void:
	var paroi := vue("falaises/" + modele)
	paroi.position = ou
	paroi.rotation_degrees.y = angle
	paroi.scale = Vector3.ONE * echelle
	for dessin: MeshInstance3D in paroi.find_children("*", "MeshInstance3D", true, false):
		dessin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for i in dessin.mesh.get_surface_count():
			dessin.set_surface_override_material(i, _roche_de(dessin.mesh.surface_get_material(i)))
		if solide:
			dessin.create_trimesh_collision()
			(dessin.get_child(-1) as StaticBody3D).collision_layer = Calques.DECOR
	add_child(paroi)


# Un passage fermé entre deux roches, sans rien à voir. Une seule face arrête : qui serait déjà
# derrière en sort. Le calque des créneaux : ni la vue, ni les flèches, ni les sorts ne s'y arrêtent.
func _boucher(a: Vector3, b: Vector3, haut: float) -> void:
	var monte := Vector3.UP * (haut - a.y)
	var face := ConcavePolygonShape3D.new()
	face.set_faces(PackedVector3Array([a, a + monte, b, b, a + monte, b + monte]))
	var forme := CollisionShape3D.new()
	forme.set_meta(MaillagesPleins.UNE_FACE, true)
	forme.shape = face
	var corps := StaticBody3D.new()
	corps.name = "Bouchon"
	corps.collision_layer = Calques.CRENEAUX
	corps.collision_mask = 0
	corps.add_child(forme)
	add_child(corps, true)


# La roche scannée, mouillée, avec un grain fin par-dessus : de près, l'image seule serait floue.
func _roche_de(scan: BaseMaterial3D) -> ShaderMaterial:
	if not _roches.has(scan):
		var m := ShaderMaterial.new()
		m.shader = PAROI
		m.set_shader_parameter("couleur", scan.albedo_texture)
		m.set_shader_parameter("relief", scan.normal_texture)
		m.set_shader_parameter("grain", load(PIECES + "matieres/grain.webp"))
		_roches[scan] = m
	return _roches[scan]


## Une pièce posée là, avec ses collisions si elle en a.
static func poser(parent: Node3D, piece: String, ou: Vector3, angle := 0.0) -> Node3D:
	var objet := StaticBody3D.new()
	objet.collision_layer = Calques.DECOR
	objet.collision_mask = 0
	objet.position = ou
	objet.rotation_degrees.y = angle
	objet.add_child(vue(piece))
	var creneaux: StaticBody3D = null  # on tire par-dessus et entre, on ne passe pas au travers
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
		if String(choc["nom"]).begins_with("CollisionMerlon") or String(choc["nom"]).begins_with("CollisionParapet") \
				or String(choc["nom"]).begins_with("CollisionMeurtriere"):
			if creneaux == null:
				creneaux = StaticBody3D.new()
				creneaux.name = "Creneaux"
				creneaux.collision_layer = Calques.CRENEAUX
				creneaux.collision_mask = 0
				objet.add_child(creneaux)
			creneaux.add_child(forme)
			if String(choc["nom"]).begins_with("CollisionMeurtriere"):
				forme.set_meta("meurtriere", true)  # son nom, s'il revient, devient « @CollisionShape3D@… » (camera_rig.gd)
		else:
			objet.add_child(forme)
	# Les meurtrières (outils/grand_siege/forteresse.py) : test_meurtrieres_du_verrou.gd s'y place.
	var reperes := PIECES + piece + "_meurtrieres.json"
	if FileAccess.file_exists(reperes):
		var liste: Array = JSON.parse_string(FileAccess.get_file_as_string(reperes))
		for i in liste.size():
			var m: Dictionary = liste[i]
			var repere := Marker3D.new()
			repere.name = "Meurtriere%d" % (i + 1)
			repere.position = Vector3(m["lieu"][0], m["lieu"][1], m["lieu"][2])
			repere.rotation.y = atan2(-float(m["vers"][0]), -float(m["vers"][2]))
			objet.add_child(repere)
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
