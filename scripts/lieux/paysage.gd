extends Node3D
## =============================================================================
## paysage.gd — Remplir la carte autour du grand chemin : buttes, bosquets, vieux combats
## =============================================================================
## Carte d'essai, système « paysage », avec « marche_vers_le_nord ». Tout est dans
## data/paysage_nord.json. Trois couches :
##   - le relief : des buttes, et un plateau pour bâtir. relever() change le terrain avant que la carte s'ouvre, donc
##     avant la nature, le sol, les chemins des ennemis et la partie enregistrée ;
##   - de vrais arbres et des buissons de plus : nature.gd les plante avec les siens (on coupe
##     les arbres, ils passent en léger au loin) ;
##   - des rochers et des objets brisés, sans rôle : lances, boucliers, mantelets. Un seul
##     dessin par matière et par carré de 60 m. Les petits, vus à 80 m au plus, sont dans un
##     dessin à part, sans ombre.

const CHEMIN := "res://scripts/bdd/data/paysage_nord.json"
const SYSTEME := "paysage"
## Ceux qui ont des rochers à poser avec les nôtres : pierres_en_plus(), même format que « objets » (muraille.gd).
const EN_PLUS := "pierres_en_plus"
const Calques := preload("res://scripts/calques.gd")
const Arbres := preload("res://scripts/arbres.gd")
const Navigation := preload("res://scripts/navigation_ennemis.gd")
const Obstacles := preload("res://scripts/obstacles_visibles.gd")
const Remplacements := preload("res://scripts/remplacements.gd")
const DECORS := ["Decors", "DecorsForest", "ForestFar", "DecorsCollines", "Essais/Rochers"]
const PAS := 2.5       # m entre deux points du terrain
const CARRE := 60.0
const PETIT_M := 80.0   # m : un modèle qu'on ne voit pas de plus loin est petit, sans ombre
const GROS_M := 190.0

static var _donnees := {}
static var _buttes: Array = []
static var _plateaux: Array = []
static var _avant := PackedFloat32Array()  # les hauteurs du terrain, avant les plateaux

var _corps: StaticBody3D
var _roche := [null, null]  # la roche sombre ; celle des rochers remplacés
var _dessins := {}  # chemin -> dessin
var _coques := {}  # dessin d'un rocher -> les points de sa forme pleine
var _faces := PackedVector3Array()


static func actif() -> bool:
	return Catalogue.systeme_actif(SYSTEME) and Catalogue.systeme_actif("marche_vers_le_nord")


static func donnees() -> Dictionary:
	if _donnees.is_empty():
		_donnees = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN))
	return _donnees


## De combien le sol a monté à cet endroit (m) ; 0 si le système est éteint.
static func bosse(x: float, z: float) -> float:
	var y := 0.0
	for b: Array in _buttes:
		var d := Vector2(x - b[0], z - b[1]).length() / float(b[2])
		if d < 1.0:
			y += float(b[3]) * (1.0 - d * d * (3.0 - 2.0 * d))
	for p: Array in _plateaux:
		var d := Vector2(x - p[0], z - p[1]).length()
		if d < float(p[3]):
			y += maxf(float(p[4]) - _sol_d_avant(x, z), 0.0) * (1.0 - smoothstep(float(p[2]), float(p[3]), d))
	return y


static func _sol_d_avant(x: float, z: float) -> float:
	var cote := roundi(sqrt(_avant.size()))
	var ou := (Vector2(x, z) / PAS + Vector2.ONE * (cote - 1) / 2.0).clamp(Vector2.ZERO, Vector2.ONE * (cote - 1.001))
	var i := int(ou.x)
	var j := int(ou.y)
	var part := ou - Vector2(i, j)
	return lerpf(lerpf(_avant[j * cote + i], _avant[j * cote + i + 1], part.x),
		lerpf(_avant[(j + 1) * cote + i], _avant[(j + 1) * cote + i + 1], part.x), part.y)


func _init() -> void:
	name = "Paysage"


# --- Le relief --------------------------------------------------------------------

## Fait monter le terrain et ce qui est posé dessus. Avant l'ouverture de la carte (main.gd).
## À appeler même éteint : la carte d'avant a pu être relevée.
static func relever(carte: Node3D) -> void:
	_buttes = donnees()["buttes"] if actif() else []
	_plateaux = donnees()["plateaux"] if actif() else []
	if _buttes.is_empty():
		return
	relever_le_sol(carte)
	for nom: String in DECORS:
		if carte.has_node(nom):
			_faire_monter(carte.get_node(nom))


