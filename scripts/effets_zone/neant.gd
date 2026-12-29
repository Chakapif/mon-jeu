extends "res://scripts/effets_zone/effet_zone.gd"
## neant.gd — Le rayon qui efface : il se charge au bout de son arme pendant que des blocs
## se soulèvent le long de la ligne. Il part d'un coup, les jette sur les côtés, dure, défait
## le sol qu'il touche, et laisse des étincelles au bord du trou.
## « foyer » : d'où il sort, dans le monde ; à redonner à chaque image tant que son arme
## bouge, même après le coup : le rayon y reste attaché jusqu'au bout.

const RAYON := preload("res://scripts/effets_zone/rayon.gdshader")
const HALO := preload("res://scripts/effets_zone/halo_du_rayon.gdshader")
const ARCS := preload("res://scripts/effets_zone/arcs.gdshader")
const BORD := preload("res://scripts/effets_zone/etincelles_du_bord.gdshader")
const COTES := 22
const TRANCHES := 40
const POINTS_D_ARC := 48  # comme dans arcs.gdshader

var foyer := Vector3.INF

var _rayons: Array[MeshInstance3D] = []  # le tuyau et ses arcs, pour chaque bande
var _boule: MeshInstance3D
var _filets: Array[MultiMeshInstance3D] = []
var _penombre: MeshInstance3D
var _bord: MeshInstance3D
var _leves: Array[MultiMeshInstance3D] = []
var _lampes: Array[OmniLight3D] = []


func _preparer() -> void:
	var r: Dictionary = fiche["rayon"]
	_penombre = penombre()
	_boule = carre(POINT_NOIR)
	_boule.material_override.render_priority = 2
	_filets = [aspirer(carre_nu(), POUSSIERE_ASPIREE, int(r["filets"]), float(r["filets_m"])),
		aspirer(caillou(), PIERRES_ASPIREES, int(r["pierres"]), float(r["filets_m"]))]
	for zone: Array in _zones:
		var axe := _axe(zone)
		_leves.append_array(_blocs_du_bord(axe))
		for i in 2:
			var une := lampe(Color(fiche["couleur"]), float(r["lampe_m"]))
			une.position = (axe["depart"] as Vector3).lerp(axe["fin"], 0.3 + 0.4 * i) + Vector3.UP * 2.5
			_lampes.append(une)
		for forme: Array in [[_tuyau(), HALO, 0], [_tuyau(), RAYON, 1], [_rubans(int(r["arcs"])), ARCS, 2]]:
			var rayon := image(forme[0], matiere(forme[1]))
			rayon.visible = false
			rayon.custom_aabb = AABB(axe["depart"], Vector3.ZERO).expand(axe["fin"]).expand(origine).grow(6.0)
			rayon.material_override.render_priority = forme[2]
			rayon.material_override.set_shader_parameter("fin", axe["fin"])
			rayon.material_override.set_shader_parameter("grosseur", axe["largeur"] * float(r["part_largeur"]) / 2.0)
			rayon.material_override.set_shader_parameter("part_s", fiche["onde_s"])
			rayon.material_override.set_shader_parameter("tient_s", r["tient_s"])
			rayon.material_override.set_shader_parameter("ferme_s", r["ferme_s"])
			_rayons.append(rayon)


func _suivre(part: float) -> void:
	var r: Dictionary = fiche["rayon"]
	var ici := _foyer()
	_boule.position = ici
	# Elle grossit, tremble, puis se ramasse juste avant de partir.
	var taille := float(r["boule_m"]) * smoothstep(0.05, 0.9, part) * (1.0 + 0.08 * sin(part * part * 90.0))
	taille *= 1.0 - 0.6 * smoothstep(0.93, 1.0, part)
	_boule.material_override.set_shader_parameter("taille", taille)
	_boule.material_override.set_shader_parameter("force", part)
	for filets in _filets:
		filets.position = ici * Vector3(1, 0, 1)
		filets.material_override.set_shader_parameter("hauteur", ici.y)
		filets.material_override.set_shader_parameter("part", part)
	_penombre.material_override.set_shader_parameter("force", smoothstep(0.35, 0.95, part))
	for blocs in _leves:
		blocs.material_override.set_shader_parameter("part", part)


func _frapper() -> void:
	for filets in _filets:
		filets.visible = false
	_bord = image(SolBrise.maillage(SolBrise.rideaux([], _contours, false)), matiere(BORD))
	_bord.material_override.set_shader_parameter("dure_s", fiche["reste_s"])
	_bord.visible = false


