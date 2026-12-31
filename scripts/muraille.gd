extends Node3D
## =============================================================================
## muraille.gd — Une muraille autour de la carte, à la place des montagnes
## =============================================================================
## Posé sur la carte d'essai seulement (scenes/essai.tscn, nœud Essais/Muraille,
## avant Nature et SolLande qui lisent le relief), éteint par le système
## « muraille ». Il pose un sol où la montagne est rabotée et où un chemin plat va
## du château au lac (outils/generer_terrain_lande.gd), fait descendre le décor
## avec, puis dresse le mur : pans, tours, coins, arche de la rivière, porte de
## la gare et grande porte du nord (porte_de_guerre.gd). Les squelettes postés au-delà du mur reviennent à l'intérieur. La carte
## des chemins des ennemis se calcule après, sur ce sol-là.
## Tous les réglages sont dans bdd/data/muraille.json.

const SYSTEME := "muraille"
const CHEMIN_REGLAGES := "res://scripts/bdd/data/muraille.json"
const SOL := "res://scenes/essais/terrain_lande_sol.res"
const COLLISION := "res://scenes/essais/terrain_lande_collision.res"
const PIERRE := preload("res://scripts/muraille.gdshader")
const Arbres := preload("res://scripts/arbres.gd")
const PorteDeGuerre := preload("res://scripts/porte_de_guerre.gd")
const Paysage := preload("res://scripts/lieux/paysage.gd")
const DECORS := ["Decors", "DecorsForest", "ForestFar", "DecorsCollines", "Essais/Rochers"]
const PAS_RELIEF := 2.5
## Longueur d'un morceau de mur dessiné d'un coup (m).
const TRONCON := 68.0
## Hauteur de ce qui bloque : on ne saute ni ne plane par-dessus.
const HAUT_BLOCAGE := 80.0
## Le sens de chaque côté : l'intérieur de la carte vers +Z de la pièce.
const COTES := {"nord": 0.0, "sud": PI, "ouest": PI / 2.0, "est": -PI / 2.0}

## La carte à entourer. Vide : la scène où ce nœud est posé.
@export var carte: NodePath

var reglages: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN_REGLAGES))
var pieces := {}  # pièce -> [Transform3D]

var _avant := PackedFloat32Array()
var _apres := PackedFloat32Array()
var _cote := 0


func _ready() -> void:
	if not Catalogue.systeme_actif(SYSTEME):
		return
	var racine := owner if carte.is_empty() else get_node(carte)
	_changer_le_sol(racine)
	for nom: String in DECORS:
		if racine.has_node(nom):
			_faire_descendre(racine.get_node(nom))
	_ranger_les_pieces()
	for piece: String in pieces:
		_dresser(piece)
	_bloquer(racine.get_node("Terrain/MursInvisibles"))
	_ramener_les_ennemis()
	add_to_group(Paysage.EN_PLUS)
	# La caméra ne l'efface jamais (fondu_arbres.gd) : le bras s'arrête devant ses blocs.
	add_to_group(&"mur_porteur")


# --- Le sol ---------------------------------------------------------------------

func _changer_le_sol(racine: Node) -> void:
	var dessin: MeshInstance3D = racine.get_node("Terrain/Sol/Mesh")
	_avant = _hauteurs(dessin.mesh)
	dessin.mesh = load(SOL)
	Paysage.relever_le_sol(racine)  # les buttes de la campagne, sur le nouveau sol
	_apres = _hauteurs(dessin.mesh)
	var plein: ConcavePolygonShape3D = load(COLLISION).duplicate()  # rien de solide derrière le mur
	var faces := plein.get_faces()
	for i in faces.size():
		faces[i].y += Paysage.bosse(faces[i].x, faces[i].z)
	plein.set_faces(faces)
	(racine.get_node("Terrain/Sol/Collision") as CollisionShape3D).shape = plein


func _hauteurs(sol: Mesh) -> PackedFloat32Array:
	var points: PackedVector3Array = sol.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	_cote = roundi(sqrt(points.size()))
	var hauteurs := PackedFloat32Array()
	hauteurs.resize(points.size())
	for i in points.size():
		hauteurs[i] = points[i].y
	return hauteurs


