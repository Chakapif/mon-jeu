extends Node3D
## =============================================================================
## cercle.gd — La vague de roche qui se referme sur le héros : on la saute
## =============================================================================
## Le sol tremble et se soulève devant elle ; les dalles se dressent, basculent les unes
## contre les autres et se brisent. Très haute au loin, elle s'écrase en se refermant : aux
## pieds du héros, sa crête et son fil de braise sont à la hauteur exacte à sauter. Elle
## s'abaisse partout où elle couperait la vue du héros, ou de « garder_visible ».
## Les dalles appartiennent au sol : si le héros court, c'est la vague qui se déplace, pas
## elles. Purement visuel : l'attaque donne le rayon, la hauteur à sauter et l'épaisseur.
##
##     effet.garder_visible = boss   # facultatif
##     effet.annoncer(rayon, hauteur, epaisseur)
##     effet.suivre(centre, rayon)   # à chaque image
##     effet.frapper()               # elle s'est refermée ; l'effet s'efface ensuite tout seul
##     effet.annuler()               # ou bien l'attaque est coupée

const EffetZone := preload("res://scripts/effets_zone/effet_zone.gd")
const Roche := preload("res://scripts/effets_zone/roche.gd")
const VAGUE := preload("res://scripts/effets_zone/vague.gdshader")
const LUEUR := preload("res://scripts/effets_zone/vague_lueur.gdshader")
const ECLATS := preload("res://scripts/effets_zone/vague_eclats.gdshader")
const POUSSIERE := preload("res://scripts/effets_zone/vague_poussiere.gdshader")
const PARUTION_S := 0.25
const DEBORDE_M := 4.0  # derrière la crête, des dalles retombent encore
const POITRINE_M := 1.2

var garder_visible: Node3D

var _matieres: Array[ShaderMaterial] = []
var _fiche := {}
var _lampe: OmniLight3D
var _rayon := 0.0
var _rayon_max := 1.0
var _age := 0.0
var _depuis_le_coup := -1.0
var _camera: Camera3D  # celle qui tremble : elle est remise droite à la fin
static var _rubans: ArrayMesh


func _init() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	top_level = true


func _exit_tree() -> void:
	_secouer(0.0)


func annoncer(rayon: float, hauteur: float, epaisseur: float) -> void:
	_fiche = EffetZone._lire("cercle")
	_rayon_max = rayon
	var pas := float(_fiche["pas_m"])
	var cases: Array[Vector2] = []
	var cote := 2 * ceili((rayon + DEBORDE_M) / pas) + 1
	for x in cote:
		for z in cote:
			cases.append(Vector2(x, z))
	var peinture := _peinture(VAGUE, hauteur, epaisseur)
	peinture.set_shader_parameter("cote", float(cote))
	for forme in Roche.FORMES:
		var siennes := cases.filter(func(c: Vector2) -> bool: return posmod(hash(c), Roche.FORMES) == forme)
		_semer(Roche.dalle(forme), siennes.map(func(c: Vector2) -> Color: return Color(c.x, c.y, 0.0, 0.0)), peinture)
	var lueur := MeshInstance3D.new()
	lueur.mesh = _deux_rubans()
	lueur.material_override = _peinture(LUEUR, hauteur, epaisseur)
	_poser(lueur)
	for sorte: Array in [[Roche.bloc(1), ECLATS, "eclats"], [EffetZone.carre_nu(), POUSSIERE, "bouffees"]]:
		var tirages := []
		for i in int(_fiche[sorte[2]]):
			tirages.append(Color((i + randf()) / float(_fiche[sorte[2]]), randf(), randf(), fposmod(i * 0.618034, 1.0)))
		_semer(sorte[0], tirages, _peinture(sorte[1], hauteur, epaisseur))
	_lampe = OmniLight3D.new()
	_lampe.light_color = Color(_fiche["magie"])
	_lampe.omni_range = rayon * 0.8
	_lampe.light_energy = 0.0
	_lampe.position.y = hauteur * 1.5
	add_child(_lampe)
	suivre(global_position, rayon)


func suivre(centre: Vector3, rayon: float) -> void:
	global_position = centre
	_rayon = rayon
	var ici := global_basis.inverse() * centre  # les dalles sont rangées dans le sol, pas autour du héros
	for matiere in _matieres:
		matiere.set_shader_parameter("rayon", rayon)
		matiere.set_shader_parameter("centre", Vector2(ici.x, ici.z))
		matiere.set_shader_parameter("force", clampf(_age / PARUTION_S, 0.0, 1.0))
		if is_instance_valid(garder_visible):
			matiere.set_shader_parameter("boss", garder_visible.global_position + Vector3.UP * POITRINE_M)
	var pres := 1.0 - clampf(rayon / _rayon_max, 0.0, 1.0)
	_lampe.light_energy = float(_fiche["lampe"]) * pres * pres
	_secouer(float(_fiche["secousse_m"]) * lerpf(0.25, 1.0, pres))


