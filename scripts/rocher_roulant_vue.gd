extends Node3D
## =============================================================================
## rocher_roulant_vue.gd — Ce qu'on voit d'un rocher qui roule (enfant de
## rocher_roulant.gd)
## =============================================================================
## La pierre elle-même, la terre qu'elle soulève, le sillon qu'elle laisse dans le sol,
## les éclats et la secousse de l'écran à chaque choc. Affichage seulement : rien ne
## blesse et rien n'arrête personne ici.

const POUSSIERE := preload("res://scenes/effets/rocher_poussiere.tscn")
const Poussiere := preload("res://scripts/poussiere_de_pierre.gd")
const CHOC := preload("res://scenes/effets/choc_de_terre.tscn")
## Les rochers qui roulent ; un modèle remplacé (data/remplacements.json) prend sa propre peau.
const PIERRES := [
	"res://assets/nature/bloc_a.glb",
	"res://assets/nature/bloc_b.glb",
	"res://assets/nature/bloc_c.glb",
]
const PEAU := preload("res://assets/nature/rocher.webp")
const PEAU_RELIEF := preload("res://assets/nature/rocher_relief.webp")
const PEAU_REMPLACEE := ["res://assets/nature/namaqua/namaqua.webp", "res://assets/nature/namaqua/namaqua_relief.webp"]
const Remplacements := preload("res://scripts/remplacements.gd")
const TERRE := preload("res://assets/matieres/terre.webp")
const TERRE_RELIEF := preload("res://assets/matieres/terre_relief.webp")
const Calques := preload("res://scripts/calques.gd")

const PAS_DU_SILLON := 0.6   # m entre deux points
const POINTS_MAX := 160
## Coupe du sillon, du bord gauche au bord droit : part de la largeur, hauteur (m), opacité.
## La terre rejetée fait un bourrelet de chaque côté.
const COUPE := [[-1.0, 0.03, 0.0], [-0.72, 0.17, 0.9], [-0.3, 0.05, 1.0], [0.3, 0.05, 1.0], [0.72, 0.17, 0.9], [1.0, 0.03, 0.0]]
const PORTEE_SECOUSSE := 30.0

static var _peau: StandardMaterial3D
static var _peau_remplacee: StandardMaterial3D
static var _terre: StandardMaterial3D

var _poussiere: Node3D
var _sillon: MeshInstance3D
var _points: Array[Dictionary] = []  # {centre, cote, normale, age, suite}
var _dernier := Vector3.INF
var _en_l_air := true
var _rafraichir := 0.0
var _silence := 0.0  # avant qu'un autre choc puisse s'entendre

@onready var _rocher: RigidBody3D = get_parent()


func _ready() -> void:
	top_level = true  # il suit le rocher sans rouler avec lui
	_rocher.add_child.call_deferred(_creer_la_pierre())
	_poussiere = POUSSIERE.instantiate()
	add_child(_poussiere)
	Poussiere.au_lieu_des_taches([_poussiere.get_node("Nuage")])
	_sillon = MeshInstance3D.new()
	_sillon.name = "Sillon"
	_sillon.top_level = true
	_sillon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_sillon)
	_rocher.parti.connect(_sur_choc.bind(6.0))
	_rocher.cogne.connect(_sur_choc)
	_rocher.ecrase.connect(func(_cible: Node3D) -> void: _sur_choc(5.0))


func _physics_process(delta: float) -> void:
	global_position = _rocher.global_position
	_silence -= delta
	var vite: float = _rocher.vitesse.length()
	var sol := _sol()
	var touche: bool = not sol.is_empty()
	for nuage: CPUParticles3D in _poussiere.get_children():
		nuage.emitting = _rocher.roule and touche and vite > 3.0
	# Au point de contact, juste derrière : c'est là qu'il laboure.
	_poussiere.position = Vector3.DOWN * _rocher.rayon() * 0.95 - _rocher.vitesse.normalized() * 0.4
	if _rocher.roule and touche and vite > 1.0:
		if _en_l_air or sol["position"].distance_to(_dernier) > PAS_DU_SILLON:
			_ajouter_un_point(sol)
	else:
		_en_l_air = true
	if _points.is_empty():
		return
	for point in _points:
		point["age"] += delta
	_rafraichir -= delta
	if _rafraichir <= 0.0:
		_dessiner_le_sillon()