## De combien le sol a monté ou descendu à cet endroit (m).
func ecart(x: float, z: float) -> float:
	return _lire(_apres, x, z) - _lire(_avant, x, z)


func _lire(h: PackedFloat32Array, x: float, z: float) -> float:
	var demi := (_cote - 1) * PAS_RELIEF / 2.0
	var u := clampf((x + demi) / PAS_RELIEF, 0.0, _cote - 1.01)
	var v := clampf((z + demi) / PAS_RELIEF, 0.0, _cote - 1.01)
	var i := int(v) * _cote + int(u)
	return lerpf(lerpf(h[i], h[i + 1], u - int(u)), lerpf(h[i + _cote], h[i + _cote + 1], u - int(u)), v - int(v))


# Arbres, buissons et rochers suivent le sol. Les paquets servent aussi aux autres
# cartes : on n'écrit que dans une copie.
func _faire_descendre(decor: Node) -> void:
	for corps: Node3D in decor.get_children().filter(func(n: Node) -> bool: return n is StaticBody3D):
		corps.global_position.y += ecart(corps.global_position.x, corps.global_position.z)
	for paquet: MultiMeshInstance3D in decor.find_children("*", "MultiMeshInstance3D", true, false):
		var copie := paquet.multimesh.duplicate() as MultiMesh
		var places := copie.buffer
		@warning_ignore("integer_division")
		var taille := places.size() / copie.instance_count
		for i in copie.instance_count:
			var ou := paquet.global_transform * Arbres.lire_dans(places, copie.instance_count, i).origin
			places[i * taille + 7] += ecart(ou.x, ou.z) / paquet.global_basis.get_scale().y
		copie.buffer = places
		paquet.multimesh = copie


# --- Au pied du mur ---------------------------------------------------------------

## Les éboulis : des tas de rochers tombés contre le mur, toujours les mêmes, jamais devant une
## ouverture. paysage.gd les pose et les dessine avec les siens : [modèle, x, z, cap, taille,
## penché sur x, penché sur z, hauteur en plus, arrête le héros]. Les petits ne l'arrêtent pas :
## à hauteur de genou, on ne comprend pas ce qui bloque.
func pierres_en_plus() -> Array:
	var r: Dictionary = reglages["eboulis"]
	var hasard := RandomNumberGenerator.new()
	hasard.seed = int(r["graine"])
	var pierres := []
	var ligne := float(reglages["ligne"])
	for cote: String in COTES:
		var base := Basis(Vector3.UP, COTES[cote])
		var trous := _ouvertures(cote)
		var ici := -ligne + 12.0 + hasard.randf() * float(r["ecart_m"])
		while ici < ligne - 12.0:
			if trous.all(func(t: Dictionary) -> bool:
				return absf(ici - le_long(cote, t["place"])) > float(t["large"]) / 2.0 + float(r["loin_des_portes_m"])):
				for k in 1 + hasard.randi_range(int(r["petits"][0]), int(r["petits"][1])):
					var gros := k == 0
					var tailles: Array = r["taille_gros"] if gros else r["taille_petits"]
					var devant: Array = r["devant_gros_m"] if gros else r["devant_petits_m"]
					var ou := base.x * (ici + (0.0 if gros else hasard.randfn(0.0, float(r["etale_m"])))) \
						- base.z * (ligne - hasard.randf_range(devant[0], devant[1]))
					pierres.append([["bloc_a", "bloc_b"][hasard.randi() % 2] if gros else "eclat", ou.x, ou.z, hasard.randf() * 360.0,
						hasard.randf_range(tailles[0], tailles[1]), hasard.randf_range(-20.0, 20.0), hasard.randf_range(-20.0, 20.0), 0.0, gros])
			ici += float(r["ecart_m"]) * hasard.randf_range(0.5, 1.5)
	return pierres


# --- Le mur ---------------------------------------------------------------------

