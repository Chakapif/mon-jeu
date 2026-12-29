extends "res://scripts/effets_dragons/zone_dragon.gd"
## Le piqué du dragon volant : le vent de ses ailes couche l'herbe et chasse la poussière du
## milieu vers le bord, le sol se fend à mesure qu'il descend ; à l'impact, un cratère dont
## les dalles se redressent en couronne, et une colonne de terre.

const Roche := preload("res://scripts/effets_zone/roche.gd")

var _grains := {}


func _semer() -> Dictionary:
	var vent := PackedFloat32Array()
	for i in int(fiche["vent"]):
		var sens := Vector2.RIGHT.rotated(hasard.randf() * TAU)
		var depart := sens * _portee * hasard.randf_range(0.1, 0.45)
		var file := Vector3(sens.x, 0, sens.y).rotated(Vector3.UP, 0.4) * hasard.randf_range(3.0, 5.0)
		Nuees.grain(vent, Vector3(depart.x, sol(depart) + 0.3, depart.y), file + Vector3.UP * 0.3, hasard.randf_range(0.0, 1.2),
			hasard.randf_range(0.7, 1.1), hasard.randf_range(0.9, 1.8), Vector3(0, 1.0, hasard.randf_range(-1, 1)), hasard.randf(), 0.8)
	var brins := PackedFloat32Array()
	for i in int(fiche["brins"]):
		var p := un_point()
		var dehors := Vector3(p.x, 0, p.z).normalized().rotated(Vector3.UP, 0.4)
		Nuees.grain(brins, p + Vector3.UP * 0.1, dehors * hasard.randf_range(2.5, 6.0) + Vector3.UP * hasard.randf_range(0.5, 2.5),
			hasard.randf_range(0.0, 1.2), hasard.randf_range(0.6, 1.0), hasard.randf_range(0.05, 0.11), Vector3(2.0, 0.8, 1.5), hasard.randf(), 0.0, 0.0, 1.5)
	var pierres := PackedFloat32Array()
	for i in int(fiche["pierres"]):
		var p := un_point()
		var dehors := Vector3(p.x, 0, p.z).normalized()
		Nuees.grain(pierres, p, dehors * hasard.randf_range(2, 8) + Vector3.UP * hasard.randf_range(5, 13),
			hasard.randf() * 0.06, hasard.randf_range(3.0, 6.0), hasard.randf_range(0.2, 0.9), Vector3(16, 0, hasard.randf_range(3, 9)), hasard.randf())
	var dalles := [PackedFloat32Array(), PackedFloat32Array(), PackedFloat32Array()]
	for i in int(fiche["dalles"]):
		var sens := Vector2.RIGHT.rotated((i + hasard.randf() * 0.6) * TAU / int(fiche["dalles"]))
		var p := sens * _portee * hasard.randf_range(0.72, 0.9)
		if dans_le_vide(p):
			continue
		Nuees.grain(dalles[i % 3], Vector3(p.x, sol(p) - 0.1, p.y), Vector3(sens.x, 0, sens.y) * hasard.randf_range(0.25, 0.7), hasard.randf() * 0.06,
			float(fiche["dalles_tiennent_s"]) * hasard.randf_range(0.8, 1.0), hasard.randf_range(1.2, 2.6), Vector3(0, 0, hasard.randf() * TAU), hasard.randf(), 0, 0, hasard.randf_range(1.6, 2.6))
	var terre := PackedFloat32Array()
	for i in int(fiche["nuage"]):
		var sens := Vector2.RIGHT.rotated(hasard.randf() * TAU)
		var haut := hasard.randf() < 0.4
		var p := sens * _portee * hasard.randf_range(0.1, 0.8)
		if dans_le_vide(p):
			continue
		Nuees.grain(terre, Vector3(p.x, sol(p) + 0.5, p.y), Vector3(sens.x, 0, sens.y) * (1.0 if haut else hasard.randf_range(4, 9)) + Vector3.UP * (hasard.randf_range(5, 11) if haut else hasard.randf_range(0.5, 2.0)),
			hasard.randf() * 0.12, hasard.randf_range(1.6, 3.4), hasard.randf_range(2.0, 4.2), Vector3(0, 1.8, hasard.randf_range(-1, 1)), hasard.randf(), 0.8)
	return {"vent": vent, "brins": brins, "pierres": pierres, "dalles": dalles, "terre": terre}


func _montrer(grains: Dictionary) -> void:
	_grains = grains
	nuee(Nuees.FUMEE, Nuees.carre(), grains["vent"], {"teinte": Color(matiere["poussiere"]), "boucle_s": 1.2, "opacite": 0.5})
	nuee(Nuees.ETINCELLES, Nuees.carre(), grains["brins"], {"teinte": Color(matiere["brin"]), "coeur": Color(matiere["brin"]), "boucle_s": 1.1, "couvre": 1.0})


func _frapper() -> void:
	var roche := teintes({"teinte": "roche", "lueur": "braise"})
	for i in 3:
		nuee_du_coup(Nuees.PIQUES, Roche.pic(i + 6, 2), _grains["dalles"][i], roche.merged({"chaud": 0.6}))
	nuee_du_coup(Nuees.PIERRES, Nuees.caillou(2), _grains["pierres"], roche.merged({"chaud": 0.5}))
	nuee_du_coup(Nuees.FUMEE, Nuees.carre(), _grains["terre"], {"teinte": Color(matiere["poussiere"]), "opacite": 0.75})