# Le sol juste dessous, vide si le rocher est en l'air.
func _sol() -> Dictionary:
	if not _rocher.roule:
		return {}
	var requete := PhysicsRayQueryParameters3D.create(_rocher.global_position,
			_rocher.global_position + Vector3.DOWN * (_rocher.rayon() + 0.5), Calques.DECOR)
	for heros: CollisionObject3D in get_tree().get_nodes_in_group("joueur"):
		requete.exclude += [heros.get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(requete)


func _ajouter_un_point(sol: Dictionary) -> void:
	var sens: Vector3 = _rocher.vitesse.slide(sol["normal"]).normalized()
	_points.append({"centre": sol["position"], "cote": sens.cross(sol["normal"]).normalized(),
		"normale": sol["normal"], "age": 0.0, "suite": not _en_l_air})
	if _points.size() > POINTS_MAX:
		_points.pop_front()
	_dernier = sol["position"]
	_en_l_air = false
	_rafraichir = 0.0


func _dessiner_le_sillon() -> void:
	_rafraichir = 0.5
	var duree := float(_rocher.reglages["sillon_s"])
	while not _points.is_empty() and _points[0]["age"] >= duree:
		_points.pop_front()
	if _points.size() < 2:
		_sillon.mesh = null
		return
	var large: float = _rocher.rayon() * 0.62
	var outil := SurfaceTool.new()
	outil.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in _points.size():
		var point := _points[i]
		var bout: bool = i == 0 or i == _points.size() - 1 or not point["suite"] or not _points[i + 1]["suite"]
		var reste := clampf((duree - float(point["age"])) / (duree * 0.4), 0.0, 1.0) * (0.0 if bout else 1.0)
		for j in COUPE.size():
			var bosse: float = COUPE[j][1] * (0.7 + 0.6 * absf(sin(i * 2.3 + j * 1.7)))
			var ici: Vector3 = point["centre"] + point["cote"] * large * float(COUPE[j][0]) + point["normale"] * bosse
			outil.set_uv(Vector2(ici.x, ici.z) * 0.45)
			outil.set_color(Color(1.0, 1.0, 1.0, float(COUPE[j][2]) * reste))
			outil.add_vertex(ici)
	for i in _points.size() - 1:
		if not _points[i + 1]["suite"]:
			continue
		for j in COUPE.size() - 1:
			var a := i * COUPE.size() + j
			for sommet: int in [a, a + 1, a + COUPE.size(), a + 1, a + COUPE.size() + 1, a + COUPE.size()]:
				outil.add_index(sommet)
	outil.generate_normals()
	outil.generate_tangents()
	_sillon.mesh = outil.commit()
	_sillon.material_override = _matiere_terre()


func _sur_choc(force: float) -> void:
	_secouer(force)
	if _silence > 0.0:
		return
	_silence = 0.2
	get_node("/root/Sons").jouer("choc" if force >= 5.0 else "rocher_casse", _rocher.global_position)
	var choc: Node3D = CHOC.instantiate()
	choc.top_level = true
	choc.position = _rocher.global_position + Vector3.DOWN * _rocher.rayon() * 0.5
	Poussiere.au_lieu_des_taches([choc.get_node("Nuage")])
	var eclats: CPUParticles3D = choc.get_node("Eclats")
	eclats.mesh = _maille(0)
	eclats.material_override = _matiere_pierre()
	eclats.scale_amount_min *= 0.4  # la pierre entière fait trois mètres
	eclats.scale_amount_max *= 0.4
	add_child(choc)
	for gerbe: CPUParticles3D in choc.get_children():
		gerbe.emitting = true
	choc.create_tween().tween_callback(choc.queue_free).set_delay(2.5)


# L'écran tremble d'autant plus que le choc est fort et proche.
func _secouer(force: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var loin := camera.global_position.distance_to(_rocher.global_position)
	var ampleur := 0.028 * minf(force, 10.0) * clampf(1.0 - loin / PORTEE_SECOUSSE, 0.0, 1.0)
	if ampleur < 0.01:
		return
	var secousse := camera.create_tween()
	for i in 6:
		var reste := ampleur * (1.0 - i / 6.0) * (1.0 if i % 2 == 0 else -1.0)
		secousse.tween_property(camera, "v_offset", -reste, 0.035)
		secousse.parallel().tween_property(camera, "h_offset", reste * 0.5, 0.035)
	secousse.tween_property(camera, "v_offset", 0.0, 0.035)
	secousse.parallel().tween_property(camera, "h_offset", 0.0, 0.035)


# Une vraie pierre scannée, à peine arrondie pour bien rouler. Un peu plus grosse que la
# boule qui la porte : ses angles mordent dans la terre au lieu de flotter au-dessus.
func _creer_la_pierre() -> MeshInstance3D:
	var pierre := MeshInstance3D.new()
	pierre.name = "Pierre"
	pierre.mesh = _maille(_rocher.get_index())
	pierre.material_override = _matiere_pierre(Remplacements.remplace(PIERRES[_rocher.get_index() % PIERRES.size()]))
	var boite := pierre.mesh.get_aabb()
	var ronde: Vector3 = Vector3.ONE * _rocher.rayon() * 2.35 / boite.size
	var moyenne := (ronde.x + ronde.y + ronde.z) / 3.0
	pierre.scale = ronde.lerp(Vector3.ONE * moyenne, 0.35)
	pierre.position = -boite.get_center() * pierre.scale
	return pierre


static func _maille(numero: int) -> Mesh:
	var modele: Node = (load(Remplacements.chemin(PIERRES[numero % PIERRES.size()])) as PackedScene).instantiate()
	var maille: Mesh = (modele.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh
	modele.free()
	return maille


static func _matiere_pierre(remplacee := false) -> StandardMaterial3D:
	if _peau == null:
		_peau = StandardMaterial3D.new()
		_peau.albedo_texture = PEAU
		_peau.albedo_color = Color(1.25, 1.2, 1.15)  # la photo est sombre
		_peau.cull_mode = BaseMaterial3D.CULL_DISABLED  # le scan a des fentes : on y voit de la pierre, pas du vide
		_peau.normal_enabled = true
		_peau.normal_texture = PEAU_RELIEF
		_peau.roughness = 1.0
		_peau_remplacee = _peau.duplicate()
		_peau_remplacee.albedo_texture = load(PEAU_REMPLACEE[0])
		_peau_remplacee.normal_texture = load(PEAU_REMPLACEE[1])
		_peau_remplacee.albedo_color = Color.WHITE
	return _peau_remplacee if remplacee else _peau


static func _matiere_terre() -> StandardMaterial3D:
	if _terre == null:
		_terre = StandardMaterial3D.new()
		_terre.albedo_texture = TERRE
		_terre.albedo_color = Color(0.62, 0.56, 0.5)
		_terre.vertex_color_use_as_albedo = true
		_terre.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_terre.normal_enabled = true
		_terre.normal_texture = TERRE_RELIEF
		_terre.roughness = 1.0
		_terre.cull_mode = BaseMaterial3D.CULL_DISABLED
	return _terre