# Les ouvertures d'un côté, dans l'ordre du mur.
func _ouvertures(cote: String) -> Array:
	var trous: Array = reglages["ouvertures"].filter(func(o: Dictionary) -> bool: return o["cote"] == cote)
	trous.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return le_long(cote, a["place"]) < le_long(cote, b["place"]))
	return trous


## La place, le long du mur, d'un point de la carte (x au nord et au sud, z ailleurs).
static func le_long(cote: String, place: float) -> float:
	return place if cote in ["nord", "est"] else -place


func _ranger_les_pieces() -> void:
	var ligne := float(reglages["ligne"])
	for cote: String in COTES:
		var base := Basis(Vector3.UP, COTES[cote])
		var milieu := -base.z * ligne
		var trous := _ouvertures(cote)
		var bords: Array[float] = [-ligne + 5.0]
		for trou: Dictionary in trous:
			var ici := le_long(cote, trou["place"])
			var demi := float(trou["large"]) / 2.0
			bords.append_array([ici - demi, ici + demi])
			if trou.has("grande_porte"):
				_dresser_la_porte(trou, Transform3D(base, milieu + base.x * ici))
			else:
				_poser(trou["piece"], Transform3D(base, milieu + base.x * ici))
			if trou.has("porte") and not trou.get("ouverte", false):
				_poser(trou["porte"], Transform3D(base, milieu + base.x * ici))
			for sens: float in [-1.0, 1.0]:
				_poser("muraille_tour", Transform3D(base, milieu + base.x * (ici + sens * (demi + 3.0))))
		bords.append(ligne - 5.0)
		for k in range(0, bords.size(), 2):
			var long := bords[k + 1] - bords[k]
			var nombre := maxi(1, roundi(long / float(reglages["pan"])))
			for i in nombre:
				_poser("muraille_pan_a" if i % 2 == 0 else "muraille_pan_b", Transform3D(
					base * Basis.from_scale(Vector3(long / nombre / float(reglages["pan"]), 1.0, 1.0)),
					milieu + base.x * (bords[k] + (i + 0.5) * long / nombre)))
		for place: float in reglages["tours"]:
			if trous.all(func(t: Dictionary) -> bool:
				return absf(place - le_long(cote, t["place"])) > float(t["large"]) / 2.0 + 9.0):
				var hauts: Array = reglages["hauteurs_des_tours"]
				var haut := float(hauts[pieces.get("muraille_tour", []).size() % hauts.size()])
				_poser("muraille_tour", Transform3D(base * Basis.from_scale(Vector3(1.0, haut, 1.0)), milieu + base.x * place))
		_poser("muraille_coin", Transform3D(base, milieu + base.x * ligne))


func _poser(piece: String, ou: Transform3D) -> void:
	pieces.get_or_add(piece, []).append(ou)


# Une porte qui s'ouvre est un nœud à part, avec ses battants et ce qui bloque.
func _dresser_la_porte(trou: Dictionary, ou: Transform3D) -> void:
	var porte := PorteDeGuerre.new()
	porte.name = String(trou["grande_porte"]["nom"]).to_pascal_case()
	porte.fiche = trou["grande_porte"]
	porte.reglages = reglages["portes"]
	porte.pierre = _matiere("pierre")
	porte.transform = ou
	add_child(porte)


func _dresser(piece: String) -> void:
	var scene := (load(reglages["dossier"] + piece + ".glb") as PackedScene).instantiate()
	var maillage: Mesh = ([scene] + scene.find_children("*", "MeshInstance3D", true, false)).filter(
		func(n: Node) -> bool: return n is MeshInstance3D)[0].mesh
	scene.free()
	for surface in maillage.get_surface_count():
		var nom := "pierre" if surface == 0 else "moellon"
		maillage.surface_set_material(surface, _matiere("bois" if piece == "muraille_porte" else nom))
	# Un paquet par tronçon : ce qui est derrière la caméra, ou trop loin pour faire
	# de l'ombre, ne se dessine pas. En un seul paquet, tout le tour le serait toujours.
	var troncons := {}
	for ou: Transform3D in pieces[piece]:
		troncons.get_or_add(Vector2i((Vector2(ou.origin.x, ou.origin.z) / TRONCON).round()), []).append(ou)
	for place: Vector2i in troncons:
		var paquet := MultiMeshInstance3D.new()
		paquet.name = "%s_%d_%d" % [piece.to_pascal_case(), place.x, place.y]
		paquet.multimesh = MultiMesh.new()
		paquet.multimesh.transform_format = MultiMesh.TRANSFORM_3D
		paquet.multimesh.mesh = maillage
		paquet.multimesh.instance_count = troncons[place].size()
		for i in troncons[place].size():
			paquet.multimesh.set_instance_transform(i, troncons[place][i])
		add_child(paquet)


