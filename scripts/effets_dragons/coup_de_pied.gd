extends "res://scripts/effets_dragons/zone_dragon.gd"
## Le coup de pied : le sol tremble et se fend autour de lui, jusqu'au bord ; au coup, un
## cercle de pics de roche en jaillit et s'écroule aussitôt, car le souffle suit.

const Roche := preload("res://scripts/effets_zone/roche.gd")

var _au_repos: MultiMeshInstance3D


func _semer() -> Dictionary:
	var gravats := PackedFloat32Array()
	var lances := PackedFloat32Array()
	for pierre: Array in semer_des_pierres(gravats, int(fiche["gravats"])):
		var dehors: Vector3 = (pierre[0] * Vector3(1, 0, 1)).normalized()
		Nuees.grain(lances, pierre[0], dehors * hasard.randf_range(0.6, 3.0) + Vector3.UP * hasard.randf_range(3.0, 7.5),
			0.0, hasard.randf_range(2.0, 4.5), pierre[1], Vector3(16.0, 0, hasard.randf_range(4, 12)), pierre[2])
	for i in int(fiche["pierres"]):
		var p := un_point()
		var dehors := Vector3(p.x, 0, p.z).normalized()
		Nuees.grain(lances, p, dehors * hasard.randf_range(0.5, 4.0) + Vector3.UP * hasard.randf_range(4.0, 9.0),
			hasard.randf() * 0.08, hasard.randf_range(2.0, 4.5), hasard.randf_range(0.16, 0.55), Vector3(16.0, 0, hasard.randf_range(3, 9)), hasard.randf())
	var poussieres := semer_la_poussiere(int(fiche["poussieres"]))
	var pics := [PackedFloat32Array(), PackedFloat32Array(), PackedFloat32Array()]
	var nuage := PackedFloat32Array()
	for rang in 2:
		for tour: PackedVector2Array in Geometry2D.offset_polygon(_tour, [-0.75, -1.7][rang]):
			var depuis := 0.0
			for i in tour.size():
				var a := tour[i]
				var b := tour[(i + 1) % tour.size()]
				var long := a.distance_to(b)
				while depuis < long:
					_un_pic(pics, nuage, a.lerp(b, depuis / long), (b - a).normalized(), rang)
					depuis += float(fiche["pics_pas_m"]) * hasard.randf_range(0.7, 1.4) * (1.0 + rang)
				depuis -= long
	var etincelles := PackedFloat32Array()
	for i in int(fiche["etincelles"]):
		var p := un_point()
		Nuees.grain(etincelles, p, Vector3(p.x, 0, p.z).normalized() * 2.0 + Vector3.UP * hasard.randf_range(2, 6), 0.0,
			hasard.randf_range(0.5, 1.1), hasard.randf_range(0.04, 0.08), Vector3(6, 0.4, 0.5), hasard.randf(), 0.0, 0.0, 2.0)
	return {"gravats": gravats, "lances": lances, "poussieres": poussieres, "pics": pics, "nuage": nuage, "etincelles": etincelles}


func _un_pic(pics: Array, nuage: PackedFloat32Array, p: Vector2, le_long: Vector2, rang: int) -> void:
	var dehors := Vector2(le_long.y, -le_long.x)
	if dehors.dot(p) < 0.0:
		dehors = -dehors
	p += dehors * hasard.randf_range(-0.25, 0.15)
	var pied := Vector3(p.x, sol(p) - 0.1, p.y)
	var haut := hasard.randf_range(fiche["pics_haut_m"][0], fiche["pics_haut_m"][1]) * (1.0 if rang == 0 else 0.6)
	var naissance := 0.05 * (1 - rang) + hasard.randf() * 0.05
	Nuees.grain(pics[hasard.randi() % 3], pied, Vector3(dehors.x, 0, dehors.y) * hasard.randf_range(0.1, 0.32), naissance,
		float(fiche["pics_tient_s"]) * hasard.randf_range(0.8, 1.0), haut, Vector3(0, 0, hasard.randf() * TAU), hasard.randf(), 0.0, 0.0, hasard.randf_range(1.2, 1.9))
	if hasard.randf() < 0.75:
		Nuees.grain(nuage, pied + Vector3.UP * 0.4, Vector3(dehors.x, 0, dehors.y) * hasard.randf_range(0.5, 2.5) + Vector3.UP * hasard.randf_range(0.8, 2.4),
			naissance + hasard.randf() * 0.1, hasard.randf_range(0.8, 1.7), hasard.randf_range(1.2, 2.4), Vector3(0, 2.2, hasard.randf_range(-1, 1)), hasard.randf(), 0.7)


func _montrer(grains: Dictionary) -> void:
	var roche := teintes({"teinte": "roche", "lueur": "braise"})
	_au_repos = nuee(Nuees.PIERRES, Nuees.caillou(1), grains["gravats"], roche)
	donner_le_releve(_au_repos.material_override)
	nuee(Nuees.FUMEE, Nuees.carre(), grains["poussieres"], {"teinte": Color(matiere["poussiere"]), "boucle_s": 1.0, "opacite": 0.5})
	set_meta("grains", grains)


func _avancer(part: float) -> void:
	if _au_repos != null and age < 0.0:
		_au_repos.material_override.set_shader_parameter("tremble_m", 0.22 * part * part)


func _frapper() -> void:
	var grains: Dictionary = get_meta("grains")
	var roche := teintes({"teinte": "roche", "lueur": "braise"})
	for i in 3:
		nuee_du_coup(Nuees.PIQUES, Roche.pic(i + 3, 2), grains["pics"][i], roche.merged({"chaud": 0.9}))
	nuee_du_coup(Nuees.PIERRES, Nuees.caillou(2), grains["lances"], roche.merged({"chaud": 0.6}))
	nuee_du_coup(Nuees.FUMEE, Nuees.carre(), grains["nuage"], {"teinte": Color(matiere["poussiere"]), "opacite": 0.72})
	nuee_du_coup(Nuees.ETINCELLES, Nuees.carre(), grains["etincelles"], teintes({"teinte": "feu", "coeur": "coeur"}))
