extends Node3D
## =============================================================================
## ville_antique.gd — La ville antique de Garm, en ruine sous la neige, et sa grande plateforme
## =============================================================================
## Colonnes du monde de la terre (CC0, assets/boss_final/ver/) ; le reste est fait ici. Le dessus
## de la plateforme est à y = 0 : 92 m sur 76, quatre marches, un temple au fond, des colonnades
## cassées, des aqueducs, des montagnes. Ce qui est à portée du héros est dur (calque DECOR) :
## la plateforme, les marches, le sol, les débris et les colonnes posés dessus.
##     hauteur(x, z)   le sol hors de la plateforme

const Calques := preload("res://scripts/calques.gd")
const RUINES := "res://assets/boss_final/ver/"
const NEIGE := preload("res://scripts/mondes/garm/neige_pierre.gdshader")
const DEMI := Vector2(46.0, 38.0)   # m, demi-côtés du dessus
const MARCHE := Vector2(2.2, 1.3)   # m, profondeur et hauteur d'une marche
const MARCHES := 4
const DUR_JUSQU_A := 110.0          # m du centre : au-delà, le décor ne se touche plus

var pierre: ShaderMaterial
var sol: ShaderMaterial
var neige: ShaderMaterial
var _hasard := RandomNumberGenerator.new()
var _scenes := {}
var _bruit: FastNoiseLite
var _dur: StaticBody3D


func _ready() -> void:
	_hasard.seed = 11
	_dur = StaticBody3D.new()
	_dur.name = "Dur"
	_dur.collision_layer = Calques.DECOR
	_dur.collision_mask = 0
	add_child(_dur)
	pierre = _matiere({"metres": 4.5, "neige": 0.55})
	sol = _matiere({"metres": 6.0, "neige": 0.63, "dalles": 4.0})
	neige = _matiere({"que_neige": true})
	_plateforme()
	_terrain()
	_temple(Vector3(0, 0, -66))
	_colonnades()
	_aqueducs()
	_debris()


func _matiere(valeurs: Dictionary) -> ShaderMaterial:
	var x := ShaderMaterial.new()
	x.shader = NEIGE
	x.set_shader_parameter("image", load("res://assets/matieres/roche.webp"))
	x.set_shader_parameter("relief", load("res://assets/matieres/roche_relief.webp"))
	for k: String in valeurs:
		x.set_shader_parameter(k, valeurs[k])
	return x


func bloc(ou: Vector3, taille: Vector3, tourne := Vector3.ZERO, m: Material = null) -> MeshInstance3D:
	var v := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = taille
	b.material = m if m else pierre
	v.mesh = b
	v.position = ou
	v.rotation_degrees = tourne
	add_child(v)
	if Vector2(ou.x, ou.z).length() < DUR_JUSQU_A:
		var forme := CollisionShape3D.new()
		forme.shape = BoxShape3D.new()
		forme.shape.size = taille
		forme.transform = v.transform
		_dur.add_child(forme)
	return v


func piece(nom: String, ou: Vector3, echelle: float, tourne := Vector3.ZERO, dure := false) -> Node3D:
	if not _scenes.has(nom):
		_scenes[nom] = load(RUINES + nom + ".glb")
	var p: Node3D = _scenes[nom].instantiate()
	p.position = ou
	p.rotation_degrees = tourne
	p.scale = Vector3.ONE * echelle
	add_child(p)
	habiller(p, neige)
	if dure:
		var boite := boite_de(p)
		var forme := CollisionShape3D.new()
		forme.shape = CylinderShape3D.new()
		forme.shape.radius = maxf(boite.size.x, boite.size.z) * 0.5 * echelle * 0.85
		forme.shape.height = boite.size.y * echelle
		forme.position = to_local(p.global_transform * boite.get_center())
		forme.rotation_degrees = tourne
		_dur.add_child(forme)
	return p


