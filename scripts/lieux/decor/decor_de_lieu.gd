extends Node3D
## =============================================================================
## decor_de_lieu.gd — Ce qu'un lieu pose : modèles, murs, neige, et la place qu'il se fait
## =============================================================================
##     var decor := DecorDeLieu.new()
##     add_child(decor)              (enfant d'un lieu_vivant.gd, déjà à sa place)
##     decor.poser(fiche)
## Dans la fiche du lieu, tout en mètres et dans son repère :
##   "modeles"      { "maison": {"fichier": "res://…", "bloque": "forme" | "boite", "neige": 0.6} }
##                  « par » : seul le morceau de ce nom bloque (sans « par », tous) ; « matiere » : un modèle sans
##                  image prend cette pierre (matieres_pierre.gd)
##   "pieces"       [ {"modele", "x", "z", "enfonce", "tour_deg", "penche_deg": [x, z], "haut_m" ou "echelle"} ]
##   "clairiere_m"  les arbres et rochers de la carte s'effacent autour de chaque pièce
##   "neige"        {"rayon_m", "quantite"} : un tapis de vieille neige, par plaques

const Calques := preload("res://scripts/calques.gd")
const Arbres := preload("res://scripts/arbres.gd")
const Matieres := preload("res://scripts/lieux/matieres_pierre.gd")
const Remplacements := preload("res://scripts/remplacements.gd")
const NEIGE := preload("res://scripts/lieux/decor/neige_du_lieu.gdshader")
const DECORS := ["DecorsForest", "ForestFar", "DecorsCollines"]
const PAS_DU_TAPIS := 2.0   # m
const AU_DESSUS := 0.05     # m : le sol dessiné et celui qui porte ne sont pas tout à fait le même

static var _bruit: NoiseTexture2D
static var _pierres := {}

var pieces: Array[Node3D] = []

var _hauteurs := {}   # modèle -> hauteur du fichier


func poser(fiche: Dictionary) -> void:
	# Le sol d'abord, partout : une pièce posée passerait pour lui.
	if fiche.has("neige"):
		_etendre_la_neige(float(fiche["neige"]["rayon_m"]), float(fiche["neige"]["quantite"]))
	var sols: Array = fiche["pieces"].map(func(piece: Dictionary) -> float: return sol_ici(piece["x"], piece["z"]))
	for i in sols.size():
		var piece: Dictionary = fiche["pieces"][i]
		_poser_une(piece, fiche["modeles"][piece["modele"]], sols[i])
	var places := pieces.map(func(p: Node3D) -> Vector2: return Vector2(p.global_position.x, p.global_position.z))
	ouvrir_une_clairiere(get_parent().get_parent(), places, float(fiche["clairiere_m"]))


## La hauteur du sol sous un point du lieu, dans son repère.
func sol_ici(x: float, z: float) -> float:
	var monde := to_global(Vector3(x, 0.0, z))
	var y: Variant = get_parent().sol(monde)
	return (y if y != null else global_position.y) - global_position.y


func _poser_une(piece: Dictionary, genre: Dictionary, sol: float) -> void:
	var fichier := Remplacements.chemin(genre["fichier"])
	var scene := load(fichier) as PackedScene if ResourceLoader.exists(fichier) else null
	if scene == null:  # modèle absent ou pas importé : le lieu se pose sans lui
		(Engine.get_main_loop() as SceneTree).root.get_node("Debug").noter("lieu", "%s : %s ne s'ouvre pas (absent ou pas importé), pièce « %s » en (%.1f, %.1f) sautée" % [
			get_parent().name, genre["fichier"], piece["modele"], float(piece["x"]), float(piece["z"])])
		return
	var modele: Node3D = scene.instantiate()
	var mailles: Array[Node] = modele.find_children("*", "MeshInstance3D", true, false)
	if modele is MeshInstance3D:
		mailles.push_front(modele)
	var echelle := float(piece.get("echelle", 1.0))
	if piece.has("haut_m"):
		echelle = float(piece["haut_m"]) / _hauteur(piece["modele"], modele, mailles)
	var corps := StaticBody3D.new()
	corps.collision_layer = Calques.DECOR
	corps.collision_mask = 0
	corps.name = String(piece["modele"]).to_pascal_case()
	var penche: Array = piece.get("penche_deg", [0.0, 0.0])
	corps.rotation_degrees = Vector3(penche[0], piece.get("tour_deg", 0.0), penche[1])
	corps.position = Vector3(piece["x"], sol - float(piece.get("enfonce", 0.0)), piece["z"])
	# La taille va au dessin et à la forme, jamais au corps : Godot n'aime pas qu'on étire ce qui bloque.
	modele.scale *= echelle
	corps.add_child(modele)
	add_child(corps)
	for maille: MeshInstance3D in mailles:
		if genre.has("matiere"):
			maille.material_override = _pierre(genre["matiere"])
		if genre.has("bloque") and (not genre.has("par") or String(genre["par"]) in String(maille.name)):
			_bloquer(corps, maille, genre["bloque"])
		if float(genre.get("neige", 0.0)) > 0.0:
			maille.material_overlay = _neige(float(genre["neige"]), 0.0)
	pieces.append(corps)


