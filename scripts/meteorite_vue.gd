extends Node3D
## =============================================================================
## meteorite_vue.gd — Ce qu'on voit d'une météorite (enfant de meteorite.gd)
## =============================================================================
## Zone rouge au sol et rocher en feu qui arrive de loin, avec sa traînée ; au
## choc, une gerbe de terre, puis un cratère qui fume, refroidit et s'efface.
## Affichage seulement : ni dégâts, ni collision. Les effets sont des scènes
## (scenes/effets/meteorite_*.tscn), faites pour un rayon de RAYON_DES_SCENES.

const Effets := preload("res://scripts/effets_danger.gd")
const CHUTE := preload("res://scenes/effets/meteorite_chute.tscn")
const CHOC := preload("res://scenes/effets/meteorite_choc.tscn")
const FUMEE := preload("res://scenes/effets/meteorite_fumee.tscn")
const CRATERE := preload("res://scripts/cratere.gdshader")
const FISSURES := preload("res://scripts/boss_final/commun/fissures.gdshader")
const ROCHE := preload("res://assets/matieres/roche.webp")

const RAYON_DES_SCENES := 4.0
const ROUGE := Color(1.0, 0.04, 0.02, 0.5)
const RECHERCHE_SOL := 7.0
const LOIN := 95.0      # d'où elle arrive, à plat et en hauteur
const HAUT := 110.0
const TRAINEE := 2.6    # secondes : la fumée reste en l'air après le choc
const FONDU := 0.25     # dernière part de la vie du cratère, où il s'efface
## Profil du cratère : part du rayon -> hauteur du sol, pour un rayon de 4 m. On ne
## creuse pas le terrain : c'est le bourrelet autour qui fait le trou.
const PROFIL := [[0.0, 0.05], [0.3, 0.05], [0.55, 0.1], [0.72, 0.28], [0.85, 0.42], [1.0, 0.26], [1.2, 0.03]]
const TRANCHES := 28

static var _rocher: ArrayMesh

var _chute: Node3D
var _depart: Vector3
var _marques: Array[Node3D] = []
var _sol_brule: ShaderMaterial
var _pierres: MultiMeshInstance3D
var _fumee: CPUParticles3D

@onready var _meteorite: Node3D = get_parent()
## Rouge : un danger pour le héros. Celles qu'il lance ont leur teinte (meteore_du_heros.gd).
@onready var _teinte: Color = _meteorite.teinte if "teinte" in _meteorite else ROUGE
@onready var _rayon := float(_meteorite.reglages["rayon_m"])


func _ready() -> void:
	_meteorite.tombee.connect(_sur_choc.unbind(1))
	_marques.append(Effets.disque(self, _rayon, _teinte, RECHERCHE_SOL))
	var bord := PackedVector3Array()
	for i in TRANCHES:
		bord.append(global_position + _autour(i) * _rayon)
	_marques.append(Effets.lisere(self, bord, 0.6, _teinte, RECHERCHE_SOL))
	_depart = _place_de_depart()
	_chute = CHUTE.instantiate()
	_chute.top_level = true
	_chute.position = _depart
	_chute.scale = Vector3.ONE * _rayon / RAYON_DES_SCENES
	_chute.add_child(_creer_rocher(1.5))
	add_child(_chute)


func _physics_process(_delta: float) -> void:
	if _meteorite.etape == _meteorite.Etape.ANNONCE:
		var part: float = _meteorite.temps / float(_meteorite.reglages["annonce_s"])
		_chute.global_position = _depart.lerp(global_position, pow(clampf(part, 0.0, 1.0), 1.3))
		_chute.get_node("Rocher").rotate(Vector3(0.6, 0.0, 0.8), 0.12)
		return
	var reste: float = 1.0 - _meteorite.temps / float(_meteorite.reglages["cratere_s"])
	var presence := clampf(reste / FONDU, 0.0, 1.0)
	_sol_brule.set_shader_parameter("chaleur", clampf(reste, 0.0, 1.0) ** 1.5)
	_sol_brule.set_shader_parameter("presence", presence)
	_pierres.visible = presence > 0.0
	_pierres.position.y = (presence - 1.0) * 0.6  # elles s'enfoncent
	_fumee.emitting = reste > FONDU


