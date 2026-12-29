extends Node3D
## Le coup de griffe de Cethiel : trois sillons s'ouvrent dans la terre, dans le sens de la
## patte, et la terre arrachée part avec. Aucune annonce : le coup n'en a pas, il montre
## seulement ce qui a touché.

const Nuees := preload("res://scripts/effets_dragons/nuees.gd")
const SILLONS := preload("res://scripts/effets_dragons/griffe.gdshader")
const CRANS := 14    # mailles dans la longueur d'un sillon
const TRAVERS := 8   # et dans sa largeur

var fiche := {}
var matiere := {}
var age := 0.0
var _vivants: Array[GeometryInstance3D] = []


func _init() -> void:
	top_level = true
	add_to_group("effets_dragons")


## [param depuis] : le dragon ; [param but] : le joueur touché ; [param main] : 1 ou -1.
func frapper(depuis: Vector3, but: Vector3, main: float) -> void:
	global_transform = Transform3D(Basis.IDENTITY, but)
	var hasard := RandomNumberGenerator.new()
	hasard.randomize()
	var devant := (but - depuis) * Vector3(1, 0, 1)
	devant = devant.normalized() if devant.length() > 0.1 else Vector3.FORWARD
	# De biais, vers lui : la patte tire la terre à elle.
	var sens := (devant.cross(Vector3.UP) * main * 0.8 - devant * 0.6).normalized()
	var travers := sens.cross(Vector3.UP)
	var long: float = fiche["long_m"]
	var outil := SurfaceTool.new()
	outil.begin(Mesh.PRIMITIVE_TRIANGLES)
	var terre := PackedFloat32Array()
	var poussiere := PackedFloat32Array()
	for k in 3:
		var milieu := travers * (k - 1) * float(fiche["ecart_m"])
		var file: float = long * [0.8, 1.0, 0.85][k]
		var rangs := []
		for i in CRANS + 1:
			var part := float(i) / CRANS
			var p := milieu + sens * (part - 0.5) * file + travers * sin(part * PI) * 0.25 * main
			p.y = _sol(p)
			rangs.append(p)
			if i % 2 == 0:
				Nuees.grain(terre, p, (sens * hasard.randf_range(2, 6) + travers * hasard.randf_range(-1.2, 1.2)) + Vector3.UP * hasard.randf_range(2.0, 5.5),
					part * 0.14, hasard.randf_range(1.2, 2.6), hasard.randf_range(0.08, 0.3), Vector3(16, 0, hasard.randf_range(5, 14)), hasard.randf())
				Nuees.grain(poussiere, p + Vector3.UP * 0.2, sens * hasard.randf_range(1, 3) + Vector3.UP * hasard.randf_range(0.5, 1.4),
					part * 0.14, hasard.randf_range(0.5, 1.0), hasard.randf_range(0.6, 1.3), Vector3(0, 2.5, hasard.randf_range(-1, 1)), hasard.randf(), 0.7)
		_un_sillon(outil, rangs, travers)
	outil.index()
	var sillons := MeshInstance3D.new()
	sillons.mesh = outil.commit()
	sillons.material_override = Nuees.matiere(SILLONS, {"terre": Nuees.TERRE, "reste_s": fiche["reste_s"], "teinte_terre": Color(matiere["sol"]["teinte_terre"]), "braise": Color(matiere["braise"])})
	sillons.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(sillons)
	_vivants = [sillons,
		Nuees.nuee(self, Nuees.PIERRES, Nuees.caillou(1), terre, {"teinte": Color(matiere["roche"]), "matiere": Nuees.TERRE}),
		Nuees.nuee(self, Nuees.FUMEE, Nuees.carre(), poussiere, {"teinte": Color(matiere["poussiere"]), "opacite": 0.6})]


# Un sillon : une bande de TRAVERS mailles, assez fine pour son creux et ses deux lèvres.
func _un_sillon(outil: SurfaceTool, rangs: Array, travers: Vector3) -> void:
	var large := float(fiche["large_m"])
	for i in CRANS:
		for k in TRAVERS:
			for coin: Vector2i in [Vector2i(0, 0), Vector2i(0, 1), Vector2i(1, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]:
				var x := float(k + coin.x) / TRAVERS
				var y := float(i + coin.y) / CRANS
				outil.set_uv(Vector2(x, y))
				outil.set_color(Color(y, 0.0, 0.0))
				outil.add_vertex(rangs[i + coin.y] + travers * (x - 0.5) * large)


# La hauteur du terrain sous ce point, par rapport au nœud.
func _sol(p: Vector3) -> float:
	var ici := global_position + p
	var exclus: Array[RID] = []
	for groupe in ["joueur", "boss"]:
		for corps in get_tree().get_nodes_in_group(groupe):
			if corps is CollisionObject3D:
				exclus.append(corps.get_rid())
	var touche := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(
		ici + Vector3.UP * 2.5, ici + Vector3.DOWN * 4.0, 1, exclus))
	return 0.0 if touche.is_empty() else touche.position.y - global_position.y


func _physics_process(delta: float) -> void:
	age += delta
	if age > float(fiche["reste_s"]):
		queue_free()
		return
	for vivant in _vivants:
		vivant.material_override.set_shader_parameter("age", age)
		vivant.material_override.set_shader_parameter("temps", age)