## La pierre du modèle, grisée ; son sable devient de la neige.
static func habiller(p: Node3D, sa_neige: Material) -> void:
	for v: MeshInstance3D in p.find_children("*", "MeshInstance3D", true, false):
		for i in v.mesh.get_surface_count():
			var s := v.mesh.surface_get_material(i)
			if s and s.resource_name == "sable":
				v.set_surface_override_material(i, sa_neige)
			elif s is BaseMaterial3D:
				var c: BaseMaterial3D = s.duplicate()
				c.albedo_color = Color(0.50, 0.51, 0.53)
				v.set_surface_override_material(i, c)


## La boîte d'un modèle, dans son propre repère (avant son échelle).
static func boite_de(p: Node3D) -> AABB:
	var boite := AABB()
	var premier := true
	for v: MeshInstance3D in p.find_children("*", "MeshInstance3D", true, false):
		var b: AABB = (p.global_transform.affine_inverse() * v.global_transform) * v.get_aabb()
		boite = b if premier else boite.merge(b)
		premier = false
	return boite


func _plateforme() -> void:
	for i in MARCHES:
		var d := DEMI + Vector2.ONE * MARCHE.x * i
		var y := -MARCHE.y * i
		# Chaque marche est faite de longs blocs un peu dérangés : les bords ne sont jamais droits.
		bloc(Vector3(0, y - MARCHE.y * .5 - .02 * i, 0), Vector3(d.x * 2 - 3, MARCHE.y, d.y * 2 - 3), Vector3.ZERO, sol)
		for cote in 4:
			var long := d.x if cote < 2 else d.y
			var x := -long
			while x < long - .5:
				var l := minf(_hasard.randf_range(3.0, 5.5), long - x)
				var bouge := _hasard.randf_range(-.22, .12)
				var tombe := -_hasard.randf_range(.0, .1)
				if _hasard.randf() > .06:
					var c := x + l * .5
					var p := Vector3(c, y - MARCHE.y * .5 + tombe, (d.y - 1.4 + bouge) * (1 if cote == 0 else -1)) if cote < 2 \
						else Vector3((d.x - 1.4 + bouge) * (1 if cote == 2 else -1), y - MARCHE.y * .5 + tombe, c)
					bloc(p, Vector3(l - .08, MARCHE.y, 2.8) if cote < 2 else Vector3(2.8, MARCHE.y, l - .08),
						Vector3(_hasard.randf_range(-1, 1), _hasard.randf_range(-.8, .8), 0), sol)
				x += l


func hauteur(x: float, z: float) -> float:
	var bas := -MARCHE.y * MARCHES
	var loin := maxf(absf(x) - DEMI.x - 10.0, absf(z) - DEMI.y - 10.0)
	var vagues := sin(x * .071 + 1.3) * cos(z * .063) * 1.4 + sin(x * .19 + z * .13) * .5
	return bas + .5 + clampf(loin / 25.0, 0, 1) * vagues + _monts(x, z)


# Au-delà de la ville, des montagnes, à demi perdues dans la neige qui tombe. Assez loin et
# assez basses pour qu'au-dessus d'elles reste du ciel : la caméra du combat regarde de haut, et
# des cimes jusqu'au bord de l'image laissaient le ciel pendre entre elles comme un plafond.
func _monts(x: float, z: float) -> float:
	var loin := maxf(0.0, Vector2(x, z).length() - 210.0) / 100.0
	if loin <= 0.0:
		return 0.0
	if _bruit == null:
		_bruit = FastNoiseLite.new()
		_bruit.seed = 4
		_bruit.frequency = .0036
		_bruit.fractal_type = FastNoiseLite.FRACTAL_RIDGED
		_bruit.fractal_octaves = 4
		_bruit.fractal_gain = .38
	return pow(loin, 1.25) * (9.0 + 22.0 * maxf(0.0, _bruit.get_noise_2d(x, z) + .45))


