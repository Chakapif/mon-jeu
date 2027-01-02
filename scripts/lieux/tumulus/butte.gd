extends Node3D
## =============================================================================
## butte.gd — Le tumulus : une butte d'herbe creuse, et ses pierres debout
## =============================================================================
## Taillé dans la masse au chargement avec les volumes de Godot (CSG) : un dôme bosselé,
## moins une salle ronde au plafond en gradins, un couloir et une cheminée. Le résultat
## devient un maillage et une collision ordinaires, et les volumes disparaissent. Mesures :
## « butte » de data/lieux_vivants/tumulus.json, dans le repère du lieu : l'entrée est vers
## +Z, le fond de la salle vers -Z, le sol à 0.
##
## Dedans, la lumière du jour ne compte pas : murs et pierres n'ont que les lampes.

const Calques := preload("res://scripts/calques.gd")
const ROCHE := preload("res://scripts/nature_roche.gdshader")
const MODELES := "res://assets/nature/%s.glb"
const Remplacements := preload("res://scripts/remplacements.gd")
const MATIERES := "res://assets/matieres/%s.webp"
const CONSTRUCTIONS := &"constructions"  # navigation_ennemis.gd
const ANNEAUX := 20
const PARTS := 56
## Au-delà, les pierres de la salle ne se dessinent plus : la butte les cache.
const VUE_DEDANS_M := 45.0

var fiche: Dictionary
## La collision, en triangles du repère de la butte.
var faces := PackedVector3Array()

var _corps := StaticBody3D.new()


func batir(la_fiche: Dictionary) -> void:
	fiche = la_fiche
	name = "Butte"
	_corps.name = "Corps"
	add_child(_corps)
	var volumes := _volumes()
	add_child(volumes)
	# Godot calcule les volumes à la fin de l'image.
	var maillage: ArrayMesh = null
	while maillage == null or maillage.get_surface_count() == 0:
		await get_tree().process_frame
		maillage = volumes.bake_static_mesh()
	var forme := volumes.bake_collision_shape()
	volumes.queue_free()
	faces = forme.get_faces()
	_ajouter_la_forme(_corps, forme)
	_montrer(maillage)
	_poser_le_seuil()
	_planter()
	add_to_group(CONSTRUCTIONS)
	add_to_group(&"abris")  # pluie.gd


## Le sol de la carte où le lieu est posé, pour porter la même herbe que lui.
func matiere_du_sol() -> Material:
	var sol := get_parent().get_parent().get_node_or_null("Terrain/Sol/Mesh") as MeshInstance3D
	return sol.get_active_material(0) if sol != null else null


# Le sol met de la roche claire sur toute pente : ici, c'est de l'herbe et de la terre qui
# recouvrent la butte. La même matière que lui, où sa roche devient son sous-bois.
func _herbe_en_pente() -> Material:
	var sol := matiere_du_sol() as ShaderMaterial
	if sol == null or sol.get_shader_parameter("roche") == null or sol.get_shader_parameter("sol_a") == null:
		return matiere_du_sol()
	var pente := sol.duplicate() as ShaderMaterial
	pente.set_shader_parameter("roche", sol.get_shader_parameter("sol_a"))
	pente.set_shader_parameter("relief_r", sol.get_shader_parameter("relief_a"))
	pente.set_shader_parameter("reglage_r", sol.get_shader_parameter("reglage_a"))
	pente.set_shader_parameter("contraste_r", 0.0)
	var tailles: Vector4 = sol.get_shader_parameter("tailles")
	tailles.w = tailles.x
	pente.set_shader_parameter("tailles", tailles)
	return pente


# Une dalle en pente douce : le bord de la butte est trop raide pour qu'on y monte à pied.
func _poser_le_seuil() -> void:
	var de: Array = fiche["seuil_m"][0]  # z, hauteur : dehors, sous l'herbe
	var a: Array = fiche["seuil_m"][1]   # dedans, au ras du couloir
	var bas := Vector3(0.0, de[1], de[0])
	var haut := Vector3(0.0, a[1], a[0])
	const EPAIS := 0.4
	var taille := Vector3(float(fiche["couloir_m"][0]) - 0.1, EPAIS, bas.distance_to(haut))
	var pente := Basis.looking_at(haut - bas)
	var place := Transform3D(pente, (bas + haut) / 2.0 - pente.y * EPAIS / 2.0)
	var dalle := pierre(taille, _herbe_en_pente())  # la terre d'autour, tassée
	dalle.name = "Seuil"
	dalle.transform = place
	add_child(dalle)
	for sommet: Vector3 in dalle.mesh.get_faces():
		faces.append(place * sommet)
	var forme := BoxShape3D.new()
	forme.size = taille
	var collision := CollisionShape3D.new()
	collision.shape = forme
	collision.transform = place
	_corps.add_child(collision)


