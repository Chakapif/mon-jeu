extends Node3D
## =============================================================================
## marqueur_cible.gd — Sous l'ennemi choisi : une couronne en relief, dans sa matière
## =============================================================================
## Terre fendue et éclats d'os sous un squelette, cendre claire sous la créature de feu…
## Une ligne par famille d'ennemi dans bdd/data/marqueur_cible.json ; sinon, de la pierre.
## Ce n'est jamais une annonce : ni liseré braise ni or, et elle ne grandit pas.
## Trois dessins en tout, et un seul marqueur à la fois. Tout bouge dans les shaders ; ici,
## seize rayons lisent le sol quand l'ennemi marche. Les pics de roche et les matières sont
## ceux des zones d'attaque (effets_zone/).

const EffetsHeros := preload("res://scripts/effets_heros/effets_heros.gd")
const EffetsDanger := preload("res://scripts/effets_danger.gd")
const EffetZone := preload("res://scripts/effets_zone/effet_zone.gd")
const Roche := preload("res://scripts/effets_zone/roche.gd")
const SOL := preload("res://scripts/effets_heros/marqueur_sol.gdshader")
const BLOCS := preload("res://scripts/effets_heros/marqueur_blocs.gdshader")
const GRAINS := preload("res://scripts/effets_heros/marqueur_grains.gdshader")
const CHEMIN := "res://scripts/bdd/data/marqueur_cible.json"
const POINTS := 16      # comme dans marqueur.gdshaderinc
const RELIEF_M := 1.2   # plus haut ou plus bas : un mur, un vide, un vol ; on reste à ses pieds
const BOUGE_M := 0.02
const TROP_LOIN_M := 4.0  # il a changé de place d'un coup : on le rejoint aussitôt
const GROSSIT := 0.6    # sous un géant, les blocs grandissent moins vite que la couronne

static var _reglages := {}

var matiere := ""       ## le nom de sa matière du moment

var _qui := 0           # l'ennemi suivi, par son numéro
var _but := Vector3.ZERO
var _rayon := 0.0
var _releve := Vector3.INF
var _ne := 0.0          # de 0, sous terre, à 1
var _parcouru := 0.0
var _bouge := 0.0       # de 0, immobile, à 1
var _matieres: Array[ShaderMaterial] = []


static func reglages() -> Dictionary:
	if _reglages.is_empty():
		_reglages = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN))
	return _reglages


## Le nom de la matière de cet ennemi, d'après sa famille.
static func matiere_de(cible: Node) -> String:
	var fiche: Variant = cible.get("donnees")
	var famille: String = str(fiche.get("famille", "")) if fiche is Dictionary else ""
	return reglages()["familles"].get(famille, "neutre")


func _init() -> void:
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF  # placé à chaque image
	visible = false


## [param ampleur] : 1 pour un ennemi ordinaire, plus pour un gros corps.
func suivre(cible: Node3D, ampleur: float) -> void:
	_but = cible.get_global_transform_interpolated().origin
	var rayon: float = reglages()["rayon_m"] * ampleur
	if cible.get_instance_id() != _qui or not is_equal_approx(rayon, _rayon):
		if cible.get_instance_id() != _qui:  # dans le fichier de partie, une fois par ennemi choisi
			get_node("/root/Debug").noter("cible", "couronne : %s, %.2f m de rayon" % [matiere_de(cible), rayon])
		_qui = cible.get_instance_id()
		_rayon = rayon
		_ne = 0.0
		_bouge = 0.0
		global_position = _but
		_habiller(matiere_de(cible), pow(ampleur, GROSSIT))
		_relever()


## Dessinée une fois d'avance, là où personne ne la voit : le premier ennemi choisi ne fait pas
## de saccade. L'os a les trois dessins qui servent à toutes les matières.
func preparer(ou: Vector3) -> void:
	visible = true
	global_position = ou
	_but = ou
	_rayon = float(reglages()["rayon_m"])
	_habiller("os", 1.0)


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		_qui = 0
		return
	var avant := global_position
	if avant.distance_to(_but) > TROP_LOIN_M:
		global_position = _but
	else:
		global_position = avant.lerp(_but, 1.0 - exp(-float(reglages()["suit_par_s"]) * delta))
	var pas := avant.distance_to(global_position)
	_parcouru += pas
	_bouge = move_toward(_bouge, 1.0 if pas > delta * 0.5 else 0.0, delta * 4.0)
	_ne = minf(_ne + delta / float(reglages()["nait_s"]), 1.0)
	_donner("ne", _ne)
	_donner("parcouru", _parcouru)
	_donner("bouge", _bouge)
	if global_position.distance_to(_releve) > BOUGE_M:
		_relever()


# Le sol sous la couronne, vu de ses pieds.
func _relever() -> void:
	_releve = global_position
	var hauteurs := PackedFloat32Array()
	for i in POINTS:
		var dehors := Vector3.RIGHT.rotated(Vector3.UP, -i * TAU / POINTS) * _rayon
		var sol := EffetsDanger._au_sol(self, global_position + dehors, RELIEF_M)
		var ecart := sol.y - EffetsDanger.HAUTEUR_AU_SOL - global_position.y
		hauteurs.append(ecart if absf(ecart) <= RELIEF_M else 0.0)
	_donner("hauteurs", hauteurs)