func _terrain() -> void:
	var t := SurfaceTool.new()
	t.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 170
	var pas := 5.0
	for i in n + 1:
		for k in n + 1:
			var x := (i - n / 2.0) * pas
			var z := (k - n / 2.0) * pas
			t.add_vertex(Vector3(x, hauteur(x, z), z))
	for i in n:
		for k in n:
			var a := i * (n + 1) + k
			for q: int in [a, a + n + 1, a + 1, a + 1, a + n + 1, a + n + 2]:
				t.add_index(q)
	t.generate_normals()
	var v := MeshInstance3D.new()
	v.mesh = t.commit()
	v.material_override = neige
	add_child(v)
	var forme := CollisionShape3D.new()
	forme.shape = v.mesh.create_trimesh_shape()
	_dur.add_child(forme)


# Le grand temple du fond : huit colonnes, un fronton dont il manque la moitié.
func _temple(o: Vector3) -> void:
	var y := hauteur(o.x, o.z)
	var e := 3.6
	var haut := 5.7 * e
	for i in 3:
		bloc(o + Vector3(0, y + .6 + i * 1.2, 0), Vector3(66 - i * 4, 1.3, 26 - i * 4), Vector3.ZERO, sol)
	y += 3.6
	for i in 8:
		var x := -24.5 + i * 7.0
		if i == 5:
			piece("colonne_basse", o + Vector3(x, y, 7), e, Vector3(0, 70, 0))
			continue
		piece("colonne_a" if i % 2 else "colonne_b", o + Vector3(x, y, 7), e, Vector3(0, i * 47, 0))
		piece("colonne_basse" if i % 3 == 1 else "colonne_b", o + Vector3(x, y, -7), e, Vector3(0, i * 91, 0))
	for i in 4:
		bloc(o + Vector3(-21.0 + i * 7.0, y + haut + .9, 7), Vector3(6.95, 2.4, 4.2), Vector3(0, _hasard.randf_range(-1, 1), 0))
	for i in 2:
		bloc(o + Vector3(17.5 + i * 7.0 - 1.5, y + haut + .8, 7), Vector3(6.6, 2.4, 4.0), Vector3(0, 2, -3 if i == 0 else 0))
	for rang in 5:
		var l := 27.0 - rang * 4.6
		var x := -24.5 + rang * 4.4
		while x < -24.5 + rang * 4.4 + l - rang * 1.2:
			var w := _hasard.randf_range(2.6, 4.2)
			bloc(o + Vector3(x + w * .5, y + haut + 3.0 + rang * 1.7, 7), Vector3(w - .06, 1.68, 3.4), Vector3(0, _hasard.randf_range(-2, 2), 0))
			x += w
	for i in 9:
		bloc(o + Vector3(-22 + i * 5.6, y + 6.0 - absf(i - 4) * .7, -11.5), Vector3(5.5, 12.0 + _hasard.randf_range(-4, 5), 1.8))


func _colonnades() -> void:
	for cote: float in [-1.0, 1.0]:
		for i in 9:
			var x := cote * (62.0 + sin(i * 2.1) * .8)
			var z := -48.0 + i * 13.0
			var tir := _hasard.randf()
			var y := hauteur(x, z) - .2
			var e := 2.5
			if tir < .2:
				piece("colonne_basse", Vector3(x, y, z), e, Vector3(0, i * 60, 0), true)
			elif tir > .32:
				piece("colonne_a" if i % 2 else "colonne_b", Vector3(x, y, z), e, Vector3(_hasard.randf_range(-2, 2), i * 77, 0), true)
			if tir > .62 and i < 8:
				bloc(Vector3(x, y + 14.8, z + 6.5), Vector3(2.8, 1.9, 13.4), Vector3(_hasard.randf_range(-1, 1), 0, 0))
	for i in 34:   # des murs de maisons, cassés
		var angle := _hasard.randf_range(0, TAU)
		var r := _hasard.randf_range(88, 190)
		var c := Vector3(cos(angle) * r, 0, sin(angle) * r)
		if absf(c.x) < 34 and c.z < 0 and c.z > -90:
			continue
		var tour := _hasard.randf_range(0, 90)
		for k in _hasard.randi_range(3, 6):
			var p := c + Vector3(k * 4.0, 0, 0).rotated(Vector3.UP, deg_to_rad(tour))
			var ht := _hasard.randf_range(2.5, 11.0)
			bloc(Vector3(p.x, hauteur(p.x, p.z) + ht * .5 - .6, p.z), Vector3(4.05, ht, 1.3), Vector3(0, tour, 0))


