extends Node3D
## =============================================================================
## marqueur_cible.gd — Sous l'ennemi choisi : une couronne en relief, dans sa matière
## =============================================================================
## Terre fendue et éclats d'os sous un squelette, cendre claire sous la créature de feu…
## Une ligne par famille d'ennemi dans bdd/data/marqueur_cible.json ; sinon, de la pierre.
## Posée au sol, elle suit la pente et s'interrompt au-dessus du vide. Un ennemi qui vole, ou
## qui n'a que de l'eau profonde ou le vide sous lui, la porte au-dessus de la tête : on voit
## toujours qui est choisi, et elle ne lui coupe jamais le corps.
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
const RELIEF_M := 1.2   # plus haut : un mur ; plus bas : un vide. Un géant en couvre davantage
const VIDE := -1000.0   # comme dans marqueur.gdshaderinc : pas de sol à cet endroit
const HESITE_M := 0.4   # entre voler et se poser, pour ne pas changer d'avis à chaque battement
const EAU := preload("res://scripts/place_de_combat.gd").NIVEAU_EAU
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
var _vole := false      # elle est au-dessus de sa tête
var _ampleur := 1.0
var _corps := 0.0       # son épaisseur
var _os: Skeleton3D     # pour savoir où est sa tête
var _tete := 0.0        # de combien elle dépasse son origine, lissé


static func reglages() -> Dictionary:
	if _reglages.is_empty():
		_reglages = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN))
	return _reglages


## Le nom de la matière de cet ennemi, d'après sa famille.
static func matiere_de(cible: Node) -> String:
	return reglages()["familles"].get(_famille(cible), "neutre")


static func _famille(cible: Node) -> String:
	var fiche: Variant = cible.get("donnees")
	return str(fiche.get("famille", "")) if fiche is Dictionary else ""


# Un corps plus long que large cacherait la couronne sous son ventre.
static func _elargit(cible: Node) -> float:
	return reglages()["elargit"].get(_famille(cible), 1.0)


func _init() -> void:
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF  # placé à chaque image
	visible = false


## [param ampleur] : 1 pour un ennemi ordinaire, plus pour un gros corps.
func suivre(cible: Node3D, ampleur: float) -> void:
	var pieds := cible.get_global_transform_interpolated().origin
	var nouveau := cible.get_instance_id() != _qui
	if nouveau:
		_corps = float(cible.get("rayon_corps")) if cible.get("rayon_corps") != null else 0.0
		_os = _squelette_de(cible)
	var sol := _sol_sous(cible, pieds)
	var vole := is_nan(sol)
	var voulu := _au_dessus(cible, pieds, nouveau) if vole else Vector3(pieds.x, sol, pieds.z)
	var rayon: float = clampf(_corps * 0.34, 0.4, 1.1) if vole else reglages()["rayon_m"] * ampleur * _elargit(cible)
	_but = voulu
	if nouveau or vole != _vole or not is_equal_approx(rayon, _rayon):
		if nouveau or vole != _vole:  # dans le fichier de partie, pas à chaque image
			get_node("/root/Debug").noter("cible", "couronne : %s, %.2f m de rayon, %s" % [
				matiere_de(cible), rayon, "au-dessus de sa tête" if vole else "au sol"])
		_qui = cible.get_instance_id()
		_vole = vole
		_rayon = rayon
		_ampleur = 1.0 if vole else pow(ampleur, GROSSIT)
		_ne = 0.0
		_bouge = 0.0
		global_position = _but
		_habiller(matiere_de(cible), _ampleur)
		_donner("en_l_air", 1.0 if vole else 0.0)
		_relever()


# La hauteur du sol où la poser ; NAN s'il vole, ou s'il n'y a que le vide ou l'eau profonde.
func _sol_sous(cible: Node3D, pieds: Vector3) -> float:
	var limite := maxf(RELIEF_M, _corps * 0.6) + (-HESITE_M if _vole and cible.get_instance_id() == _qui else HESITE_M)
	var touche := EffetsDanger._rayon(self, pieds + Vector3.UP * RELIEF_M, pieds + Vector3.DOWN * limite)
	if touche.is_empty():
		return NAN
	var sol: float = touche["position"].y
	if _dans_le_lac(cible) and sol < EAU:
		return EAU if EAU - sol < RELIEF_M else NAN  # les blocs percent une eau basse
	return sol


