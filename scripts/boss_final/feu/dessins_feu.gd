extends RefCounted
## =============================================================================
## dessins_feu.gd — Ce qu'on voit des attaques du Phénix (attaques_feu.gd décide de tout)
## =============================================================================
## Avant un coup, la lave prévient elle-même : elle fige en croûte noire, se fend et se
## soulève dans la zone exacte (scripts/effets_zone/, matière « phenix »). Bord de braise :
## il faut en sortir. Lumière pâle qui monte du sol : il faut parer. Rien ici ne blesse.

const Annonce := preload("res://scripts/effets_zone/annonce.gd")
const ANNONCE := preload("res://scenes/effets_zone/annonce.tscn")
const Flammes := preload("res://scripts/boss_final/feu/flammes.gd")
const Eruption := preload("res://scripts/boss_final/feu/eruption.gd")
const LAVE := preload("res://scripts/boss_final/feu/lave_debout.gdshader")
const PLUME := preload("res://scripts/boss_final/feu/plume.gdshader")
const BRUIT := preload("res://assets/effets/effets_zone/bruit.png")
# Le profil de la vague, du dos au pied du front : largeur de 1, hauteur de 1.
const PROFIL := [Vector2(-0.5, 0.0), Vector2(-0.42, 0.3), Vector2(-0.3, 0.6), Vector2(-0.12, 0.85), Vector2(0.1, 0.98),
	Vector2(0.32, 1.0), Vector2(0.47, 0.88), Vector2(0.42, 0.7), Vector2(0.24, 0.5), Vector2(0.2, 0.28), Vector2(0.32, 0.1), Vector2(0.5, 0.0)]
static var _plume: ArrayMesh


## Une annonce au sol, enfant de [param parent]. [param zone] : ce que rendent rond(),
## bande() ou cone() ; sinon des boucles, pour un bord quelconque. [param lac] : son milieu
## et son rayon (Annonce.limite), pour ce qui irait plus loin que la rive.
static func annoncer(parent: Node3D, geste: String, ou: Transform3D, zone: Array, depuis: Vector3,
		lac := Vector4(0.0, 0.0, 0.0, -1.0)) -> Annonce:
	var effet: Annonce = ANNONCE.instantiate()
	effet.boss = "phenix"
	effet.geste = geste
	effet.limite = lac
	parent.add_child(effet)
	if zone[0] is PackedVector2Array:
		var boucles: Array[PackedVector2Array] = []
		boucles.assign(zone)
		effet.annoncer_contour(ou, boucles, depuis)
	else:
		effet.annoncer(ou, zone[0], zone[1], depuis)
	return effet


## Des ronds qui se touchent, en un seul bord.
static func ronds(places: Array, rayon: float) -> Array:
	return Annonce.reunir(places.map(func(p: Vector2) -> PackedVector2Array: return Annonce.disque(p, rayon)))


## La vague, le long de +Z ; elle avance vers -X. [param pans] : de chaque côté du passage,
## où commence et où finit le mur.
static func vague(parent: Node3D, pans: Array, hauteur: float, epaisseur: float) -> ShaderMaterial:
	var lave := ShaderMaterial.new()
	lave.shader = LAVE
	lave.set_shader_parameter("bruit", BRUIT)
	for pan: Vector2 in pans:
		var image := MeshInstance3D.new()
		image.mesh = _un_pan(pan.x, pan.y, hauteur, epaisseur)
		image.material_override = lave
		image.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(image)
		# Des flammes courent sur la crête et retombent derrière.
		var crete := Flammes.ligne(parent, pan.x, pan.y, hauteur * 0.5, epaisseur * 0.9, Color.TRANSPARENT)
		crete.image.set_meta("crete_m", hauteur * 0.86)
		crete.image.position.y = hauteur * 0.86
	return lave


## [param part] : de 0, encore dans le lac, à 1, debout. Ses flammes montent avec elle.
static func lever_la_vague(parent: Node3D, lave: ShaderMaterial, part: float) -> void:
	lave.set_shader_parameter("monte", part)
	for image in parent.get_children():
		if image.has_meta("crete_m"):
			image.position.y = float(image.get_meta("crete_m")) * part


static func _un_pan(de: float, a: float, hauteur: float, epaisseur: float) -> ArrayMesh:
	var outil := SurfaceTool.new()
	outil.begin(Mesh.PRIMITIVE_TRIANGLES)
	outil.set_smooth_group(0)
	var pas := ceili((a - de) / 0.7)
	var bouts := PROFIL.size() - 1
	var poser := func(i: int, n: int) -> void:
		var z := lerpf(de, a, float(i) / pas)
		outil.set_uv(Vector2(z, float(n) / bouts))
		outil.add_vertex(Vector3(-PROFIL[n].x * epaisseur, PROFIL[n].y * hauteur, z))
	for i in pas:
		for n in bouts:
			for coin: Array in [[0, 0], [0, 1], [1, 0], [1, 0], [0, 1], [1, 1]]:
				poser.call(i + coin[0], n + coin[1])
	for bout: int in [0, pas]:  # les deux coupes, de chaque côté du passage
		for n in range(1, bouts):
			for m: int in ([0, n, n + 1] if bout == 0 else [0, n + 1, n]):
				poser.call(bout, m)
	outil.generate_normals()
	return outil.commit()


## Les plumes tombées du ciel, plantées là où la lave va jaillir.
static func plumes(parent: Node3D, places: Array) -> ShaderMaterial:
	var habit := ShaderMaterial.new()
	habit.shader = PLUME
	habit.set_shader_parameter("bruit", BRUIT)
	for p: Vector2 in places:
		for i in 2:
			var image := MeshInstance3D.new()
			image.mesh = _une_plume()
			image.material_override = habit
			image.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			parent.add_child(image)
			var ecart := Vector2.from_angle(randf() * TAU) * 0.5 * i
			image.position = Vector3(p.x + ecart.x, -0.1, p.y + ecart.y)
			image.rotation = Vector3(randf_range(-0.35, 0.35), randf() * TAU, randf_range(-0.3, 0.3))
			image.scale = Vector3.ONE * randf_range(0.8, 1.15) * (1.0 - 0.3 * i)
	return habit


# Haute de 2,2 m, creusée en gouttière et courbée vers l'arrière.
static func _une_plume() -> ArrayMesh:
	if _plume != null:
		return _plume
	var outil := SurfaceTool.new()
	outil.begin(Mesh.PRIMITIVE_TRIANGLES)
	outil.set_smooth_group(0)
	for i in 8:
		for cote: int in [-1, 1]:
			for coin: Vector2i in [Vector2i(0, 0), Vector2i(0, 1), Vector2i(1, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]:
				var h := (i + coin.x) / 8.0
				var x := coin.y * cote
				outil.set_uv(Vector2(x, h))
				outil.add_vertex(Vector3(x * 0.3, h * 2.2, 0.55 * h * h - 0.1 * absf(x)))
	outil.generate_normals()
	_plume = outil.commit()
	return _plume