## Les buttes et les plateaux sur le sol qui est là. Encore appelé par qui le remplace par un autre
## (muraille.gd) : sans cela, les buttes partiraient avec l'ancien.
static func relever_le_sol(carte: Node) -> void:
	if _buttes.is_empty():
		return
	var dessin: MeshInstance3D = carte.get_node("Terrain/Sol/Mesh")
	var tableaux := dessin.mesh.surface_get_arrays(0)
	var points: PackedVector3Array = tableaux[Mesh.ARRAY_VERTEX]
	var normales: PackedVector3Array = tableaux[Mesh.ARRAY_NORMAL]
	var cote := roundi(sqrt(points.size()))
	var demi := (cote - 1) * PAS / 2.0
	_avant.resize(points.size())
	for k in points.size():
		_avant[k] = points[k].y
	var touches := {}
	for b: Array in _buttes + _plateaux.map(func(p: Array) -> Array: return [p[0], p[1], p[3]]):
		for j in range(maxi(int((b[1] - b[2] + demi) / PAS), 1), mini(int((b[1] + b[2] + demi) / PAS) + 2, cote - 1)):
			for i in range(maxi(int((b[0] - b[2] + demi) / PAS), 1), mini(int((b[0] + b[2] + demi) / PAS) + 2, cote - 1)):
				touches[j * cote + i] = true
	for k: int in touches:
		points[k].y += bosse(points[k].x, points[k].z)
	for k: int in touches:
		normales[k] = Vector3(points[k - 1].y - points[k + 1].y, 2.0 * PAS, points[k - cote].y - points[k + cote].y).normalized()
	tableaux[Mesh.ARRAY_VERTEX] = points
	tableaux[Mesh.ARRAY_NORMAL] = normales
	var sol := ArrayMesh.new()
	sol.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, tableaux)
	sol.surface_set_material(0, dessin.mesh.surface_get_material(0))
	dessin.mesh = sol
	var forme := ConcavePolygonShape3D.new()
	forme.set_faces(sol.get_faces())
	(carte.get_node("Terrain/Sol/Collision") as CollisionShape3D).shape = forme


# Arbres, buissons et rochers suivent le sol. Les paquets servent aussi aux autres cartes :
# on n'écrit que dans une copie. La carte n'est pas encore ouverte : places locales.
static func _faire_monter(decor: Node) -> void:
	for corps: Node in decor.get_children():
		if corps is StaticBody3D:
			corps.position.y += bosse(corps.position.x, corps.position.z)
	for paquet: MultiMeshInstance3D in decor.find_children("*", "MultiMeshInstance3D", true, false):
		var places := paquet.multimesh.buffer
		var nombre := paquet.multimesh.instance_count
		var change := false
		for i in nombre:
			var ou := paquet.transform * Arbres.lire_dans(places, nombre, i).origin
			var monte := bosse(ou.x, ou.z)
			if monte > 0.0:
				@warning_ignore("integer_division")
				places[i * (places.size() / nombre) + 7] += monte / paquet.basis.get_scale().y
				change = true
		if change:
			var copie := paquet.multimesh.duplicate() as MultiMesh
			copie.buffer = places
			paquet.multimesh = copie


# --- Arbres et buissons ---------------------------------------------------------------

## Pour nature.gd : [modèle, x, z, cap, taille] de chaque arbre et buisson de plus.
static func a_planter() -> Array:
	return donnees()["arbres"] + donnees()["buissons"] if actif() else []


# --- Les objets ----------------------------------------------------------------------

## À appeler quand la carte est prête. [param nature] : nature.gd, qui connaît les hauteurs.
func semer(nature: Node) -> void:
	_corps = StaticBody3D.new()
	_corps.collision_layer = Calques.DECOR
	_corps.collision_mask = 0
	add_child(_corps)
	var modeles: Dictionary = donnees()["modeles"]
	var carres := {}  # [carré x, carré z, petit] -> {matière: SurfaceTool}
	var objets: Array = donnees()["objets"].duplicate()
	for autre: Node in get_tree().get_nodes_in_group(EN_PLUS):
		objets.append_array(autre.pierres_en_plus())
	for o: Array in objets:
		var modele: Dictionary = modeles[o[0]]
		var cle := [floori(o[1] / CARRE), floori(o[2] / CARRE), float(modele["vu_m"]) <= PETIT_M]
		_poser(modele, o, _milieu(cle), carres.get_or_add(cle, {}), nature)
	var dessins := 0
	for cle: Array in carres:
		dessins += carres[cle].size()
		_dessiner(carres[cle], _milieu(cle), cle[2])
	add_to_group("constructions")  # navigation_ennemis.gd : ils contournent les gros
	Navigation.refaire(self)
	get_node("/root/Debug").noter("carte", "paysage : %d objets en %d dessins, %d arbres et buissons de plus, %d buttes" % [
		objets.size(), dessins, a_planter().size(), _buttes.size()])


func _milieu(cle: Array) -> Vector3:
	return Vector3((cle[0] + 0.5) * CARRE, 0.0, (cle[1] + 0.5) * CARRE)


