extends Node3D
## =============================================================================
## sol_lande.gd — Le sol gris et l'herbe sèche de la haute lande froide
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
const EAU := preload("res://scripts/eau_lande.gdshader")
const Dome := preload("res://scripts/dome_magique.gd")
const MarcheVersLeNord := preload("res://scripts/marche_vers_le_nord.gd")
## Autant que dans herbe_lande.gdshader. Au-delà, la plus ancienne s'efface.
const MARQUES := 16
## Autour d'une construction, en mètres. Le masque a un point par mètre et se lit adouci : il en
## faut autant pour qu'aucun brin ne reste dedans.
const BORD_NU := 1.0

## La carte à couvrir. Vide : la scène où ce nœud est posé.
@export var carte: NodePath

var reglages: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN_REGLAGES))
var herbe: MultiMeshInstance3D

var _matiere_herbe: ShaderMaterial
var _etendue := AABB()  # du relief, en mètres
var _marques: Array[Dictionary] = []  # {place: Vector4, reste: secondes}
var _masque: Image            # celui de l'herbe, avant toute construction
var _emprises: Array[Rect2] = []
var _monde: Node3D  # le terrain d'une carte décrite par des données, à qui on a donné notre sol
var _habilles: Array[MeshInstance3D] = []  # le sol et l'eau, à qui on a donné une matière


func _ready() -> void:
	set_process(false)
	if not Catalogue.systeme_actif(SYSTEME):
		return
	var racine := owner if carte.is_empty() else get_node(carte)
	var terrain := racine.get_node("Terrain")
	var sol: Dictionary = reglages["sol"].duplicate()
	var touffes: Dictionary = reglages["herbe"].duplicate()
	# Les versions allégées, à mesurer au banc avant de les garder (sol_lande.json, « legers »).
	if Catalogue.systeme_actif("sol_leger"):
		sol.merge(reglages["legers"]["sol"], true)
		get_node("/root/Debug").noter("image", "sol allégé : %s" % JSON.stringify(reglages["legers"]["sol"]))
	if Catalogue.systeme_actif("herbe_legere"):
		touffes.merge(reglages["legers"]["herbe"], true)
		get_node("/root/Debug").noter("image", "herbe allégée : %s" % JSON.stringify(reglages["legers"]["herbe"]))
	var matiere_sol := _matiere(SOL, sol)
	_matiere_herbe = _matiere(HERBE, touffes)
	for teinte: String in ["paille", "vert_gris"]:  # au-delà du tapis, le sol continue l'herbe
		matiere_sol.set_shader_parameter(teinte, _matiere_herbe.get_shader_parameter(teinte))
	var monde_de_donnees := terrain.has_method("habiller")
	if monde_de_donnees:
		_lire_un_monde(terrain, matiere_sol)
	else:
		_lire_la_carte(terrain.get_node("Sol/Mesh"), matiere_sol)
	_semer()
	if terrain.has_node("Eau"):
		_habiller_l_eau(terrain.get_node("Eau"), monde_de_donnees)
	add_to_group(GROUPE)
	set_process(true)
	relire_les_constructions.call_deferred()  # celles arrivées avant l'herbe


# La carte s'en va : chacun rend sa matière d'abord. Libérée en même temps que le maillage
# qui s'en sert, elle laisse une erreur dans le journal de Godot.
func _exit_tree() -> void:
	for maillage in _habilles:
		if is_instance_valid(maillage):
			maillage.material_override = null
	_habilles.clear()
	if is_instance_valid(_monde):
		_monde.habiller(_monde.matiere)
	_monde = null


## Couche l'herbe dans ce cercle (m) pendant [param duree] secondes : on y lit
## une annonce posée au sol.
func coucher(centre: Vector3, rayon: float, duree: float) -> void:
	_marquer(Vector4(centre.x, centre.z, rayon, 1.0), duree)


## Noircit et raccourcit l'herbe dans ce cercle, puis elle repousse.
func bruler(centre: Vector3, rayon: float, duree: float) -> void:
	_marquer(Vector4(centre.x, centre.z, rayon, -1.0), duree)