# « loin_m » et « haut_m » : pour une chute qui doit se voir de plus loin (pluie_d_etoiles.gd).
func _place_de_depart() -> Vector3:
	return global_position + _d_ou_elle_vient() * float(_meteorite.reglages.get("loin_m", LOIN)) \
			+ Vector3.UP * float(_meteorite.reglages.get("haut_m", HAUT))


# Elle tombe vers le joueur le plus proche : il la voit donc arriver de face.
func _d_ou_elle_vient() -> Vector3:
	var proche: Node3D = null
	for joueur: Node3D in get_tree().get_nodes_in_group("joueur"):
		if proche == null or joueur.global_position.distance_to(global_position) \
				< proche.global_position.distance_to(global_position):
			proche = joueur
	var sens := Vector3.FORWARD
	if proche != null:
		var ecart := global_position - proche.global_position
		ecart.y = 0.0
		if ecart.length() > 1.0:
			sens = ecart.normalized()
		elif "cap" in proche:
			sens = Vector3(sin(proche.cap), 0.0, cos(proche.cap))
	return sens.rotated(Vector3.UP, randf_range(-0.5, 0.5))


func _sur_choc() -> void:
	for marque in _marques:
		marque.queue_free()
	_marques.clear()
	# La traînée finit de se dissiper toute seule.
	_chute.global_position = global_position
	_chute.get_node("Rocher").visible = false
	_chute.get_node("Lumiere").visible = false
	for traine: CPUParticles3D in [_chute.get_node("Feu"), _chute.get_node("Fumee")]:
		traine.emitting = false
	_chute.create_tween().tween_callback(_chute.queue_free).set_delay(TRAINEE)
	var echelle := Vector3.ONE * _rayon / RAYON_DES_SCENES
	var choc: Node3D = CHOC.instantiate()
	choc.scale = echelle
	choc.get_node("Pierres").mesh = _mesh_rocher()
	choc.get_node("Pierres").material_override = _matiere_roche(0.35)
	add_child(choc)
	for gerbe in choc.find_children("*", "CPUParticles3D"):
		gerbe.emitting = true
	var eclair: OmniLight3D = choc.get_node("Eclair")
	eclair.create_tween().tween_property(eclair, "light_energy", 0.0, 1.0)
	_creer_cratere()
	_fumee = FUMEE.instantiate()
	_fumee.scale = echelle
	add_child(_fumee)


func _creer_cratere() -> void:
	var outil := SurfaceTool.new()
	outil.begin(Mesh.PRIMITIVE_TRIANGLES)
	var points: Array[PackedVector3Array] = []
	for cran in PROFIL:
		var anneau := PackedVector3Array()
		for i in TRANCHES:
			var bosse: float = cran[1] * _rayon / RAYON_DES_SCENES * (0.75 + 0.5 * absf(sin(i * 2.7)))
			anneau.append(_au_sol(_autour(i) * _rayon * float(cran[0])) + Vector3.UP * bosse)
		points.append(anneau)
	var large: float = PROFIL[-1][0] * _rayon * 2.0
	for a in PROFIL.size() - 1:
		for i in TRANCHES:
			var j := (i + 1) % TRANCHES
			for sommet: Vector3 in [points[a][i], points[a + 1][j], points[a + 1][i],
					points[a][i], points[a][j], points[a + 1][j]]:
				outil.set_uv(Vector2(sommet.x, sommet.z) / large + Vector2(0.5, 0.5))
				outil.add_vertex(sommet)
	outil.index()
	outil.generate_normals()
	outil.generate_tangents()
	_sol_brule = ShaderMaterial.new()
	_sol_brule.shader = CRATERE
	_sol_brule.set_shader_parameter("roche", ROCHE)
	var sol := MeshInstance3D.new()
	sol.name = "Cratere"
	sol.mesh = outil.commit()
	sol.material_override = _sol_brule
	sol.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(sol)
	_poser_les_pierres(points[4])