## Une pierre taillée du lieu (dalle, trône, tombeau), sans la lumière du jour.
func pierre(taille: Vector3, matiere: Material = null) -> MeshInstance3D:
	var bloc := MeshInstance3D.new()
	var boite := BoxMesh.new()
	boite.size = taille
	bloc.mesh = boite
	bloc.material_override = matiere if matiere != null else sombre("roche", 0.45)
	return bloc


## [param image] de assets/matieres posée sur trois faces, éclairée par les lampes seules.
static func sombre(image: String, echelle: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = load(MATIERES % image)
	m.normal_enabled = true
	m.normal_texture = load(MATIERES % (image + "_relief"))
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3.ONE * echelle
	m.roughness = 1.0
	m.metallic_specular = 0.2
	m.disable_ambient_light = true
	return m


# --- Pour les chemins des ennemis (navigation_ennemis.gd) ---------------------------------

func ajouter_aux_chemins(geometrie: NavigationMeshSourceGeometryData3D) -> void:
	geometrie.add_faces(faces, global_transform)


func cacher_aux_chemins(caches: bool) -> void:
	for corps: StaticBody3D in find_children("*", "StaticBody3D", true, false):
		corps.collision_layer = 0 if caches else Calques.DECOR


# --- La masse --------------------------------------------------------------------------

func _volumes() -> CSGCombiner3D:
	var tout := CSGCombiner3D.new()
	var dome := CSGMesh3D.new()
	dome.mesh = _dome()
	dome.material = StandardMaterial3D.new()  # l'herbe, reconnue après la taille
	dome.material.resource_name = "herbe"
	tout.add_child(dome)
	var mur := sombre("roche", 0.4)
	var terre := sombre("terre", 0.5)
	var salle := CSGPolygon3D.new()
	salle.mode = CSGPolygon3D.MODE_SPIN
	salle.spin_sides = 24
	salle.polygon = _coupe_de_la_salle()
	salle.material = mur
	_creuser(tout, salle)
	var rayon: float = fiche["salle_m"]
	var fond := CSGCylinder3D.new()
	fond.radius = rayon - 0.05
	fond.height = 0.4
	fond.sides = 24
	fond.position.y = 0.17
	fond.material = terre
	_creuser(tout, fond)
	var long: float = float(fiche["rayon_m"]) + 3.0 - rayon * 0.9
	var milieu := Vector3(0.0, 0.0, rayon * 0.9 + long / 2.0)
	for part: Array in [[Vector3(fiche["couloir_m"][0], fiche["couloir_m"][1], long), 0.0, mur],
			[Vector3(float(fiche["couloir_m"][0]) - 0.05, 0.4, long), -0.03, terre]]:
		var boite := CSGBox3D.new()
		boite.size = part[0]
		boite.position = milieu + Vector3.UP * (part[0].y / 2.0 + part[1])
		boite.material = part[2]
		_creuser(tout, boite)
	return tout


func _creuser(tout: CSGCombiner3D, volume: CSGShape3D) -> void:
	volume.operation = CSGShape3D.OPERATION_SUBTRACTION
	tout.add_child(volume)


# La moitié de la salle vue de côté : le mur, les gradins du plafond, la cheminée.
func _coupe_de_la_salle() -> PackedVector2Array:
	var rayon: float = fiche["salle_m"]
	var y: float = fiche["mur_m"]
	var cheminee: float = fiche["cheminee_m"]
	var points := PackedVector2Array([Vector2.ZERO, Vector2(rayon, 0.0), Vector2(rayon, y)])
	while rayon > cheminee:
		rayon = maxf(rayon - float(fiche["gradin_m"][0]), cheminee)
		points.append(Vector2(rayon, y))
		y += float(fiche["gradin_m"][1])
		points.append(Vector2(rayon, y))
	points[-1].y = float(fiche["hauteur_m"]) + 3.0
	points.append(Vector2(0.0, points[-1].y))
	return points


## La hauteur de l'herbe à [param rayon] mètres du milieu, sans ses bosses. Un dôme jusqu'à
## « evase_depuis » de son rayon ; au-delà, son pied s'évase en pente douce sur « evase_m » de plus
## (un dôme seul finit à 47° : le héros butait au pied).
func hauteur(rayon: float) -> float:
	var r: float = fiche["rayon_m"]
	var depuis := float(fiche["evase_depuis"]) * r
	var dome := func(x: float) -> float: return float(fiche["hauteur_m"]) * (1.0 - x * x / (r * r)) - float(fiche["pied_m"]) * x / r
	if rayon <= depuis:
		return dome.call(rayon)
	var large := float(fiche["evase_m"]) + r - depuis
	var t := minf((rayon - depuis) / large, 1.0)
	var pente := -(2.0 * float(fiche["hauteur_m"]) * depuis / (r * r) + float(fiche["pied_m"]) / r)
	# Hermite : du dôme, à sa pente, jusqu'au pied à plat.
	return dome.call(depuis) * (2.0 * t * t * t - 3.0 * t * t + 1.0) + pente * large * (t * t * t - 2.0 * t * t + t) \
		- float(fiche["pied_m"]) * (3.0 * t * t - 2.0 * t * t * t)


## Jusqu'où va son pied, en mètres du milieu.
func rayon_au_pied() -> float:
	return float(fiche["rayon_m"]) + float(fiche["evase_m"])


## Vrai si [param point] (dans le monde) est pris dans la masse de terre : ni dans la salle, ni
## dans le couloir, mais sous l'herbe. Sa collision n'est qu'une peau : rien ne le sait autrement
## (scripts/test_obstacles.gd ne fait partir personne de là).
func enfoui(point: Vector3) -> bool:
	var ici := to_local(point)
	var r := Vector2(ici.x, ici.z).length()
	if r >= rayon_au_pied() or r < float(fiche["salle_m"]):
		return false
	if ici.z > 0.0 and absf(ici.x) < float(fiche["couloir_m"][0]) / 2.0:
		return false
	return hauteur(r) > ici.y + 0.3


## Vrai si [param point] est sous la terre, dans la salle ou le couloir : il n'y pleut pas (pluie.gd).
func abrite(point: Vector3) -> bool:
	var ici := to_local(point)
	var r := Vector2(ici.x, ici.z).length()
	if ici.y < -1.0 or r >= float(fiche["rayon_m"]) or hauteur(r) < ici.y + 1.0:
		return false
	return r < float(fiche["salle_m"]) or ici.z > 0.0 and absf(ici.x) < float(fiche["couloir_m"][0]) / 2.0


# Fermé par-dessous : Godot ne taille que des volumes pleins.
func _dome() -> ArrayMesh:
	var bruit := FastNoiseLite.new()
	bruit.seed = 11
	bruit.frequency = 0.13
	var rayon_max := rayon_au_pied()
	var point := func(i: int, k: int) -> Vector3:
		var rayon := rayon_max * i / ANNEAUX
		var angle := TAU * (k % PARTS) / PARTS
		var part := rayon / rayon_max
		var ici := Vector3(cos(angle) * rayon, 0.0, sin(angle) * rayon)
		# Les bosses s'effacent vers le bas : sur le flanc, elles faisaient des marches.
		ici.y = hauteur(rayon) + bruit.get_noise_2d(ici.x, ici.z) * float(fiche["bosses_m"]) * pow(1.0 - part * part, 3.0)
		return ici
	var fond := Vector3(0.0, -float(fiche["pied_m"]) - 2.0, 0.0)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in PARTS:
		var bas := [point.call(ANNEAUX, k) * Vector3(1, 0, 1) + fond, point.call(ANNEAUX, k + 1) * Vector3(1, 0, 1) + fond]
		var triangles := [[point.call(0, 0), point.call(1, k), point.call(1, k + 1)],
			[fond, bas[1], bas[0]],
			[point.call(ANNEAUX, k), bas[0], bas[1]], [point.call(ANNEAUX, k), bas[1], point.call(ANNEAUX, k + 1)]]
		for i in range(1, ANNEAUX):
			triangles.append([point.call(i, k), point.call(i + 1, k), point.call(i + 1, k + 1)])
			triangles.append([point.call(i, k), point.call(i + 1, k + 1), point.call(i, k + 1)])
		for triangle: Array in triangles:
			for sommet: Vector3 in triangle:
				st.add_vertex(sommet)
	st.generate_normals()
	return st.commit()


# L'herbe reprend la matière du sol de la carte : elle lit ses couleurs dans le maillage.
func _montrer(maillage: ArrayMesh) -> void:
	var fini := ArrayMesh.new()
	var herbe := _herbe_en_pente()
	for i in maillage.get_surface_count():
		var morceau := maillage.surface_get_arrays(i)
		var matiere := maillage.surface_get_material(i)
		if matiere != null and matiere.resource_name == "herbe":
			var couleurs := PackedColorArray()
			couleurs.resize((morceau[Mesh.ARRAY_VERTEX] as PackedVector3Array).size())
			couleurs.fill(Color(fiche["herbe"]))
			morceau[Mesh.ARRAY_COLOR] = couleurs
			matiere = herbe if herbe != null else matiere
		fini.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, morceau)
		fini.surface_set_material(fini.get_surface_count() - 1, matiere)
	var image := MeshInstance3D.new()
	image.name = "Image"
	image.mesh = fini
	image.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
	add_child(image)