func _hauteur(nom: String, modele: Node3D, mailles: Array[Node]) -> float:
	if not _hauteurs.has(nom):
		var boite := AABB()
		for maille: MeshInstance3D in mailles:
			var ici := _dans(modele, maille) * maille.mesh.get_aabb()
			boite = ici if boite.size == Vector3.ZERO else boite.merge(ici)
		_hauteurs[nom] = maxf(boite.end.y, 0.01)
	return _hauteurs[nom]


# La place d'un morceau dans son modèle, avant que rien ne soit dans la scène.
func _dans(modele: Node3D, maille: Node3D) -> Transform3D:
	var place := Transform3D.IDENTITY
	var noeud := maille
	while noeud != null:
		place = noeud.transform * place
		if noeud == modele:
			break
		noeud = noeud.get_parent() as Node3D
	return place


func _bloquer(corps: StaticBody3D, maille: MeshInstance3D, genre: String) -> void:
	var place := _dans(corps.get_child(0), maille)
	var forme := CollisionShape3D.new()
	if genre == "boite":
		var boite := place * maille.mesh.get_aabb()
		forme.shape = BoxShape3D.new()
		forme.shape.size = boite.size
		forme.position = boite.get_center()
	else:
		var faces := maille.mesh.get_faces()
		for i in faces.size():
			faces[i] = place * faces[i]
		forme.shape = ConcavePolygonShape3D.new()
		forme.shape.set_faces(faces)
		forme.shape.backface_collision = true  # un scan a des faces dans les deux sens
	corps.add_child(forme)


# --- La place ------------------------------------------------------------------------

## Rien n'est retiré de [param carte] : ces arbres et ces rochers ne se dessinent plus et ne gênent plus.
static func ouvrir_une_clairiere(carte: Node, places: Array, rayon: float) -> void:
	var pres := func(x: float, z: float) -> bool:
		return places.any(func(p: Vector2) -> bool: return p.distance_to(Vector2(x, z)) < rayon)
	var nature := carte.get_node_or_null("Essais/Nature")
	if nature != null:
		for modele: String in nature.groupes:
			var lieux: PackedVector2Array = nature.groupes[modele].lieux
			for rang in lieux.size():
				if pres.call(lieux[rang].x, lieux[rang].y):
					nature.montrer(modele, rang, false)
	for decor: String in DECORS:
		var foret := carte.find_child(decor, true, false)
		if foret != null:
			for corps: StaticBody3D in foret.find_children("*", "StaticBody3D", true, false):
				if (Arbres.est_un_arbre(corps) or Arbres.est_un_arbre(corps, "Roc")) and pres.call(corps.global_position.x, corps.global_position.z):
					corps.visible = false
					corps.collision_layer = 0


# --- La neige --------------------------------------------------------------------------

func _etendre_la_neige(rayon: float, quantite: float) -> void:
	var cote := ceili(rayon / PAS_DU_TAPIS)
	var outil := SurfaceTool.new()
	outil.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(-cote, cote + 1):
		for k in range(-cote, cote + 1):
			var x := i * PAS_DU_TAPIS
			var z := k * PAS_DU_TAPIS
			outil.add_vertex(Vector3(x, sol_ici(x, z) + AU_DESSUS, z))
	var large := 2 * cote + 1
	for i in large - 1:
		for k in large - 1:
			var a := i * large + k
			for rang: int in [a, a + large, a + 1, a + 1, a + large, a + large + 1]:
				outil.add_index(rang)
	outil.generate_normals()
	var tapis := MeshInstance3D.new()
	tapis.name = "Neige"
	tapis.mesh = outil.commit()
	tapis.material_override = _neige(quantite, rayon)
	tapis.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(tapis)


static func _pierre(nom: String) -> StandardMaterial3D:
	if not _pierres.has(nom):
		_pierres[nom] = Matieres.pierre(nom)
	return _pierres[nom]


## Un bruit doux, sans couture, le même pour tous les lieux.
static func bruit() -> NoiseTexture2D:
	if _bruit == null:
		_bruit = NoiseTexture2D.new()
		_bruit.seamless = true
		_bruit.width = 256
		_bruit.height = 256
		_bruit.noise = FastNoiseLite.new()
		_bruit.noise.frequency = 0.02
	return _bruit


static func _neige(quantite: float, rayon: float) -> ShaderMaterial:
	var matiere := ShaderMaterial.new()
	matiere.shader = NEIGE
	matiere.set_shader_parameter("bruit", bruit())
	matiere.set_shader_parameter("quantite", quantite)
	matiere.set_shader_parameter("rayon", rayon)
	return matiere