# Ajoute l'objet au dessin de son carré, et ce qui arrête le héros.
func _poser(modele: Dictionary, o: Array, milieu: Vector3, par_matiere: Dictionary, nature: Node) -> void:
	var tour := Basis.from_euler(Vector3(deg_to_rad(o[5]), deg_to_rad(o[3]), deg_to_rad(o[6])))
	if modele.get("couche", false):
		tour = tour * Basis(Vector3.RIGHT, -PI / 2.0)
	var ici := Vector3(o[1], nature.hauteur_du_sol(o[1], o[2]) + float(o[7]), o[2])
	var place := Transform3D(tour.scaled(Vector3.ONE * float(o[4])), ici)
	var dessin := _dessin(modele["chemin"])
	for i in dessin.get_surface_count():
		var matiere := _roche_sombre(nature, Remplacements.remplace(modele["chemin"])) if modele.has("roche") \
				else dessin.surface_get_material(i)
		if not par_matiere.has(matiere):
			par_matiere[matiere] = SurfaceTool.new()
			par_matiere[matiere].begin(Mesh.PRIMITIVE_TRIANGLES)
			par_matiere[matiere].set_material(matiere)
		par_matiere[matiere].append_from(dessin, i, Transform3D(place.basis, ici - milieu))
	if o.size() > 8 and not o[8]:
		return  # il se voit, il n'arrête personne
	if modele.has("bloc"):
		_bloquer(modele["bloc"], Transform3D(tour, ici), float(o[4]))
	elif modele.has("roche") and (place * dessin.get_aabb()).end.y - nature.hauteur_du_sol(o[1], o[2]) > Obstacles.HAUTEUR_FRANCHIE:
		_arreter(dessin, place)  # plus bas qu'une marche, il n'arrête personne


func _dessin(chemin: String) -> Mesh:
	if not _dessins.has(chemin):
		var scene: Node = load(Remplacements.chemin(chemin)).instantiate()
		var vue: MeshInstance3D = ([scene] + scene.find_children("*", "MeshInstance3D", true, false)).filter(
			func(n: Node) -> bool: return n is MeshInstance3D)[0]
		_dessins[chemin] = vue.mesh
		scene.free()
	return _dessins[chemin]


# Tout ce qui est pareil dans un carré ne fait qu'un dessin.
func _dessiner(par_matiere: Dictionary, milieu: Vector3, petit: bool) -> void:
	var tout := ArrayMesh.new()
	for matiere: Material in par_matiere:
		par_matiere[matiere].commit(tout)
	var vue := MeshInstance3D.new()
	vue.mesh = tout
	vue.position = milieu
	vue.visibility_range_end = (PETIT_M if petit else GROS_M) + CARRE * 0.7  # le demi-carré, en plus
	if petit:
		vue.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(vue)


# La matière des rochers de nature.gd, plus sombre et plus moussue. Une seule pour tous, et une
# pour les rochers remplacés (data/remplacements.json), faite pour l'image de leur remplaçant.
func _roche_sombre(nature: Node, remplacee := false) -> Material:
	var ou := 1 if remplacee else 0
	if _roche[ou] == null:
		_roche[ou] = nature.maillage("bloc_b" if remplacee else "bloc_a").surface_get_material(0).duplicate()
		if _roche[ou] is ShaderMaterial:
			var teinte: Vector3 = _roche[ou].get_shader_parameter("teinte")
			_roche[ou].set_shader_parameter("teinte", teinte * 0.62)
			_roche[ou].set_shader_parameter("mousse", 0.75)
	return _roche[ou]


# Un rocher arrête là où il se dessine.
func _arreter(dessin: Mesh, place: Transform3D) -> void:
	if not _coques.has(dessin):
		_coques[dessin] = (dessin.create_convex_shape(true, true) as ConvexPolygonShape3D).points
	var points: PackedVector3Array = _coques[dessin].duplicate()
	for i in points.size():
		points[i] = place * points[i]
	var plein := ConvexPolygonShape3D.new()
	plein.points = points
	var forme := CollisionShape3D.new()
	forme.shape = plein
	_corps.add_child(forme)
	_faces.append_array(place * dessin.get_faces())


func _bloquer(bloc: Array, place: Transform3D, taille: float) -> void:
	var boite := BoxShape3D.new()
	boite.size = Vector3(bloc[0], bloc[1], bloc[2]) * taille
	var forme := CollisionShape3D.new()
	forme.shape = boite
	forme.transform = place * Transform3D(Basis.IDENTITY, Vector3.UP * boite.size.y / 2.0)
	_corps.add_child(forme)
	var plein := BoxMesh.new()
	plein.size = boite.size
	_faces.append_array(forme.transform * plein.get_faces())


# --- Les chemins des ennemis -------------------------------------------------------------

func ajouter_aux_chemins(geometrie: NavigationMeshSourceGeometryData3D) -> void:
	geometrie.add_faces(_faces, global_transform)


func cacher_aux_chemins(caches: bool) -> void:
	_corps.collision_layer = 0 if caches else Calques.DECOR


func porte(_point: Vector3) -> bool:
	return false