# --- Les pierres debout ------------------------------------------------------------------

func _planter() -> void:
	var dehors := matiere_de_roche(false)
	var dedans := matiere_de_roche(true)
	add_child(rocher(fiche["linteau"]))
	for liste: Array in [[fiche["pierres_dehors"], dehors], [_couronne(), dedans]]:
		var par_modele := {}
		for p: Dictionary in liste[0]:
			par_modele.get_or_add(p["modele"], []).append(place(p))
			_heurter(place(p), p["epais_m"])
		for modele: String in par_modele:
			var semis := _semer(modele, par_modele[modele], liste[1])
			if liste[1] == dedans:
				semis.visibility_range_end = VUE_DEDANS_M
				semis.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


# Le mur de la salle : une pierre à chaque pas, sauf devant l'entrée et le trône.
func _couronne() -> Array:
	var pierres := []
	var nombre := int(fiche["pierres_du_mur"])
	for i in nombre:
		var angle := TAU * (i + 0.5) / nombre
		if absf(angle_difference(angle, 0.0)) < 0.3:
			continue
		var sens := Vector3(sin(angle), 0.0, cos(angle))
		var ici := sens * (float(fiche["salle_m"]) + 0.25)
		pierres.append({"modele": ["menhir_a", "menhir_c", "menhir_b"][i % 3], "x": ici.x, "y": -0.3, "z": ici.z,
			"tour_deg": rad_to_deg(angle) + 90.0 * (i % 4), "echelle": 0.72 + 0.05 * (i * 5 % 4),
			"penche_deg": 3.0 if i % 2 == 0 else -2.0, "epais_m": 0.75})
	return pierres