## Relit ce qui est construit : l'herbe ne pousse pas dessous, et revient quand c'est parti.
## Une construction (groupe « constructions ») dit sa place par emprise_au_sol(), en
## rectangles (x, z). À appeler quand l'une d'elles change :
##     get_tree().call_group("herbe_lande", "relire_les_constructions")
func relire_les_constructions() -> void:
	if _matiere_herbe == null or _monde != null or not is_inside_tree():
		return  # une carte de données a une autre image à la place du masque
	var emprises: Array[Rect2] = []
	for construction in get_tree().get_nodes_in_group("constructions"):
		if construction.has_method("emprise_au_sol") and not construction.is_queued_for_deletion():
			emprises.append_array(construction.emprise_au_sol())
	if emprises == _emprises:
		return
	_emprises = emprises
	if _masque == null:
		_masque = (_matiere_herbe.get_shader_parameter("masque") as Texture2D).get_image()
		if _masque.is_compressed():
			_masque.decompress()
	var image: Image = _masque.duplicate()
	for emprise in emprises:
		var points := _points_du_masque(emprise.grow(BORD_NU))
		for x in range(points.position.x, points.end.x):
			for y in range(points.position.y, points.end.y):
				var point := image.get_pixel(x, y)
				point.g = 0.0
				image.set_pixel(x, y, point)
	# Une copie, pour l'herbe seule : le sol garde son masque, et ses couleurs.
	_matiere_herbe.set_shader_parameter("masque", ImageTexture.create_from_image(image))


# Les points du masque dont le milieu est dans ce rectangle de la carte (m).
func _points_du_masque(place: Rect2) -> Rect2i:
	var zone: Array = reglages["zone"]
	var taille := Vector2(_masque.get_size())
	var echelle := taille / Vector2(zone[2], zone[3])
	var coin := Vector2(zone[0], zone[1])
	var de := ((place.position - coin) * echelle - Vector2.ONE * 0.5).ceil().max(Vector2.ZERO)
	var a := ((place.end - coin) * echelle - Vector2.ONE * 0.5).floor().min(taille - Vector2.ONE)
	return Rect2i(Vector2i(de), Vector2i((a - de + Vector2.ONE).max(Vector2.ZERO)))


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
			valeur = load(valeur if valeur.begins_with("res://") else reglages["dossier"] + MarcheVersLeNord.image(valeur))
		elif valeur is Array:
			match valeur.size():
				2: valeur = Vector2(valeur[0], valeur[1])
				3: valeur = Vector3(valeur[0], valeur[1], valeur[2])
				4: valeur = Vector4(valeur[0], valeur[1], valeur[2], valeur[3])
		matiere.set_shader_parameter(cle, valeur)
	return matiere


# La carte d'essai : un seul maillage, une grille carrée, et le masque fait pour elle.
func _lire_la_carte(sol: MeshInstance3D, matiere_sol: ShaderMaterial) -> void:
	sol.material_override = matiere_sol
	_habilles.append(sol)
	# Aucune pente n'est assez raide pour faire de l'ombre : le sol n'en calcule pas.
	sol.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var points: PackedVector3Array = sol.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var hauteurs := PackedFloat32Array()
	hauteurs.resize(points.size())
	for i in points.size():
		hauteurs[i] = points[i].y
	_etendue = sol.mesh.get_aabb()
	var z: Array = reglages["zone"]
	for matiere: ShaderMaterial in [matiere_sol, _matiere_herbe]:
		matiere.set_shader_parameter("zone", Vector4(z[0], z[1], z[2], z[3]))
	_donner_les_hauteurs(hauteurs)


# Une carte décrite par des données (scripts/monde/terrain_monde.gd) : on prend son relief,
# et son image des matières à la place du masque.
func _lire_un_monde(terrain: Node3D, matiere_sol: ShaderMaterial) -> void:
	var relief: RefCounted = terrain.relief
	var largeur: float = relief.largeur()
	var niveau_eau := -1000.0  # sans eau, pas de berge
	if terrain.has_node("Eau"):
		var eau: MeshInstance3D = terrain.get_node("Eau")
		niveau_eau = eau.position.y + eau.mesh.get_aabb().position.y
	# Le sol et l'herbe lisent leurs images aux places de la carte : un pays voisin est décalé.
	var ici := terrain.global_position
	var coin: Vector2 = relief.coin + Vector2(ici.x, ici.z)
	_etendue = AABB(Vector3(coin.x, -20.0, coin.y), Vector3(largeur, 270.0, largeur))
	for matiere: ShaderMaterial in [matiere_sol, _matiere_herbe]:
		matiere.set_shader_parameter("monde_de_donnees", true)
		matiere.set_shader_parameter("niveau_eau", niveau_eau)
		matiere.set_shader_parameter("zone", Vector4(coin.x, coin.y, largeur, largeur))
		_reprendre(terrain.matiere, matiere, ["masque", "teintes", "force_teintes", "chemins"])
		matiere.set_shader_parameter("chemins_zone", Vector4(coin.x, coin.y, largeur, largeur))
	_reprendre(terrain.matiere, matiere_sol, ["speciale", "speciale_taille", "speciale_teinte", "brume", "brume_ou", "contraste_r"])
	_reprendre_la_roche(terrain.matiere, matiere_sol)
	_donner_les_hauteurs(relief.hauteurs)
	terrain.habiller(matiere_sol)
	_monde = terrain