func _apres() -> void:
	var r: Dictionary = fiche["rayon"]
	var fini := float(r["tient_s"]) + float(r["ferme_s"])
	var ici := _foyer()
	for rayon in _rayons:
		rayon.visible = age < fini
		rayon.material_override.set_shader_parameter("age", age)
		rayon.material_override.set_shader_parameter("foyer", ici)
	for blocs in _leves:
		blocs.material_override.set_shader_parameter("age", age)
	for une in _lampes:
		une.light_energy = float(r["lampe"]) * smoothstep(0.0, float(fiche["onde_s"]), age) * (1.0 - smoothstep(float(r["tient_s"]), fini, age))
	_boule.position = ici
	_boule.visible = age < fini
	_boule.material_override.set_shader_parameter("taille", float(r["boule_m"]) * (1.0 - smoothstep(float(r["tient_s"]), fini, age)))
	_penombre.material_override.set_shader_parameter("force", 1.0 - smoothstep(0.0, fini, age))
	_penombre.visible = age < fini
	_bord.visible = age > float(fiche["onde_s"])
	_bord.material_override.set_shader_parameter("age", age)


func _foyer() -> Vector3:
	return global_transform.affine_inverse() * foyer if foyer.is_finite() else origine + Vector3.UP * 2.2


# Ce qui se soulève juste en dedans des deux grands bords, et part de côté au coup.
func _blocs_du_bord(axe: Dictionary) -> Array[MultiMeshInstance3D]:
	var r: Dictionary = fiche["rayon"]
	var long: Vector3 = axe["fin"] - axe["depart"]
	var travers := long.cross(Vector3.UP).normalized()
	var places := []
	for i in int(r["blocs"]):
		var cote := 1.0 if i % 2 == 0 else -1.0
		var ici: Vector3 = axe["depart"] + long * (i + randf()) / int(r["blocs"])
		ici += travers * cote * (float(axe["largeur"]) * randf_range(0.3, 0.5) - float(r["bloc_m"]) * 0.5)
		places.append([ici, (travers * cote + long.normalized() * randf_range(0.1, 0.6)).normalized()])
	return lever_des_blocs(places, {"taille_m": r["bloc_m"], "monte_m": r["monte_m"]})


# Le long d'une bande, en s'éloignant de lui.
func _axe(zone: Array) -> Dictionary:
	var sens := Vector3.BACK
	var longueur := 0.0
	var largeur := INF
	for bord: Plane in zone:
		var en_face := 0.0
		for autre: Plane in zone:
			if autre.normal.dot(bord.normal) < -0.99:
				en_face = autre.d
		var etendue := bord.d + en_face
		largeur = minf(largeur, etendue)
		if etendue > longueur:
			longueur = etendue
			sens = bord.normal
	var travers := sens.cross(Vector3.UP)
	var milieu := Vector3.ZERO
	for bord: Plane in zone:
		for axe in [sens, travers]:
			if absf(bord.normal.dot(axe)) > 0.99:
				milieu += bord.normal * bord.d / 2.0
	if (milieu - origine).dot(sens) < 0.0:
		sens = -sens
	return {"largeur": largeur, "depart": milieu - sens * longueur / 2.0, "fin": milieu + sens * longueur / 2.0}


# Un tuyau : seulement sa numérotation, le shader le pose et le courbe.
static func _tuyau() -> ArrayMesh:
	var outil := SurfaceTool.new()
	outil.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in TRANCHES:
		for i in COTES:
			for coin: Vector2 in [Vector2(0, 0), Vector2(0, 1), Vector2(1, 0), Vector2(1, 0), Vector2(0, 1), Vector2(1, 1)]:
				outil.set_normal(Vector3.UP)
				outil.set_uv(Vector2((i + coin.x) / COTES, (j + coin.y) / TRANCHES))
				outil.add_vertex(Vector3.ZERO)
	return outil.commit()


static func _rubans(nombre: int) -> ArrayMesh:
	var outil := SurfaceTool.new()
	outil.begin(Mesh.PRIMITIVE_TRIANGLES)
	for n in nombre:
		for j in POINTS_D_ARC:
			for coin: Vector2 in [Vector2(-1, 0), Vector2(1, 0), Vector2(-1, 1), Vector2(1, 0), Vector2(1, 1), Vector2(-1, 1)]:
				outil.set_uv(Vector2(n, (j + coin.y) / POINTS_D_ARC))
				outil.set_uv2(Vector2(coin.x, 0.0))
				outil.add_vertex(Vector3.ZERO)
	return outil.commit()
