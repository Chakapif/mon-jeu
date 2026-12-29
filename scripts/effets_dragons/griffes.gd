extends Node3D
## Le coup de griffe de Cethiel : trois sillons s'ouvrent dans la terre, dans le sens de la
## patte, et la terre arrachée part avec. Deux emplois :
##     coup.frapper(depuis, but, main)     # sans annonce : il montre seulement ce qui a touché
##     coup.tracer(lignes) … avancer(part) # annoncé (griffes_zone.gd) : trois traits de braise
##     coup.ouvrir()                       # s'allongent, puis la patte y passe

const Nuees := preload("res://scripts/effets_dragons/nuees.gd")
const SILLONS := preload("res://scripts/effets_dragons/griffe.gdshader")
const CRANS := 14    # mailles dans la longueur d'un sillon
const TRAVERS := 8   # et dans sa largeur

var fiche := {}
var matiere := {}
var age := -1.0
var _lignes: Array[PackedVector3Array] = []  # par rapport au nœud, dans le sens de la patte
var _sillons: MeshInstance3D
var _vivants: Array[GeometryInstance3D] = []


func _init() -> void:
	top_level = true
	add_to_group("effets_dragons")


## [param depuis] : le dragon ; [param but] : le joueur touché ; [param main] : 1 ou -1.
func frapper(depuis: Vector3, but: Vector3, main: float) -> void:
	global_transform = Transform3D(Basis.IDENTITY, but)
	var devant := (but - depuis) * Vector3(1, 0, 1)
	devant = devant.normalized() if devant.length() > 0.1 else Vector3.FORWARD
	# De biais, vers lui : la patte tire la terre à elle.
	var sens := (devant.cross(Vector3.UP) * main * 0.8 - devant * 0.6).normalized()
	var travers := sens.cross(Vector3.UP)
	var long: float = fiche["long_m"]
	var lignes: Array[PackedVector3Array] = []
	for k in 3:
		var milieu := travers * (k - 1) * float(fiche["ecart_m"])
		var file: float = long * [0.8, 1.0, 0.85][k]
		var ligne := PackedVector3Array()
		for i in CRANS + 1:
			var part := float(i) / CRANS
			var p := milieu + sens * (part - 0.5) * file + travers * sin(part * PI) * 0.25 * main
			p.y = _sol(p)
			ligne.append(p)
		lignes.append(ligne)
	tracer(lignes)
	ouvrir()


## Les trois sillons, pas encore ouverts.
func tracer(lignes: Array[PackedVector3Array]) -> void:
	_lignes = lignes
	var outil := SurfaceTool.new()
	outil.begin(Mesh.PRIMITIVE_TRIANGLES)
	for ligne in lignes:
		_un_sillon(outil, ligne)
	outil.index()
	_sillons = MeshInstance3D.new()
	_sillons.mesh = outil.commit()
	_sillons.material_override = Nuees.matiere(SILLONS, {"terre": Nuees.TERRE, "reste_s": fiche["reste_s"], "teinte_terre": Color(matiere["sol"]["teinte_terre"]),
		"braise": Color(matiere["braise"]), "age": -1.0, "trace": 0.0})
	_sillons.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_sillons)


## Pendant l'annonce, de 0 à 1.
func avancer(part: float) -> void:
	if age < 0.0 and _sillons != null:
		_sillons.material_override.set_shader_parameter("trace", part)


## La patte passe : la terre s'ouvre et part avec elle.
func ouvrir() -> void:
	var hasard := RandomNumberGenerator.new()
	hasard.randomize()
	var terre := PackedFloat32Array()
	var poussiere := PackedFloat32Array()
	for ligne in _lignes:
		for i in range(0, ligne.size(), 2):
			var part := float(i) / (ligne.size() - 1)
			var sens := _sens(ligne, i)
			var travers := sens.cross(Vector3.UP)
			for k in ceili(float(fiche["large_m"]) / 0.35):
				Nuees.grain(terre, ligne[i], (sens * hasard.randf_range(2, 6) + travers * hasard.randf_range(-1.2, 1.2)) + Vector3.UP * hasard.randf_range(2.0, 5.5),
					part * 0.14, hasard.randf_range(1.2, 2.6), hasard.randf_range(0.08, 0.3), Vector3(16, 0, hasard.randf_range(5, 14)), hasard.randf())
			Nuees.grain(poussiere, ligne[i] + Vector3.UP * 0.2, sens * hasard.randf_range(1, 3) + Vector3.UP * hasard.randf_range(0.5, 1.4),
				part * 0.14, hasard.randf_range(0.5, 1.0), hasard.randf_range(0.6, 1.3), Vector3(0, 2.5, hasard.randf_range(-1, 1)), hasard.randf(), 0.7)
	age = 0.0
	_vivants = [_sillons,
		Nuees.nuee(self, Nuees.PIERRES, Nuees.caillou(1), terre, {"teinte": Color(matiere["roche"]), "matiere": Nuees.TERRE}),
		Nuees.nuee(self, Nuees.FUMEE, Nuees.carre(), poussiere, {"teinte": Color(matiere["poussiere"]), "opacite": 0.6})]


func _sens(ligne: PackedVector3Array, i: int) -> Vector3:
	return ((ligne[mini(i + 1, ligne.size() - 1)] - ligne[maxi(i - 1, 0)]) * Vector3(1, 0, 1)).normalized()


# Un sillon : une bande de TRAVERS mailles, assez fine pour son creux et ses deux lèvres.
func _un_sillon(outil: SurfaceTool, ligne: PackedVector3Array) -> void:
	var large := float(fiche["large_m"])
	var crans := ligne.size() - 1
	for i in crans:
		var bords := [_sens(ligne, i).cross(Vector3.UP) * large, _sens(ligne, i + 1).cross(Vector3.UP) * large]
		for k in TRAVERS:
			for coin: Vector2i in [Vector2i(0, 0), Vector2i(0, 1), Vector2i(1, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]:
				var x := float(k + coin.x) / TRAVERS
				var y := float(i + coin.y) / crans
				outil.set_uv(Vector2(x, y))
				outil.set_color(Color(y, 0.0, 0.0))
				outil.add_vertex(ligne[i + coin.y] + bords[coin.y] * (x - 0.5))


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
	if age < 0.0:
		return
	age += delta
	if age > float(fiche["reste_s"]):
		queue_free()
		return
	for vivant in _vivants:
		vivant.material_override.set_shader_parameter("age", age)
		vivant.material_override.set_shader_parameter("temps", age)