# Ses montagnes gardent leur roche : la nôtre est faite pour des talus.
func _reprendre_la_roche(de: ShaderMaterial, vers: ShaderMaterial) -> void:
	if de.get_shader_parameter("roche") == null:
		return
	vers.set_shader_parameter("roche", de.get_shader_parameter("roche"))
	if de.get_shader_parameter("roche_relief") != null:
		vers.set_shader_parameter("relief_r", de.get_shader_parameter("roche_relief"))
	if de.get_shader_parameter("roche_teinte") != null:
		vers.set_shader_parameter("reglage_r", de.get_shader_parameter("roche_teinte"))
	var tailles: Vector4 = vers.get_shader_parameter("tailles")
	if de.get_shader_parameter("roche_taille") != null:
		tailles.w = de.get_shader_parameter("roche_taille")
	vers.set_shader_parameter("tailles", tailles)


func _reprendre(de: ShaderMaterial, vers: ShaderMaterial, noms: Array) -> void:
	for nom: String in noms:
		var valeur: Variant = de.get_shader_parameter(nom)
		if valeur != null:
			vers.set_shader_parameter(nom, valeur)


# Un point de l'image par point du relief : elle déborde d'un demi-pas de chaque côté.
func _donner_les_hauteurs(hauteurs: PackedFloat32Array) -> void:
	var cote := roundi(sqrt(hauteurs.size()))
	var pas := Vector2(_etendue.size.x, _etendue.size.z) / float(cote - 1)
	_matiere_herbe.set_shader_parameter("hauteurs", ImageTexture.create_from_image(
		Image.create_from_data(cote, cote, false, Image.FORMAT_RF, hauteurs.to_byte_array())))
	_matiere_herbe.set_shader_parameter("zone_relief", Vector4(_etendue.position.x - pas.x / 2.0,
		_etendue.position.z - pas.y / 2.0, _etendue.size.x + pas.x, _etendue.size.z + pas.y))


# L'eau garde son maillage : le vol plané et les bruits d'eau y lisent sa hauteur et sa place.
# [param par_couleur] : la couleur de ses sommets donne la profondeur et le courant.
func _habiller_l_eau(eau: MeshInstance3D, par_couleur: bool) -> void:
	var matiere := _matiere(EAU, reglages["eau"])
	matiere.set_shader_parameter("par_couleur", par_couleur)
	matiere.set_shader_parameter("part_du_ciel", 0.0)  # elle dessine son propre reflet du ciel
	for nom: String in ["hauteurs", "zone_relief"]:
		matiere.set_shader_parameter(nom, _matiere_herbe.get_shader_parameter(nom))
	eau.material_override = matiere
	_habilles.append(eau)


# Un second pays reprend le tapis du premier : seule sa matière change.
func _semer() -> void:
	herbe = MultiMeshInstance3D.new()
	herbe.name = "Herbe"
	var voisin := get_tree().get_first_node_in_group(GROUPE)
	herbe.multimesh = voisin.herbe.multimesh if voisin != null else _tapis()
	herbe.custom_aabb = _etendue.grow(20.0)  # la vraie place de chaque touffe est dans le shader
	herbe.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	herbe.material_override = _matiere_herbe
	herbe.add_to_group(Dome.PAS_UN_OBSTACLE)  # la longue-vue regarde à travers
	add_child(herbe)


func _tapis() -> MultiMesh:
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
	var tapis := MultiMesh.new()
	tapis.transform_format = MultiMesh.TRANSFORM_3D
	tapis.mesh = _touffe()
	tapis.instance_count = nombre * nombre
	tapis.buffer = places
	return tapis


# Trois rectangles croisés, un peu penchés vers l'extérieur : six triangles. Leur rang (UV2)
# permet au shader de n'en garder que deux, puis un, quand la touffe s'éloigne.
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
			outil.set_uv2(Vector2(k, 0.0))
			outil.add_vertex(large * coin.x + penche * (1.0 + coin.y) + Vector3.UP * 0.62 * coin.y)
	outil.index()
	return outil.commit()