func _donner(nom: String, valeur: Variant) -> void:
	for une in _matieres:
		une.set_shader_parameter(nom, valeur)


# --- Sa matière ----------------------------------------------------------------------

func _habiller(nom: String, taille: float) -> void:
	if nom == matiere and not _matieres.is_empty():
		_donner("rayon", _rayon)
		_donner("taille", taille)
		return
	matiere = nom
	_matieres.clear()
	for enfant in get_children():
		enfant.queue_free()
	var fiche: Dictionary = reglages()["matieres"][nom]
	var zone := EffetZone.matiere_de(fiche["zone"])
	var vole: Dictionary = (zone["grains"] as Dictionary).merged(fiche.get("grains", {}), true)
	_ajouter(_ruban(), SOL, fiche, zone)
	var forme: Mesh = _plume() if fiche["forme"] == "plume" else Roche.pic(5, 2)
	_ajouter(_semis(forme, int(fiche["nombre"])), BLOCS, fiche, zone)
	if int(vole["nombre"]) > 0:
		_ajouter(_semis(EffetZone.carre_nu(), int(vole["nombre"])), GRAINS, vole, zone)
	_donner("rayon", _rayon)
	_donner("taille", taille)
	_donner("tourne", float(fiche["tourne"]))


# Chaque réglage du même nom va dans le shader ; une couleur s'écrit en hexadécimal.
func _ajouter(dessin: GeometryInstance3D, shader: Shader, fiche: Dictionary, zone: Dictionary) -> void:
	var peau := ShaderMaterial.new()
	peau.shader = shader
	peau.set_shader_parameter("bruit", EffetZone.BRUIT)
	peau.set_shader_parameter("large_m", reglages()["large_m"])
	for couche in ["depot", "fil"]:
		peau.set_shader_parameter(couche + "_motif", EffetZone.MOTIFS.find(zone[couche][0]))
		peau.set_shader_parameter(couche, Color(str(zone[couche][1])))
		peau.set_shader_parameter(couche + "_force", zone[couche][2])
	for source: Dictionary in [zone, fiche]:
		for cle: String in source:
			if source[cle] is float:
				peau.set_shader_parameter(cle, source[cle])
			elif source[cle] is String and Color.html_is_valid(source[cle]):
				peau.set_shader_parameter(cle, Color(source[cle]))
	peau.set_shader_parameter("plume", fiche.get("forme", "") == "plume")
	dessin.material_override = peau
	dessin.custom_aabb = AABB(-Vector3.ONE * 8.0, Vector3.ONE * 16.0)  # les shaders déplacent tout
	dessin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(dessin)
	_matieres.append(peau)


static func _ruban() -> MeshInstance3D:
	var outil := SurfaceTool.new()
	outil.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in POINTS * 3 + 1:
		for cote in 2:
			outil.set_uv(Vector2(i / (POINTS * 3.0), cote))
			outil.add_vertex(Vector3.RIGHT * (1.0 + cote))
	var noeud := MeshInstance3D.new()
	noeud.mesh = outil.commit()
	return noeud


# Des formes en cercle : leur place, et trois tirages, vont au shader.
static func _semis(forme: Mesh, nombre: int) -> MultiMeshInstance3D:
	var hasard := RandomNumberGenerator.new()
	hasard.seed = 41
	var semis := MultiMesh.new()
	semis.transform_format = MultiMesh.TRANSFORM_3D
	semis.use_custom_data = true
	semis.mesh = forme
	semis.instance_count = nombre
	for i in nombre:
		semis.set_instance_transform(i, Transform3D.IDENTITY)
		semis.set_instance_custom_data(i, Color((i + hasard.randf_range(-0.3, 0.3)) / nombre + 1.0,
				hasard.randf(), hasard.randf(), hasard.randf()))
	var noeud := MultiMeshInstance3D.new()
	noeud.multimesh = semis
	return noeud


# Une plume debout, haute de 1, creusée et un peu courbée ; les deux faces.
static func _plume() -> ArrayMesh:
	var larges := [0.02, 0.075, 0.105, 0.11, 0.095, 0.06, 0.0]
	var outil := SurfaceTool.new()
	outil.begin(Mesh.PRIMITIVE_TRIANGLES)
	outil.set_custom_format(0, SurfaceTool.CUSTOM_RGBA_FLOAT)
	outil.set_smooth_group(-1)
	for i in larges.size() - 1:
		for cote: float in [-1.0, 1.0]:
			var coins := []
			for j: int in [i, i + 1]:
				var y := j / float(larges.size() - 1)
				var creux := 0.16 * y * y
				coins.append([Vector3(0.0, y, creux), Vector2(0.0, y)])
				coins.append([Vector3(larges[j] * cote, y - 0.03, creux + larges[j] * 0.35), Vector2(cote, y)])
			for ordre: Array in [[0, 1, 2], [1, 3, 2], [2, 1, 0], [2, 3, 1]]:
				for k: int in ordre:
					outil.set_custom(0, Color(0.0, coins[k][0].y, 0.0, 0.5))
					outil.set_uv(coins[k][1])
					outil.add_vertex(coins[k][0])
	outil.generate_normals()
	return outil.commit()