func _matiere(nom: String) -> ShaderMaterial:
	if has_meta(nom):
		return get_meta(nom)
	var r: Dictionary = reglages["pierre"]
	var matiere := ShaderMaterial.new()
	matiere.shader = PIERRE
	matiere.set_shader_parameter("image", load(r[nom]["image"]))
	matiere.set_shader_parameter("relief", load(r[nom]["relief"]))
	matiere.set_shader_parameter("mousse", load(reglages["dossier"] + r["mousse"]))
	matiere.set_shader_parameter("teinte_mousse", Vector3(r["teinte_mousse"][0], r["teinte_mousse"][1], r["teinte_mousse"][2]))
	matiere.set_shader_parameter("au_loin", Vector3(r["au_loin"][0], r["au_loin"][1], r["au_loin"][2]))
	matiere.set_shader_parameter("distances", Vector2(r["distances_au_loin"][0], r["distances_au_loin"][1]))
	matiere.set_shader_parameter("echelle", Vector2.ONE / float(r["metres_par_image"]))
	set_meta(nom, matiere)
	return matiere


# Un mur plein de chaque côté, jusqu'en haut ; il remplace les quatre murs
# invisibles d'avant, 40 m plus loin. Derrière lui le sol se voit, mais il n'est plus
# solide : qui passerait par-dessus tombe, et hors_carte.gd le ramène. Une porte
# « ouverte » laisse un trou, bouché au-dessus de son arche : à elle d'arrêter les gens
# quand ses battants sont fermés (porte_de_guerre.gd).
func _bloquer(anciens: StaticBody3D) -> void:
	var ligne := float(reglages["ligne"])
	for cote: String in COTES:
		var base := Basis(Vector3.UP, COTES[cote])
		var pans := [] # début, fin, bas
		var debut := -ligne - 5.0
		for trou: Dictionary in _ouvertures(cote):
			if trou.get("ouverte", false):
				var ici := le_long(cote, trou["place"])
				var demi := float(trou["passage"]) / 2.0
				pans.append([debut, ici - demi, -5.0])
				pans.append([ici - demi, ici + demi, float(trou["haut"])])
				debut = ici + demi
		pans.append([debut, ligne + 5.0, -5.0])
		var blocage: CollisionShape3D = anciens.get_node("Mur_" + cote.capitalize())
		for k in pans.size():
			if k > 0:
				blocage = CollisionShape3D.new()
				anciens.add_child(blocage)
			var forme := BoxShape3D.new()
			forme.size = Vector3(pans[k][1] - pans[k][0], HAUT_BLOCAGE - 5.0 - pans[k][2], float(reglages["epaisseur"]))
			blocage.shape = forme
			blocage.transform = Transform3D(base, -base.z * ligne + base.x * (pans[k][0] + pans[k][1]) / 2.0
				+ Vector3.UP * (HAUT_BLOCAGE - 5.0 + pans[k][2]) / 2.0)


# Les squelettes postés dans la montagne se retrouveraient dehors, derrière le mur.
func _ramener_les_ennemis() -> void:
	var bulle := get_tree().get_first_node_in_group("postes_ennemis")
	if bulle == null:
		return
	for nom: String in reglages["postes"]:
		var ou: Array = reglages["postes"][nom]
		bulle.deplacer(nom, Vector3(ou[0], ou[1] + 0.05 + Paysage.bosse(ou[0], ou[2]), ou[2]))