## Les dalles claquent au milieu, éclatent, et tout retombe.
func frapper() -> void:
	suivre(global_position, 0.0)
	_depuis_le_coup = 0.0


func annuler() -> void:
	queue_free()


func _process(delta: float) -> void:
	_age += delta
	if _depuis_le_coup < 0.0:
		return
	_depuis_le_coup += delta
	var reste := float(_fiche["reste_s"])
	for matiere in _matieres:
		matiere.set_shader_parameter("age", _depuis_le_coup)
	_lampe.light_energy = 2.0 * float(_fiche["lampe"]) * (1.0 - smoothstep(0.0, reste * 0.6, _depuis_le_coup))
	_secouer(2.5 * float(_fiche["secousse_m"]) * exp(-6.0 * _depuis_le_coup))
	if _depuis_le_coup > reste:
		queue_free()


# La caméra du joueur tremble avec le sol, sans changer de place ni de regard.
func _secouer(metres: float) -> void:
	if not is_instance_valid(_camera):
		_camera = get_viewport().get_camera_3d() if metres > 0.0 and is_inside_tree() else null
	if _camera != null:
		_camera.h_offset = metres * (sin(_age * 61.0) + 0.6 * sin(_age * 97.0 + 1.0)) * 0.6
		_camera.v_offset = metres * (sin(_age * 73.0 + 2.0) + 0.6 * sin(_age * 113.0)) * 0.6


func _peinture(shader: Shader, hauteur: float, epaisseur: float) -> ShaderMaterial:
	var peinture := ShaderMaterial.new()
	peinture.shader = shader
	var reglages := {"hauteur": hauteur, "epaisseur": epaisseur, "rayon_max": _rayon_max, "au_loin_m": _fiche["au_loin_m"], "bruit": EffetZone.BRUIT,
		"planche": EffetZone.FUMEE, "pas": _fiche["pas_m"], "reste_s": _fiche["reste_s"], "magie": Color(_fiche["magie"]),
		"roche": Color(_fiche["roche"]), "dessus": Color(_fiche["dessus"]), "poudre": Color(_fiche["poudre"]), "lisere": EffetZone.couleur_du_geste("esquiver"), "lisere_vif": EffetZone.couleur_du_geste("esquiver", "vif")}
	for nom: String in reglages:
		peinture.set_shader_parameter(nom, reglages[nom])
	_matieres.append(peinture)
	return peinture


# Une instance par tirage ; leur place, c'est le shader qui la trouve.
func _semer(forme: Mesh, tirages: Array, peinture: ShaderMaterial) -> void:
	var semis := MultiMesh.new()
	semis.transform_format = MultiMesh.TRANSFORM_3D
	semis.use_custom_data = true
	semis.mesh = forme
	semis.instance_count = tirages.size()
	for i in tirages.size():
		semis.set_instance_transform(i, Transform3D.IDENTITY)
		semis.set_instance_custom_data(i, tirages[i])
	var noeud := MultiMeshInstance3D.new()
	noeud.multimesh = semis
	noeud.material_override = peinture
	_poser(noeud)


func _poser(noeud: GeometryInstance3D) -> void:
	noeud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	noeud.custom_aabb = AABB(Vector3.ZERO, Vector3.ZERO).grow(_rayon_max + DEBORDE_M + 3.0)
	add_child(noeud)


# Deux rubans fermés : l'un debout, l'autre à plat. Le shader les met à la bonne taille.
static func _deux_rubans() -> ArrayMesh:
	if _rubans != null:
		return _rubans
	var outil := SurfaceTool.new()
	outil.begin(Mesh.PRIMITIVE_TRIANGLES)
	for au_sol in [0.0, 1.0]:
		for i in 96:
			for coin: Vector2 in [Vector2(0, 0), Vector2(0, 1), Vector2(1, 0), Vector2(1, 0), Vector2(0, 1), Vector2(1, 1)]:
				outil.set_uv(Vector2((i + coin.x) / 96.0, coin.y))
				outil.set_uv2(Vector2(au_sol, 0.0))
				outil.add_vertex(Vector3.ZERO)
	_rubans = outil.commit()
	return _rubans