# Deux files d'arches dans la brume : de loin, on comprend que c'était une ville.
func _aqueducs() -> void:
	for f: Array in [[Vector3(-150, 0, -120), 28.0, 9, 3], [Vector3(-125, 0, 40), 80.0, 7, 5], [Vector3(135, 0, -60), -64.0, 8, 2]]:
		var sens := Vector3.RIGHT.rotated(Vector3.UP, deg_to_rad(f[1]))
		for i: int in f[2]:
			if i == f[3]:
				continue
			var c: Vector3 = f[0] + sens * i * 15.0
			var g := CSGCombiner3D.new()
			g.position = Vector3(c.x, hauteur(c.x, c.z) - 1, c.z)
			g.rotation_degrees.y = f[1]
			add_child(g)
			var b := CSGBox3D.new()
			b.size = Vector3(15.05, 34, 5)
			b.position.y = 17
			b.material = pierre
			g.add_child(b)
			var t := CSGBox3D.new()
			t.size = Vector3(10.4, 34, 9)
			t.position = Vector3(0, 1.0, 0)
			t.operation = CSGShape3D.OPERATION_SUBTRACTION
			t.material = pierre
			g.add_child(t)
			var a := CSGCylinder3D.new()
			a.radius = 5.2
			a.height = 9
			a.sides = 24
			a.rotation_degrees.x = 90
			a.position.y = 18.0
			a.operation = CSGShape3D.OPERATION_SUBTRACTION
			a.material = pierre
			g.add_child(a)
			if i == f[3] - 1 or i == f[3] + 1:
				var k := CSGBox3D.new()
				k.size = Vector3(9, 16, 9)
				k.position = Vector3(6.5 if i < f[3] else -6.5, 32, 0)
				k.rotation_degrees.z = 24 if i < f[3] else -28
				k.operation = CSGShape3D.OPERATION_SUBTRACTION
				k.material = pierre
				g.add_child(k)


func _debris() -> void:
	for i in 26:
		var a := _hasard.randf_range(0, TAU)
		var r := _hasard.randf_range(56, 84)
		var x := cos(a) * r
		var z := sin(a) * r
		var y := hauteur(x, z)
		match i % 3:
			0:
				piece("tambour", Vector3(x, y + 1.6, z), 2.4, Vector3(0, _hasard.randf_range(0, 360), 0))
			1:
				bloc(Vector3(x, y + .5, z), Vector3(_hasard.randf_range(2, 5), 1.7, 2.2),
					Vector3(_hasard.randf_range(-16, 16), _hasard.randf_range(0, 180), _hasard.randf_range(-14, 14)))
			2:
				piece(["rocher_a", "rocher_b"][i % 2], Vector3(x, y - .3, z), 1.8, Vector3(0, _hasard.randf_range(0, 360), 0))
	# Sur la plateforme : une colonne tombée, en morceaux, et quelques pierres. Le milieu reste libre.
	for i in 5:
		piece("tambour", Vector3(-33.0 + i * 4.6, 1.9 - .1 * i, 27.0 + i * 1.1), 2.3, Vector3(0, -14 + i * 5, i * 40), true)
	piece("colonne_basse", Vector3(36, -.1, -26), 2.6, Vector3(0, 40, 0), true)
	piece("colonne_a", Vector3(-36, -.1, -26), 2.6, Vector3(0, 140, 0), true)
	piece("colonne_basse", Vector3(37, -.1, 26), 2.6, Vector3(0, 220, 0), true)
