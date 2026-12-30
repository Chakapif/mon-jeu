extends "res://scripts/effets_zone/annonce.gd"
## =============================================================================
## annonce_fendue.gd — L'annonce des duels : la pierre casse au bord, la lumière est dans les fentes
## =============================================================================
## Comme annonce.gd, sans le trait uni : une cassure irrégulière longe la zone, juste au-dehors
## (bord_fendu.gdshader), et toutes les fentes du sol portent la couleur du geste, braise pour
## s'écarter, or pour parer. Réglages : effets_zone.json, « fendue ».

const BORD := preload("res://scripts/lieux/bord_fendu.gdshader")
const RAYONS := preload("res://scripts/effets_zone/annonces/rais.gdshader")
const SANS_TRAIT := 2  # « aucun », dans lisere.gdshaderinc
const PAS_M := 0.4     # un point du ruban tous les, pour suivre le relief


func _init() -> void:
	super()
	style = "fendue"


func _peinture(shader: Shader) -> ShaderMaterial:
	var peinture := super(shader)
	if shader != RAYONS:
		peinture.set_shader_parameter("geste", SANS_TRAIT)
	peinture.set_shader_parameter("lueur", couleur_du_geste(geste, "vif"))
	peinture.set_shader_parameter("autour", couleur_du_geste(geste).darkened(0.45))
	peinture.set_shader_parameter("rayonne", float(fiche["eclaire"][geste]))
	return peinture


func _preparer() -> void:
	super()
	var bord := image(SolBrise.maillage(_ruban(float(fiche["dehors_m"]))), _peinture(BORD))
	bord.name = "Bord"
	bord.material_override.set_shader_parameter("dehors_m", float(fiche["dehors_m"]))
	bord.material_override.render_priority = 2
	bord.custom_aabb = bord.mesh.get_aabb().grow(3.0)
	_annonce.append(bord)


# Un ruban à cheval sur le contour. UV.x : mètres au-dehors, négatif dedans ; UV2.x : place le long.
func _ruban(dehors: float) -> Array:
	var sommets := PackedVector3Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	for tour in _contours:
		var points := PackedVector2Array()
		for i in tour.size():
			var suivant := tour[(i + 1) % tour.size()]
			var bouts := maxi(ceili(tour[i].distance_to(suivant) / PAS_M), 1)
			for b in bouts:
				points.append(tour[i].lerp(suivant, float(b) / bouts))
		var aire := 0.0
		for i in points.size():
			aire += points[i].cross(points[(i + 1) % points.size()])
		var ecarts := PackedVector2Array()
		var places := PackedFloat32Array([0.0])
		for i in points.size():
			var avant := (points[i] - points[posmod(i - 1, points.size())]).normalized()
			var apres := (points[(i + 1) % points.size()] - points[i]).normalized()
			# Un coin s'arrondit au lieu de filer en pointe : la cassure ne va jamais plus loin que promis.
			ecarts.append((avant + apres).normalized().orthogonal() * signf(aire))
			places.append(places[i] + points[i].distance_to(points[(i + 1) % points.size()]))
		for i in points.size():
			var j := (i + 1) % points.size()
			for coin: Vector2i in [Vector2i(0, 0), Vector2i(0, 1), Vector2i(1, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]:
				var ici := j if coin.x == 1 else i
				var loin := lerpf(-dehors, dehors, coin.y)
				var point := points[ici] + ecarts[ici] * loin
				sommets.append(Vector3(point.x, AU_SOL, point.y))
				uv.append(Vector2(loin, 0.0))
				uv2.append(Vector2(places[i + coin.x], 0.0))
	var tableaux := SolBrise._tableaux(sommets, uv)
	tableaux[Mesh.ARRAY_TEX_UV2] = uv2
	return tableaux
