extends "res://scripts/effets_dragons/zone_dragon.gd"
## La charge : tout le couloir tremble et se fend devant lui, les pierres sautillent ; il
## part, et la terre vole sur son passage, à sa vitesse. Derrière, un sol labouré.

var course_s := 1.0   # le temps qu'il met à aller au bout

var _grains := {}
var _au_repos: MultiMeshInstance3D


func _semer() -> Dictionary:
	var gravats := PackedFloat32Array()
	var lances := PackedFloat32Array()
	var nuage := PackedFloat32Array()
	var places := semer_des_pierres(gravats, int(fiche["gravats"]))
	for i in int(fiche["mottes"]):
		places.append([un_point(), hasard.randf_range(0.2, 0.6), hasard.randf()])
	for pierre: Array in places:
		var p: Vector3 = pierre[0]
		var devant := (p * Vector3(1, 0, 1)).normalized()
		var cote := devant.cross(Vector3.UP) * hasard.randf_range(-1.0, 1.0)
		Nuees.grain(lances, p, devant * hasard.randf_range(1.0, 5.0) + cote * 5.0 + Vector3.UP * hasard.randf_range(3.0, 8.0),
			_heure(p), hasard.randf_range(2.0, 4.5), pierre[1], Vector3(16.0, 0, hasard.randf_range(4, 12)), pierre[2])
	for i in int(fiche["nuage"]):
		var p := un_point()
		Nuees.grain(nuage, p + Vector3.UP * 0.4, Vector3(hasard.randf_range(-1.5, 1.5), hasard.randf_range(0.8, 2.6), hasard.randf_range(-1.5, 1.5)),
			_heure(p) + hasard.randf() * 0.12, hasard.randf_range(1.0, 2.4), hasard.randf_range(1.5, 3.2), Vector3(0, 1.6, hasard.randf_range(-1, 1)), hasard.randf(), 0.8)
	return {"gravats": gravats, "lances": lances, "nuage": nuage, "poussieres": semer_la_poussiere(int(fiche["poussieres"]))}


# Quand il passe ici, compté de son départ.
func _heure(p: Vector3) -> float:
	var depart := float(fiche["sol"].get("depart_m", 0.0))
	return clampf((Vector2(p.x, p.z).length() - depart) / maxf(_portee - depart, 0.1), 0.0, 1.0) * course_s


func _montrer(grains: Dictionary) -> void:
	_grains = grains
	_au_repos = nuee(Nuees.PIERRES, Nuees.caillou(1), grains["gravats"], teintes({"teinte": "roche", "lueur": "braise"}))
	donner_le_releve(_au_repos.material_override)
	nuee(Nuees.FUMEE, Nuees.carre(), grains["poussieres"], {"teinte": Color(matiere["poussiere"]), "boucle_s": 1.0, "opacite": 0.45})
	for m in _du_sol:
		m.set_shader_parameter("onde_s", course_s)
		m.set_shader_parameter("retombe_s", course_s + 0.2)


func _avancer(part: float) -> void:
	if _au_repos != null and age < 0.0:
		_au_repos.material_override.set_shader_parameter("tremble_m", 0.2 * part * part)


func _frapper() -> void:
	nuee_du_coup(Nuees.PIERRES, Nuees.caillou(2), _grains["lances"], teintes({"teinte": "roche", "lueur": "braise"}).merged({"chaud": 0.4}))
	nuee_du_coup(Nuees.FUMEE, Nuees.carre(), _grains["nuage"], {"teinte": Color(matiere["poussiere"]), "opacite": 0.7})
