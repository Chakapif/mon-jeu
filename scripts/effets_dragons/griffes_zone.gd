extends "res://scripts/effets_dragons/zone_dragon.gd"
## Les griffes de Cethiel, annoncées : la terre frémit et se fend devant lui, puis la patte y
## ouvre trois sillons d'un bord à l'autre (griffes.gd) et la terre part avec.

const Griffes := preload("res://scripts/effets_dragons/griffes.gd")

var main := 1.0  # la patte qui frappe : 1 ou -1
var _lances := PackedFloat32Array()
var _au_repos: MultiMeshInstance3D


func _semer() -> Dictionary:
	var gravats := PackedFloat32Array()
	for pierre: Array in semer_des_pierres(gravats, int(fiche["gravats"])):
		var p: Vector3 = pierre[0]
		var cote := Vector3(-p.z, 0, p.x).normalized() * main
		Nuees.grain(_lances, p, cote * hasard.randf_range(2.0, 6.0) + Vector3.UP * hasard.randf_range(2.0, 5.0),
			hasard.randf() * 0.12, hasard.randf_range(1.5, 3.0), pierre[1], Vector3(16.0, 0, hasard.randf_range(4, 12)), pierre[2])
	return {"gravats": gravats, "poussieres": semer_la_poussiere(int(fiche["poussieres"]))}


func _montrer(grains: Dictionary) -> void:
	_au_repos = nuee(Nuees.PIERRES, Nuees.caillou(1), grains["gravats"], teintes({"teinte": "roche", "lueur": "braise"}))
	donner_le_releve(_au_repos.material_override)
	nuee(Nuees.FUMEE, Nuees.carre(), grains["poussieres"], {"teinte": Color(matiere["poussiere"]), "boucle_s": 0.8, "opacite": 0.45})


func _avancer(part: float) -> void:
	if _au_repos != null and age < 0.0:
		_au_repos.material_override.set_shader_parameter("tremble_m", 0.16 * part * part)


func _frapper() -> void:
	nuee_du_coup(Nuees.PIERRES, Nuees.caillou(1), _lances, teintes({"teinte": "roche", "lueur": "braise"}))
	var milieu := Vector2.ZERO
	for point in _tour:
		milieu += point / _tour.size()
	var devant := milieu.normalized() if milieu.length() > 0.1 else Vector2.DOWN
	var travers := devant.orthogonal()
	var large := 0.0
	var loin := 0.0
	for point in _tour:
		large = maxf(large, absf(point.dot(travers)))
		loin = maxf(loin, point.dot(devant))
	var but := devant * loin * 0.66
	var coup := Griffes.new()
	coup.fiche = fiche.merged({"long_m": large * 1.2, "large_m": 0.9, "ecart_m": 0.95}, true)
	coup.matiere = matiere
	get_parent().add_child(coup)
	coup.frapper(global_position, global_position + Vector3(but.x, sol(but), but.y), main)