# Les combats du ciel sont loin au-dessus de la carte : là-bas, pas de lac.
func _dans_le_lac(cible: Node) -> bool:
	return not cible.is_in_group("hors_carte")


# Juste au-dessus de sa tête, et plus haut de loin, où la couronne est plus grande.
func _au_dessus(cible: Node3D, pieds: Vector3, tout_de_suite: bool) -> Vector3:
	var haut: Variant = cible.get("hauteur_visee")
	var tete := float(haut) if haut != null else 1.9
	if is_instance_valid(_os) and _os.is_inside_tree():
		var monde := _os.get_global_transform_interpolated()
		for i in _os.get_bone_count():
			var point: Vector3 = monde * _os.get_bone_global_pose(i).origin
			# Le cou et la tête, pas le bout des ailes.
			if Vector2(point.x - pieds.x, point.z - pieds.z).length() < maxf(_corps, 0.6) * 1.1:
				tete = maxf(tete, point.y - pieds.y)
	_tete = tete if tout_de_suite or not _vole else lerpf(_tete, tete, 0.08)
	return pieds + Vector3.UP * (_tete + 0.45 + 0.3 * _grossit_de_loin())


# De 1, de près, à 3 : au-dessus de la tête, elle garde à peu près sa taille à l'écran.
func _grossit_de_loin() -> float:
	var camera := get_viewport().get_camera_3d()
	return clampf(camera.global_position.distance_to(global_position) / 13.0, 1.0, 3.0) if camera != null else 1.0


# Le squelette de ce qu'on voit : sur lui, sur son apparence, ou à côté de sa cible.
func _squelette_de(cible: Node3D) -> Skeleton3D:
	var meilleur: Skeleton3D = null
	for ou: Variant in [cible.get("apparence"), cible, cible.get_parent()]:
		if not is_instance_valid(ou) or not ou is Node3D:  # son corps a pu disparaître avant elle
			continue
		for os: Skeleton3D in ou.find_children("*", "Skeleton3D", true, false):
			if meilleur == null or os.global_position.distance_to(cible.global_position) < meilleur.global_position.distance_to(cible.global_position):
				meilleur = os
		if meilleur != null:
			break
	if meilleur != null and meilleur.global_position.distance_to(cible.global_position) > maxf(_corps, 1.0) * 3.0:
		return null  # celui d'un autre
	return meilleur


## Dessinée une fois d'avance, là où personne ne la voit : le premier ennemi choisi ne fait pas
## de saccade. L'os a les trois dessins qui servent à toutes les matières.
func preparer(ou: Vector3) -> void:
	visible = true
	_vole = false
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
	if _vole:
		var grand := _grossit_de_loin()
		_donner("rayon", _rayon * grand)
		_donner("taille", grand)
	elif global_position.distance_to(_releve) > BOUGE_M:
		_relever()


# Le sol sous la couronne, vu de ses pieds. Sous un géant, une pente monte plus haut.
func _relever() -> void:
	_releve = global_position
	var hauteurs := PackedFloat32Array()
	var relief := maxf(RELIEF_M, _rayon * 0.7)
	for i in POINTS:
		var ici := global_position + Vector3.RIGHT.rotated(Vector3.UP, -i * TAU / POINTS) * _rayon
		if _vole:
			hauteurs.append(0.0)
			continue
		var touche := EffetsDanger._rayon(self, ici + Vector3.UP * relief, ici + Vector3.DOWN * relief)
		if touche.is_empty():
			hauteurs.append(VIDE)
		else:  # au bord de l'eau, elle reste à la surface où sont ses pieds
			hauteurs.append(maxf(touche["position"].y, EAU if is_equal_approx(_but.y, EAU) else -INF) - global_position.y)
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
	peau.set_shader_parameter("clarte", reglages()["clarte"])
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