# Des éclats du rocher sur le bourrelet, en un seul dessin (MultiMesh).
func _poser_les_pierres(bourrelet: PackedVector3Array) -> void:
	var pierres := MultiMesh.new()
	pierres.transform_format = MultiMesh.TRANSFORM_3D
	pierres.mesh = _mesh_rocher()
	pierres.instance_count = 11
	for i in pierres.instance_count:
		var place := bourrelet[(i * 5 + randi() % 3) % TRANCHES] * randf_range(0.92, 1.12)
		var base := Basis.from_euler(Vector3(randf(), randf(), randf()) * TAU)
		pierres.set_instance_transform(i, Transform3D(
				base.scaled(Vector3.ONE * randf_range(0.14, 0.42) * _rayon / RAYON_DES_SCENES), place))
	_pierres = MultiMeshInstance3D.new()
	_pierres.name = "Pierres"
	_pierres.multimesh = pierres
	_pierres.material_override = _matiere_roche(0.35)
	add_child(_pierres)


func _creer_rocher(taille: float) -> MeshInstance3D:
	var rocher := MeshInstance3D.new()
	rocher.name = "Rocher"
	rocher.mesh = _mesh_rocher()
	rocher.scale = Vector3.ONE * taille
	rocher.material_override = _matiere_roche(0.5)
	var fissures := ShaderMaterial.new()
	fissures.shader = FISSURES
	fissures.set_shader_parameter("avance", 1.0)
	fissures.set_shader_parameter("densite", 1.6)
	fissures.set_shader_parameter("couleur", Color(1.0, 0.45, 0.1))
	rocher.material_overlay = fissures
	return rocher


static func _matiere_roche(clarte: float) -> StandardMaterial3D:
	var matiere := StandardMaterial3D.new()
	matiere.albedo_texture = ROCHE
	matiere.albedo_color = Color(clarte, clarte * 0.92, clarte * 0.88)
	matiere.uv1_triplanar = true
	matiere.uv1_scale = Vector3.ONE * 0.5
	matiere.roughness = 1.0
	return matiere


# Un rocher de 1 m de rayon : une sphère cabossée, à facettes. Partagé par toutes.
static func _mesh_rocher() -> ArrayMesh:
	if _rocher != null:
		return _rocher
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = 14
	sphere.rings = 7
	var bosses := FastNoiseLite.new()
	bosses.seed = 4
	bosses.frequency = 0.9
	var outil := SurfaceTool.new()
	outil.create_from(sphere, 0)
	outil.deindex()
	var brut := outil.commit_to_arrays()
	outil.clear()
	outil.begin(Mesh.PRIMITIVE_TRIANGLES)
	outil.set_smooth_group(-1)
	for point: Vector3 in brut[Mesh.ARRAY_VERTEX]:
		outil.add_vertex(point * (1.0 + 0.45 * bosses.get_noise_3dv(point)))
	outil.generate_normals()
	_rocher = outil.commit()
	return _rocher


func _autour(i: int) -> Vector3:
	return Vector3.FORWARD.rotated(Vector3.UP, i * TAU / TRANCHES)


# Le sol sous un point donné par rapport au centre, lui aussi par rapport au centre.
func _au_sol(ecart: Vector3) -> Vector3:
	var exclus: Array[RID] = []
	for joueur: CollisionObject3D in get_tree().get_nodes_in_group("joueur"):
		exclus.append(joueur.get_rid())
	var ici := global_position + ecart
	var sol := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(
			ici + Vector3.UP * 3.0, ici + Vector3.DOWN * 5.0, 1, exclus))
	return ecart if sol.is_empty() else sol["position"] - global_position
