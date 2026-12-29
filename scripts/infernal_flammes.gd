extends MultiMeshInstance3D
## =============================================================================
## infernal_flammes.gd — Les flammes qui sortent de ses fentes
## =============================================================================
## Créé par infernal_feu.gd quand sa fiche a une clé « feu.flammes ». Chaque flamme est
## plantée dans une fente (flammes.json, calculé par outils/infernal_lave/points_de_feu.py)
## et suit l'os qui la porte. Elles se couchent derrière lui quand il marche, montent de ses
## poings quand il les lève, s'embrasent au moment du coup et meurent avec lui. De loin, il
## n'en reste que les plus grandes ; tout près de la caméra, elles s'effacent. Affichage seulement.

const IMAGES := preload("res://assets/effets/unity_labs/flamme_16x4.webp")
const FLAMME := preload("res://scripts/infernal_flammes.gdshader")
const LARGE := 0.62          # largeur d'une flamme, en part de sa hauteur
const VENT := 0.11           # penchée, par m/s
const VENT_MAX := 0.75
const POINGS_LEVES := 1.9    # ce que ses poings gagnent pendant l'annonce du coup
const FLAMBEE := 1.1         # ce que tout son corps gagne quand le coup tombe
const FLAMBEE_S := 0.9
const SORTIE := 1.5          # tant qu'il sort de terre
const MORT_S := 1.6

var visibles := 0            ## combien on en dessine en ce moment

var _infernal: Node3D
var _os: Skeleton3D
var _reglages: Dictionary
var _points: Array[Dictionary] = []
var _porteurs: PackedInt32Array = []  # les os qui portent au moins une flamme
var _poses := {}             # os -> où il est, à cette image
var _vent := Vector3.ZERO
var _avant := Vector3.ZERO
var _poings := 0.0           # 0 : baissés ; 1 : le coup part
var _annonce_s := 0.0
var _flambee := 0.0
var _vie := 1.0


func preparer(infernal: Node3D, reglages: Dictionary, couleurs: Array) -> void:
	_infernal = infernal
	_reglages = reglages
	_os = infernal.modele_racine.find_children("*", "Skeleton3D", true, false)[0]
	for point: Dictionary in JSON.parse_string(FileAccess.get_file_as_string(reglages["points"])):
		var os := _os.find_bone(point["os"])
		if os < 0:
			continue
		if not os in _porteurs:
			_porteurs.append(os)
		var place := Vector3(point["place"][0], point["place"][1], point["place"][2])
		_points.append({"os": os, "place": place, "taille": float(point["taille"]),
			"poing": str(point["os"]).begins_with("hand"), "depart": fposmod(_points.size() * 0.618, 1.0)})
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF  # posées à chaque image, sur son corps déjà lissé
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb = AABB(Vector3(-6.0, -2.0, -6.0), Vector3(12.0, 11.0, 12.0))
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = QuadMesh.new()
	multimesh.instance_count = mini(_points.size(), int(reglages["nombre"]))
	material_override = _matiere(FLAMME, {"images": IMAGES, "bord": _teinte(couleurs[0]), "milieu": _teinte(couleurs[1]), "coeur": _teinte(couleurs[2])})
	_avant = infernal.global_position
	infernal.coup_annonce.connect(func(zone: Dictionary) -> void: _annonce_s = zone["duree"])
	infernal.coup_fini.connect(_coup_fini)
	infernal.mort.connect(func() -> void: create_tween().tween_property(self, "_vie", 0.0, MORT_S))
	_process(0.0)


static func _matiere(nuanceur: Shader, valeurs: Dictionary) -> ShaderMaterial:
	var matiere := ShaderMaterial.new()
	matiere.shader = nuanceur
	for nom: String in valeurs:
		matiere.set_shader_parameter(nom, valeurs[nom])
	return matiere


static func _teinte(c: Array) -> Vector3:
	return Vector3(c[0], c[1], c[2])


func _coup_fini(porte: bool) -> void:
	_annonce_s = 0.0
	_poings = 0.0
	if porte:
		_flambee = 1.0


func _process(delta: float) -> void:
	global_position = _infernal.get_global_transform_interpolated().origin
	var camera := get_viewport().get_camera_3d()
	var loin := camera.global_position.distance_to(global_position) if camera != null else 0.0
	var part := clampf(inverse_lerp(_reglages["loin_m"], _reglages["pres_m"], loin), 0.0, 1.0)
	visibles = ceili(multimesh.instance_count * lerpf(_reglages["part_de_loin"], 1.0, part))
	visible = _vie > 0.01 and _infernal.is_visible_in_tree()
	multimesh.visible_instance_count = visibles
	_vieillir(delta)
	if visible:
		_planter()


func _vieillir(delta: float) -> void:
	if delta <= 0.0:
		return
	var allure := (global_position - _avant) / delta
	_avant = global_position
	_vent = _vent.lerp((-allure * VENT).limit_length(VENT_MAX), minf(delta * 5.0, 1.0))
	_flambee = move_toward(_flambee, 0.0, delta / FLAMBEE_S)
	if _annonce_s > 0.0:
		_poings = move_toward(_poings, 1.0, delta / _annonce_s)


func _planter() -> void:
	var corps := _os.get_global_transform_interpolated()
	for os in _porteurs:
		_poses[os] = corps * _os.get_bone_global_pose(os)
	for i in visibles:
		multimesh.set_instance_transform(i, pose(i))
		multimesh.set_instance_custom_data(i, Color(_points[i]["depart"], minf(vigueur(i), 2.0) * 0.5 + 0.35, _vent.x, _vent.z))


## Où est la flamme [param i], par rapport à ses pieds, et sa taille. Sans écran, le
## moteur ne garde pas ce qu'on donne au multimesh : c'est ici que les tests regardent.
func pose(i: int) -> Transform3D:
	var point := _points[i]
	var haut: float = _reglages["hauteur_m"] * lerpf(0.35, 1.0, point["taille"]) * vigueur(i)
	return Transform3D(Basis.from_scale(Vector3(haut * LARGE, haut, haut * LARGE)),
			_poses[point["os"]] * point["place"] - global_position)


## 1 : au calme ; 0 : éteinte.
func vigueur(i: int) -> float:
	var corps := _vie * (1.0 + FLAMBEE * _flambee) * (1.0 if _infernal.est_sorti() else SORTIE)
	return corps * (1.0 + POINGS_LEVES * _poings if _points[i]["poing"] else 1.0)
