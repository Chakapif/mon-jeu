extends Node3D
## =============================================================================
## forteresse.gd — Le Verrou : pose les pièces, leurs collisions et les torches
## =============================================================================
## La liste est dans data/mondes/grand_siege/forteresse.json. Chaque pièce est un modèle de
## assets/grand_siege/, avec ses collisions dans un .json du même nom (tous deux
## faits par outils/grand_siege/forteresse.py).

const Flamme := preload("res://scripts/grand_siege/flamme.gd")
const Calques := preload("res://scripts/calques.gd")
const PAROI := preload("res://scripts/grand_siege/paroi.gdshader")
const PIECES := "res://assets/grand_siege/"
const DONNEES := "res://scripts/bdd/data/mondes/grand_siege/forteresse.json"
const PAROI_HAUT_M := 40.0  # plus haut que tout saut
const CREUX_TIC_S := 0.5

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
	for c: Dictionary in donnees["creux"]:
		_fermer_un_creux(c)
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


# Un creux derrière une falaise, où rien ne se voit et d'où l'on ne sort presque jamais : une paroi
# invisible ferme son entrée, du même calque que la roche qu'elle prolonge, et ce qui reste quand même
# dans le creux (tombé de haut) revient dans la cour. Pas decoincer.gd : on y marche, on n'y est pas coincé.
func _fermer_un_creux(c: Dictionary) -> void:
	var milieu := (float(c["haut"]) + float(c["bas"])) / 2.0
	var a := Vector3(c["entree"][0], milieu, c["entree"][1])
	var b := Vector3(c["entree"][2], milieu, c["entree"][3])
	var boite := BoxShape3D.new()
	boite.size = Vector3(0.3, PAROI_HAUT_M, a.distance_to(b))
	var paroi := CollisionShape3D.new()
	paroi.shape = boite
	var corps := StaticBody3D.new()
	corps.name = "ParoiDuCreux"
	corps.collision_layer = Calques.DECOR
	corps.collision_mask = 0
	corps.add_child(paroi)
	add_child(corps, true)
	corps.look_at_from_position((a + b) / 2.0, b)

	var contour := PackedVector2Array()
	for p: Array in c["contour"]:
		contour.append(Vector2(p[0], p[1]))
	var forme := CollisionPolygon3D.new()
	forme.polygon = contour
	forme.depth = float(c["haut"]) - float(c["bas"])
	forme.rotation.x = PI / 2.0  # le contour est au sol, la profondeur devient la hauteur
	var zone := Area3D.new()
	zone.name = "Creux"
	zone.position.y = milieu
	zone.collision_layer = 0
	zone.collision_mask = Calques.DECOR | Calques.PERSONNAGES  # le héros est sur DECOR
	zone.add_child(forme)
	add_child(zone, true)
	var montre := Timer.new()
	montre.wait_time = CREUX_TIC_S
	montre.autostart = true
	var depuis := {}  # corps -> ses secondes dans le creux, d'affilée
	montre.timeout.connect(func() -> void: _surveiller_le_creux(zone, contour, c, depuis))
	zone.add_child(montre)


# Le milieu du corps doit être derrière la roche : celui qui se bat contre elle, dans la cour, n'y est jamais.
func _surveiller_le_creux(zone: Area3D, contour: PackedVector2Array, c: Dictionary, depuis: Dictionary) -> void:
	var avant := depuis.duplicate()
	depuis.clear()
	for qui: Node3D in zone.get_overlapping_bodies():
		if not qui is CharacterBody3D or not Geometry2D.is_point_in_polygon(Vector2(qui.global_position.x, qui.global_position.z), contour):
			continue
		var s: float = avant.get(qui, 0.0) + CREUX_TIC_S
		if s < float(c["apres_s"]):
			depuis[qui] = s
		else:
			_ramener(qui, Vector3(c["retour"][0], c["retour"][1], c["retour"][2]))


func _ramener(qui: CharacterBody3D, ou: Vector3) -> void:
	get_node("/root/Debug").noter("siege", "%s était dans la roche, en %s : ramené dans la cour" % [qui.name, qui.global_position.snappedf(0.1)])
	qui.velocity = Vector3.ZERO
	qui.global_position = ou
	qui.reset_physics_interpolation()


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
