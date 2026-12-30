extends "res://scripts/effets_zone/effet_zone.gd"
## griffe.gd — De grandes griffes de roche noire sortent du bord de la zone, devant la
## lumière qui en monte, se penchent sur le héros et claquent : à parer.
## L'attaque déplace ce nœud (global_position) pour qu'il suive le héros.

const GRIFFE := preload("res://scripts/effets_zone/griffe.gdshader")
const TRAINEE := preload("res://scripts/effets_zone/trainee.gdshader")
const ETAGES := 14
const COTES := 7

var _griffes: Array[MeshInstance3D] = []
var _trainee: MeshInstance3D
var _marque: MeshInstance3D  # les entailles, au sol
static var _corne: ArrayMesh
static var _coup: ArrayMesh


func _preparer() -> void:
	var r: Dictionary = fiche["griffes"]
	var habit := matiere(GRIFFE)
	_dorer(habit)
	habit.set_shader_parameter("defait_s", r["defait_s"])
	var nombre := int(r["nombre"])
	# Le regard passe entre deux griffes : aucune ne cache le héros.
	var vers := _vers_la_camera()
	for i in nombre:
		var griffe := image(_une_corne(), habit)
		var sens := vers.rotated(Vector3.UP, TAU * (i + 0.5) / nombre)
		griffe.position = sens * portee * float(r["au_bord"])
		griffe.rotation.y = atan2(sens.x, sens.z)
		griffe.custom_aabb = AABB(Vector3.ZERO, Vector3.ZERO).grow(1.4)
		_griffes.append(griffe)
	_trainee = image(_un_coup(), matiere(TRAINEE))
	_dorer(_trainee.material_override)
	_trainee.material_override.set_shader_parameter("duree_s", r["trainee_s"])
	_trainee.visible = false


func _suivre(part: float) -> void:
	var r: Dictionary = fiche["griffes"]
	var claque := clampf((part - float(r["claque_a"])) / (1.0 - float(r["claque_a"])), 0.0, 1.0)
	for i in _griffes.size():
		# Elles poussent l'une après l'autre, s'écartent pour s'armer, puis se referment.
		var pousse := smoothstep(0.02 + 0.05 * i, 0.5 + 0.05 * i, part)
		var arme := smoothstep(0.5, float(r["claque_a"]), part) * (1.0 - claque)
		var frisson := 0.025 * sin(part * 60.0 + i * 2.0) * part
		var haut := float(r["longueur"]) * lerpf(0.02, 1.0, pousse)
		_griffes[i].scale = Vector3(float(r["epaisseur"]) * lerpf(0.5, 1.0, pousse), haut, haut)
		_griffes[i].rotation.x = float(r["ouvre"]) * (0.4 * pousse * (1.0 - claque) + 0.6 * arme) - float(r["ferme"]) * claque * claque + frisson
	_griffes[0].material_override.set_shader_parameter("force", part)


func _frapper() -> void:
	_marque = image(_nappe.mesh, matiere(RESTE))
	_marque.material_override.set_shader_parameter("griffes", true)
	# Le coup se voit de face, d'où qu'on regarde.
	var vers := _vers_la_camera()
	_trainee.rotation.y = atan2(vers.x, vers.z)


func _apres() -> void:
	var r: Dictionary = fiche["griffes"]
	for griffe in _griffes:
		griffe.visible = age < float(r["defait_s"])
	_griffes[0].material_override.set_shader_parameter("age", age)
	_trainee.visible = age < float(r["trainee_s"])
	_trainee.material_override.set_shader_parameter("age", age)
	_marque.material_override.set_shader_parameter("age", age)


func _dorer(habit: ShaderMaterial) -> void:
	var or_vif: Dictionary = _lire("gestes")[geste]
	habit.set_shader_parameter("lisere", Color(or_vif["lisere"]))
	habit.set_shader_parameter("lisere_vif", Color(or_vif["vif"]))
	for nom in ["fil_or", "veines_or", "contour_or", "brise"]:
		habit.set_shader_parameter(nom, or_vif.get(nom, 0.0))


# À plat, dans le repère de la zone.
func _vers_la_camera() -> Vector3:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return Vector3.BACK
	var vers := (global_transform.affine_inverse() * camera.global_position) * Vector3(1, 0, 1)
	return vers.normalized() if vers.length() > 0.1 else Vector3.BACK


# Une griffe pleine, haute de 1, plantée dans le sol, qui se recourbe vers -Z. Son arête
# coupante est du côté du creux. UV.x : 0 sur ce fil, 1 dans le dos ; UV.y : vers la pointe.
static func _une_corne() -> ArrayMesh:
	if _corne != null:
		return _corne
	var hasard := RandomNumberGenerator.new()
	hasard.seed = 41
	var anneaux := []
	var ici := Vector3(0.0, -0.12, 0.0)
	for e in ETAGES + 1:
		var h := float(e) / ETAGES
		var plie := lerpf(-0.18, 1.55, pow(h, 1.25))  # de presque droite à couchée sur la zone
		var long := Vector3(0.0, cos(plie), -sin(plie))
		var creux := Vector3(0.0, -sin(plie), -cos(plie))
		if e > 0:
			ici += long * (1.12 / ETAGES)
		var gros := 0.115 * pow(1.0 - h, 0.7) + 0.0015
		var anneau := []
		for c in COTES:
			var angle := TAU * c / COTES
			# Une lame : pincée en fil du côté du creux, bosselée dans le dos.
			var r := gros * (1.0 + 0.55 * pow(maxf(cos(angle), 0.0), 3.0)) * hasard.randf_range(0.88, 1.12)
			anneau.append(ici + creux * cos(angle) * r + Vector3.RIGHT * sin(angle) * r * 0.8)
		anneaux.append(anneau)
	var outil := SurfaceTool.new()
	outil.begin(Mesh.PRIMITIVE_TRIANGLES)
	outil.set_smooth_group(0)  # lisse : le contour court d'un trait ; le shader taille les facettes
	for e in ETAGES:
		for c in COTES:
			for coin: Vector2i in [Vector2i(0, 0), Vector2i(0, 1), Vector2i(1, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]:
				var angle := TAU * (c + coin.y) / COTES
				outil.set_uv(Vector2(0.5 - 0.5 * cos(angle), float(e + coin.x) / ETAGES))
				outil.add_vertex(anneaux[e + coin.x][(c + coin.y) % COTES])
	outil.generate_normals()
	_corne = outil.commit()
	return _corne


# Trois entailles côte à côte, en travers, du haut vers le bas. UV.x : 1 au tranchant.
static func _un_coup() -> ArrayMesh:
	if _coup != null:
		return _coup
	var outil := SurfaceTool.new()
	outil.begin(Mesh.PRIMITIVE_TRIANGLES)
	var point := func(rang: int, i: int, cote: int) -> void:
		var h := i / 14.0
		var large := 0.62 * pow(sin(PI * h), 0.7)
		var axe := Vector2(lerpf(-1.5, 1.1, h) + rang * 0.75, 2.9 - 2.7 * h + 0.6 * sin(PI * h))
		outil.set_uv(Vector2(cote, h))
		outil.add_vertex(Vector3(axe.x + (0.5 - cote) * large * 0.7, axe.y - (0.5 - cote) * large, 0.5))
	for rang in [-1, 0, 1]:
		for i in 14:
			for coin in [[i, 0], [i, 1], [i + 1, 0], [i + 1, 0], [i, 1], [i + 1, 1]]:
				point.call(rang, coin[0], coin[1])
	_coup = outil.commit()
	return _coup
