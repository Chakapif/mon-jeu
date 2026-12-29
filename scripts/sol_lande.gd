extends Node3D
## =============================================================================
## sol_lande.gd — Le sol gris et l'herbe rousse de la haute lande froide
## =============================================================================
## Posé sur la carte d'essai seulement (scenes/essai.tscn, nœud Essais/SolLande),
## éteint par le système « sol_lande ». Le relief et ce qui bloque ne changent pas.
##
## L'herbe est un seul paquet MultiMesh qui suit la vue : la carte graphique lit
## la hauteur du sol et l'absence d'herbe dans deux images. Rien à ranger, un seul
## dessin. Elle se couche sous une annonce d'attaque et noircit sous une flamme :
##     get_tree().call_group("herbe_lande", "coucher", centre, rayon, duree)
##     get_tree().call_group("herbe_lande", "bruler", centre, rayon, duree)
## Tous les réglages sont dans bdd/data/sol_lande.json.

const SYSTEME := "sol_lande"
const GROUPE := "herbe_lande"
const CHEMIN_REGLAGES := "res://scripts/bdd/data/sol_lande.json"
const SOL := preload("res://scripts/sol_lande.gdshader")
const HERBE := preload("res://scripts/herbe_lande.gdshader")
## Autant que dans herbe_lande.gdshader. Au-delà, la plus ancienne s'efface.
const MARQUES := 16
## La grille du relief : un point tous les PAS_RELIEF mètres.
const PAS_RELIEF := 2.5

@export var carte: NodePath = ^"../.."

var reglages: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN_REGLAGES))
var herbe: MultiMeshInstance3D

var _matiere_herbe: ShaderMaterial
var _marques: Array[Dictionary] = []  # {place: Vector4, reste: secondes}


func _ready() -> void:
	set_process(false)
	if not Catalogue.systeme_actif(SYSTEME):
		return
	var racine := get_node(carte)
	var sol: MeshInstance3D = racine.get_node("Terrain/Sol/Mesh")
	sol.material_override = _matiere(SOL, reglages["sol"])
	# Aucune pente n'est assez raide pour faire de l'ombre : le sol n'en calcule pas.
	sol.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_assombrir_l_eau(racine.get_node("Terrain/Eau"))
	_semer(sol.mesh)
	add_to_group(GROUPE)
	set_process(true)


## Couche l'herbe dans ce cercle (m) pendant [param duree] secondes : on y lit
## une annonce posée au sol.
func coucher(centre: Vector3, rayon: float, duree: float) -> void:
	_marquer(Vector4(centre.x, centre.z, rayon, 1.0), duree)


## Noircit et raccourcit l'herbe dans ce cercle, puis elle repousse.
func bruler(centre: Vector3, rayon: float, duree: float) -> void:
	_marquer(Vector4(centre.x, centre.z, rayon, -1.0), duree)


func _marquer(place: Vector4, duree: float) -> void:
	if _marques.size() == MARQUES:
		_marques.pop_front()
	_marques.append({"place": place, "reste": duree})
	_montrer_les_marques()


func _montrer_les_marques() -> void:
	var places: Array[Vector4] = []
	for marque in _marques:
		places.append(marque["place"])
	places.resize(MARQUES)
	_matiere_herbe.set_shader_parameter("marques", places)
	_matiere_herbe.set_shader_parameter("nombre_marques", _marques.size())


func _process(delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera != null:
		var devant := -camera.global_basis.z * Vector3(1.0, 0.0, 1.0) * float(reglages["herbe"]["devant"])
		_matiere_herbe.set_shader_parameter("oeil", camera.global_position + devant)
	var avant := _marques.size()
	for marque in _marques:
		marque["reste"] -= delta
	_marques = _marques.filter(func(m: Dictionary) -> bool: return m["reste"] > 0.0)
	if _marques.size() != avant:
		_montrer_les_marques()


# Une image se cite par son nom, une couleur ou des tailles par leurs nombres.
func _matiere(shader: Shader, r: Dictionary) -> ShaderMaterial:
	var matiere := ShaderMaterial.new()
	matiere.shader = shader
	for cle: String in r:
		var valeur: Variant = r[cle]
		if valeur is String:
			valeur = load(reglages["dossier"] + valeur)
		elif valeur is Array:
			valeur = Vector4(valeur[0], valeur[1], valeur[2], valeur[3]) if valeur.size() == 4 \
				else Vector3(valeur[0], valeur[1], valeur[2])
		matiere.set_shader_parameter(cle, valeur)
	return matiere


# Une copie : la matière de l'eau sert aussi aux autres cartes.
func _assombrir_l_eau(eau: MeshInstance3D) -> void:
	var matiere := eau.material_override.duplicate() as ShaderMaterial
	for nom: String in reglages["eau"]:
		var c: Array = reglages["eau"][nom]
		matiere.set_shader_parameter(nom, Color(c[0], c[1], c[2], c[3]))
	eau.material_override = matiere


func _semer(relief: Mesh) -> void:
	var r: Dictionary = reglages["herbe"]
	var nombre := int(float(r["cote"]) / float(r["pas"]))
	var pas := float(r["cote"]) / nombre
	var hasard := RandomNumberGenerator.new()
	hasard.seed = 3
	var places := PackedFloat32Array()
	for x in nombre:
		for z in nombre:
			places.append_array(PackedFloat32Array([1, 0, 0, (x + hasard.randf()) * pas,
				0, 1, 0, 0, 0, 0, 1, (z + hasard.randf()) * pas]))
	herbe = MultiMeshInstance3D.new()
	herbe.name = "Herbe"
	herbe.multimesh = MultiMesh.new()
	herbe.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	herbe.multimesh.mesh = _touffe()
	herbe.multimesh.instance_count = nombre * nombre
	herbe.multimesh.buffer = places
	herbe.custom_aabb = AABB(Vector3(-400, -20, -400), Vector3(800, 80, 800))  # la vraie place est dans le shader
	herbe.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_matiere_herbe = _matiere(HERBE, r)
	_matiere_herbe.set_shader_parameter("hauteurs", _image_du_relief(relief))
	herbe.material_override = _matiere_herbe
	add_child(herbe)


# Trois rectangles croisés, un peu penchés vers l'extérieur : six triangles.
func _touffe() -> ArrayMesh:
	var outil := SurfaceTool.new()
	outil.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 3:
		var angle := k * PI / 3.0
		var large := Vector3(cos(angle), 0, sin(angle)) * 0.5
		var penche := Vector3(-sin(angle), 0, cos(angle)) * 0.10
		for coin: Vector2 in [Vector2(-1, 0), Vector2(1, 0), Vector2(1, 1), Vector2(-1, 0), Vector2(1, 1), Vector2(-1, 1)]:
			outil.set_normal(Vector3.UP)
			outil.set_uv(Vector2(0.5 + coin.x * 0.5, 1.0 - coin.y))
			outil.add_vertex(large * coin.x + penche * (1.0 + coin.y) + Vector3.UP * 0.62 * coin.y)
	outil.index()
	return outil.commit()


# La hauteur du sol, un point par sommet du relief.
func _image_du_relief(relief: Mesh) -> ImageTexture:
	var points: PackedVector3Array = relief.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var cote := roundi(sqrt(points.size()))
	var hauteurs := PackedFloat32Array()
	hauteurs.resize(points.size())
	for i in points.size():
		hauteurs[i] = points[i].y
	return ImageTexture.create_from_image(Image.create_from_data(cote, cote, false,
		Image.FORMAT_RF, hauteurs.to_byte_array()))
