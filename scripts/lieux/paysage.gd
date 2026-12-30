extends Node3D
## =============================================================================
## paysage.gd — Remplir la carte autour du grand chemin : buttes, bosquets, vieux combats
## =============================================================================
## Carte d'essai, système « paysage », avec « marche_vers_le_nord ». Tout est dans
## data/paysage_nord.json, _sud et _ouest, un fichier par tronçon. Trois couches :
##   - le relief : des buttes. relever() change le terrain avant que la carte s'ouvre, donc
##     avant la nature, le sol, les chemins des ennemis et la partie enregistrée ;
##   - de vrais arbres et des buissons de plus : nature.gd les plante avec les siens (on coupe
##     les arbres, ils passent en léger au loin) ;
##   - des rochers et des objets brisés, sans rôle : lances, boucliers, mantelets. Un seul
##     dessin par modèle et par carré de 60 m, sans ombre pour les petits, plus rien au-delà
##     de « vu_m ».

const TRONCONS := ["res://scripts/bdd/data/paysage_nord.json", "res://scripts/bdd/data/paysage_sud.json",
	"res://scripts/bdd/data/paysage_ouest.json"]
const SYSTEME := "paysage"
const Calques := preload("res://scripts/calques.gd")
const Arbres := preload("res://scripts/arbres.gd")
const Navigation := preload("res://scripts/navigation_ennemis.gd")
const DECORS := ["Decors", "DecorsForest", "ForestFar", "DecorsCollines", "Essais/Rochers"]
const PAS := 2.5       # m entre deux points du terrain
const CARRE := 60.0

static var _donnees := {}
static var _buttes: Array = []

var _corps: StaticBody3D
var _roche: Material
var _coques := {}  # dessin d'un rocher -> les points de sa forme pleine
var _faces := PackedVector3Array()


static func actif() -> bool:
	return Catalogue.systeme_actif(SYSTEME) and Catalogue.systeme_actif("marche_vers_le_nord")


## Les tronçons réunis : leurs listes bout à bout, leurs modèles ensemble.
static func donnees() -> Dictionary:
	if _donnees.is_empty():
		var tous := {"buttes": [], "arbres": [], "buissons": [], "objets": [], "modeles": {}}
		for chemin: String in TRONCONS:
			var troncon: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(chemin))
			for cle: String in tous:
				if tous[cle] is Array:
					tous[cle].append_array(troncon[cle])
				else:
					tous[cle].merge(troncon[cle])
		_donnees = tous
	return _donnees


## De combien le sol a monté à cet endroit (m) ; 0 si le système est éteint.
static func bosse(x: float, z: float) -> float:
	var y := 0.0
	for b: Array in _buttes:
		var d := Vector2(x - b[0], z - b[1]).length() / float(b[2])
		if d < 1.0:
			y += float(b[3]) * (1.0 - d * d * (3.0 - 2.0 * d))
	return y


func _init() -> void:
	name = "Paysage"


# --- Le relief --------------------------------------------------------------------

## Fait monter le terrain et ce qui est posé dessus. Avant l'ouverture de la carte (main.gd).
## À appeler même éteint : la carte d'avant a pu être relevée.
static func relever(carte: Node3D) -> void:
	_buttes = donnees()["buttes"] if actif() else []
	if _buttes.is_empty():
		return
	var dessin: MeshInstance3D = carte.get_node("Terrain/Sol/Mesh")
	var tableaux := dessin.mesh.surface_get_arrays(0)
	var points: PackedVector3Array = tableaux[Mesh.ARRAY_VERTEX]
	var normales: PackedVector3Array = tableaux[Mesh.ARRAY_NORMAL]
	var cote := roundi(sqrt(points.size()))
	var demi := (cote - 1) * PAS / 2.0
	var touches := {}
	for b: Array in _buttes:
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
	for nom: String in DECORS:
		if carte.has_node(nom):
			_faire_monter(carte.get_node(nom))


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
	var paquets := {}
	for o: Array in donnees()["objets"]:
		paquets.get_or_add([o[0], floori(o[1] / CARRE), floori(o[2] / CARRE)], []).append(o)
	for cle: Array in paquets:
		_dessiner(modeles[cle[0]], Vector3((cle[1] + 0.5) * CARRE, 0.0, (cle[2] + 0.5) * CARRE), paquets[cle], nature)
	add_to_group("constructions")  # navigation_ennemis.gd : ils contournent les gros
	Navigation.refaire(self)
	get_node("/root/Debug").noter("carte", "paysage : %d objets en %d dessins, %d arbres et buissons de plus, %d buttes" % [
		donnees()["objets"].size(), paquets.size(), a_planter().size(), _buttes.size()])


func _dessiner(modele: Dictionary, milieu: Vector3, objets: Array, nature: Node) -> void:
	var scene: Node = load(modele["chemin"]).instantiate()
	var vue: MeshInstance3D = ([scene] + scene.find_children("*", "MeshInstance3D", true, false)).filter(
		func(n: Node) -> bool: return n is MeshInstance3D)[0]
	var paquet := MultiMeshInstance3D.new()
	paquet.multimesh = MultiMesh.new()
	paquet.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	paquet.multimesh.mesh = vue.mesh
	paquet.multimesh.instance_count = objets.size()
	paquet.position = milieu
	paquet.visibility_range_end = float(modele["vu_m"]) + CARRE * 0.7  # le demi-carré, en plus
	if modele.has("roche"):
		paquet.material_override = _roche_sombre(nature)
	elif not (modele.has("bloc") or modele.has("creux")):
		paquet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for i in objets.size():
		var o: Array = objets[i]
		var tour := Basis.from_euler(Vector3(deg_to_rad(o[5]), deg_to_rad(o[3]), deg_to_rad(o[6])))
		if modele.get("couche", false):
			tour = tour * Basis(Vector3.RIGHT, -PI / 2.0)
		var ici := Vector3(o[1], nature.hauteur_du_sol(o[1], o[2]) + float(o[7]), o[2])
		paquet.multimesh.set_instance_transform(i, Transform3D(tour.scaled(Vector3.ONE * float(o[4])), ici - milieu))
		if modele.has("bloc"):
			_bloquer(modele["bloc"], Transform3D(tour, ici), float(o[4]))
		elif modele.has("creux"):
			_heurter(vue.mesh, Transform3D(tour.scaled(Vector3.ONE * float(o[4])), ici))
		elif modele.has("roche"):
			_arreter(vue.mesh, Transform3D(tour.scaled(Vector3.ONE * float(o[4])), ici))
	add_child(paquet)
	scene.free()


# La matière des rochers de nature.gd, plus sombre et plus moussue. Une seule pour tous.
func _roche_sombre(nature: Node) -> Material:
	if _roche == null:
		_roche = nature.maillage("bloc_a").surface_get_material(0).duplicate()
		if _roche is ShaderMaterial:
			var teinte: Vector3 = _roche.get_shader_parameter("teinte")
			_roche.set_shader_parameter("teinte", teinte * 0.62)
			_roche.set_shader_parameter("mousse", 0.75)
	return _roche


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


# Une ruine : on entre dans ses creux, on heurte ses murs.
func _heurter(dessin: Mesh, place: Transform3D) -> void:
	var murs := ConcavePolygonShape3D.new()
	murs.set_faces(place * dessin.get_faces())
	var forme := CollisionShape3D.new()
	forme.shape = murs
	_corps.add_child(forme)
	_faces.append_array(murs.get_faces())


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
