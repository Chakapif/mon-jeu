extends Node3D
## =============================================================================
## chose_posee.gd — Un modèle posé par /poser : son dessin, sa collision, les chemins
## =============================================================================
## Tout objet de data/maquette.json au genre « modele ». Sa collision est celle du dessin
## (on entre dans une tour ouverte), ou un simple tronc (« tronc_m ») pour un arbre. Les
## ennemis le contournent : groupe « constructions », comme une maison (navigation_ennemis.gd).

const Calques := preload("res://scripts/calques.gd")
const NATURE := "res://assets/nature/"
const Remplacements := preload("res://scripts/remplacements.gd")

var boite := AABB()  # du dessin, à la taille 1, dans ce repère
var _faces := PackedVector3Array()
var _corps := StaticBody3D.new()
var _nature := ""  # le nom du modèle dans nature.gd, "" pour les autres


## [param fiche] : la ligne du modèle dans maquette.json.
func _init(fiche: Dictionary) -> void:
	if fiche["modele"].begins_with(NATURE):
		_nature = fiche["modele"].get_file().get_basename()
	var dessin := (load(Remplacements.chemin(fiche["modele"])) as PackedScene).instantiate() as Node3D
	add_child(dessin)
	for vue: MeshInstance3D in dessin.find_children("*", "MeshInstance3D", true, false):
		if vue.mesh == null:
			continue
		var repere := vue.transform
		var parent := vue.get_parent()
		while parent != self:
			repere = (parent as Node3D).transform * repere if parent is Node3D else repere
			parent = parent.get_parent()
		var forme := repere * vue.mesh.get_aabb()
		boite = forme if boite.size == Vector3.ZERO else boite.merge(forme)
		if not fiche.has("tronc_m"):
			_faces.append_array(repere * vue.mesh.get_faces())
	_corps.collision_mask = 0
	_corps.collision_layer = Calques.ARBRES if fiche.has("tronc_m") else Calques.DECOR
	var collision := CollisionShape3D.new()
	if fiche.has("tronc_m"):
		var tronc := CylinderShape3D.new()
		tronc.radius = fiche["tronc_m"]
		tronc.height = boite.size.y
		collision.shape = tronc
		collision.position.y = tronc.height / 2.0
		_faces = _tronc(tronc.radius, 3.0)
	else:
		var plein := ConcavePolygonShape3D.new()
		plein.backface_collision = true
		plein.set_faces(_faces)
		collision.shape = plein
	_corps.add_child(collision)
	add_child(_corps)


func _ready() -> void:
	add_to_group("constructions")  # navigation_ennemis.gd
	_habiller()


# Les arbres et les rochers n'ont pas d'image dans leur fichier : sans nature.gd, qui les
# habille sur la carte, ils seraient blancs.
func _habiller() -> void:
	var nature := get_parent().get_node_or_null("../Essais/Nature")
	if _nature == "" or nature == null:
		return
	var matiere: Material = nature.maillage(_nature).surface_get_material(0)
	for vue: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		vue.material_override = matiere


static func _tronc(rayon: float, haut: float) -> PackedVector3Array:
	var forme := CylinderMesh.new()
	forme.top_radius = rayon
	forme.bottom_radius = rayon
	forme.height = haut
	forme.radial_segments = 8
	forme.rings = 1
	return Transform3D(Basis.IDENTITY, Vector3.UP * haut / 2.0) * forme.get_faces()


func ajouter_aux_chemins(geometrie: NavigationMeshSourceGeometryData3D) -> void:
	geometrie.add_faces(_faces, global_transform)


## Sans calque le temps d'une lecture : le décor, lui, n'est lu qu'une fois.
func cacher_aux_chemins(caches: bool) -> void:
	_corps.collision_layer = 0 if caches else (Calques.ARBRES if _corps.get_child(0).shape is CylinderShape3D else Calques.DECOR)


## Comme maison.gd : on n'est à l'abri ni dans une tour ouverte ni sous un étal (retour_sur.gd).
func porte(_point: Vector3) -> bool:
	return false
