extends "res://scripts/effets_dragons/zone_dragon.gd"
## Les griffes de Cethiel, annoncées : trois traits de braise s'allongent devant lui, dans le
## sens de la patte, et la terre se soulève le long. Puis la patte passe et les ouvre en trois
## sillons (griffes.gd), d'un côté de la zone à l'autre.

const Griffes := preload("res://scripts/effets_dragons/griffes.gd")
const RAYONS := 17      # directions où l'on mesure la zone, pour courber les sillons avec elle
const PAS := 0.1
const COINS := 0.07     # part de l'angle laissée de chaque côté
const PLACES := [0.2, 0.5, 0.8]  # des trois sillons, du dragon au bord

var main := 1.0  # la patte qui frappe : 1 ou -1
var _lignes: Array[PackedVector3Array] = []
var _coup: Node3D
var _lances := PackedFloat32Array()
var _au_repos: MultiMeshInstance3D


# Seule la terre des trois sillons se lève : la forme de l'attaque se lit avant le coup.
func _morceaux_du_sol() -> Array:
	_tracer_les_lignes()
	var morceaux := super()
	var pres := float(fiche["sillon_m"]) * 0.75
	for piece: Array in morceaux:
		if _loin_des_lignes(piece[1]) > pres:
			piece[2] = POSEE
	return morceaux


# Trois courbes qui suivent la zone, d'un côté à l'autre, à trois distances du dragon.
func _tracer_les_lignes() -> void:
	var milieu := Vector2.ZERO
	for point in _tour:
		milieu += point / _tour.size()
	var devant := milieu.normalized() if milieu.length() > 0.1 else Vector2.DOWN
	var gauche := 0.0
	var droite := 0.0
	for point in _tour:
		if point.length() > 0.5:
			gauche = minf(gauche, devant.angle_to(point))
			droite = maxf(droite, devant.angle_to(point))
	var marge := (droite - gauche) * COINS
	_lignes = [PackedVector3Array(), PackedVector3Array(), PackedVector3Array()]
	for i in RAYONS:
		var part := float(i) / (RAYONS - 1)
		var sens := devant.rotated(lerpf(gauche + marge, droite - marge, part if main > 0.0 else 1.0 - part))
		var de := -1.0
		var a := -1.0
		for k in ceili(_portee / PAS) + 1:
			if Geometry2D.is_point_in_polygon(sens * k * PAS, _tour):
				de = k * PAS if de < 0.0 else de
				a = k * PAS
		if de < 0.0:
			continue
		for n in 3:
			var p := sens * lerpf(de, a, PLACES[n])
			_lignes[n].append(Vector3(p.x, sol(p), p.y))


func _loin_des_lignes(p: Vector2) -> float:
	var pres := INF
	for ligne in _lignes:
		for i in ligne.size() - 1:
			pres = minf(pres, p.distance_to(Geometry2D.get_closest_point_to_segment(p, Vector2(ligne[i].x, ligne[i].z), Vector2(ligne[i + 1].x, ligne[i + 1].z))))
	return pres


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
	if _lignes[0].size() < 2:
		return
	_coup = Griffes.new()
	_coup.fiche = fiche.merged({"large_m": fiche["sillon_m"]}, true)
	_coup.matiere = matiere
	add_child(_coup)
	_coup.global_transform = global_transform
	_coup.tracer(_lignes)


func _avancer(part: float) -> void:
	if age >= 0.0:
		return
	if _au_repos != null:
		_au_repos.material_override.set_shader_parameter("tremble_m", 0.16 * part * part)
	if _coup != null:
		_coup.avancer(part)


func _frapper() -> void:
	nuee_du_coup(Nuees.PIERRES, Nuees.caillou(1), _lances, teintes({"teinte": "roche", "lueur": "braise"}))
	if _coup != null:
		_coup.ouvrir()