## Où se met une pierre des réglages.
func place(p: Dictionary) -> Transform3D:
	var tour := Basis(Vector3.UP, deg_to_rad(p["tour_deg"])) * Basis(Vector3.RIGHT, deg_to_rad(p.get("penche_deg", 0.0)))
	var etire: Array = p.get("etire", [1.0, 1.0, 1.0])
	return Transform3D(tour * Basis.from_scale(Vector3(etire[0], etire[1], etire[2]) * float(p["echelle"])),
		Vector3(p["x"], p["y"], p["z"]))


## Un seul rocher : la pierre du linteau, celle du faîte.
func rocher(p: Dictionary) -> MeshInstance3D:
	var noeud := MeshInstance3D.new()
	noeud.mesh = _maillage(p["modele"])
	noeud.material_override = matiere_de_roche(false, Remplacements.remplace(MODELES % p["modele"]))
	noeud.transform = place(p)
	return noeud


static func _maillage(modele: String) -> Mesh:
	var source: Node = (load(Remplacements.chemin(MODELES % modele)) as PackedScene).instantiate()
	var maillage: Mesh = (source.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh
	source.free()
	return maillage


func _semer(modele: String, places: Array, matiere: Material) -> MultiMeshInstance3D:
	var semis := MultiMesh.new()
	semis.transform_format = MultiMesh.TRANSFORM_3D
	semis.mesh = _maillage(modele)
	semis.instance_count = places.size()
	for i in places.size():
		semis.set_instance_transform(i, places[i])
	var noeud := MultiMeshInstance3D.new()
	noeud.name = modele.capitalize().replace(" ", "")
	noeud.multimesh = semis
	noeud.material_override = matiere
	add_child(noeud, true)
	return noeud


func _heurter(ou: Transform3D, epais: float) -> void:
	var forme := CylinderShape3D.new()
	forme.radius = epais
	forme.height = 4.0
	_ajouter_la_forme(_corps, forme, ou.origin + Vector3.UP * 2.0)


func _ajouter_la_forme(corps: StaticBody3D, forme: Shape3D, ou := Vector3.ZERO) -> void:
	var collision := CollisionShape3D.new()
	collision.shape = forme
	collision.position = ou
	corps.add_child(collision)


## La matière des rochers de la carte. [param sans_jour] : rien que les lampes.
## [param remplacee] : pour un rocher remplacé (data/remplacements.json), l'image de son remplaçant.
func matiere_de_roche(sans_jour: bool, remplacee := false) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = ROCHE
	if sans_jour:
		m.shader = Shader.new()
		m.shader.code = ROCHE.code.replace("specular_disabled;", "specular_disabled, ambient_light_disabled;")
	var image := "res://assets/nature/namaqua/namaqua" if remplacee else "res://assets/nature/rocher"
	m.set_shader_parameter("image", load(image + ".webp"))
	m.set_shader_parameter("relief", load(image + "_relief.webp"))
	m.set_shader_parameter("detail", load("res://assets/nature/lichen.webp"))
	for nom: String in fiche["roche"]:
		var valeur = fiche["roche"][nom]
		m.set_shader_parameter(nom, Vector3(valeur[0], valeur[1], valeur[2]) if valeur is Array else valeur)
	if sans_jour:
		m.set_shader_parameter("lueur", 0.0)
	return m
