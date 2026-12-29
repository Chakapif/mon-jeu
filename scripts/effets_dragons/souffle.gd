extends "res://scripts/effets_dragons/zone_dragon.gd"
## Le souffle : il aspire l'air, l'herbe roussit et couve jusqu'au bord ; le jet part de la
## gueule et balaie la zone ; il reste un sol cuit qui fume.

var arrive_s := 0.45        # le feu atteint le bout de la zone (boss.gd : DUREE_FLAMME)
var souffle_s := 0.8        # et brûle ce temps
var gueule: Callable        # où est la gueule, en ce moment
var _lumiere: OmniLight3D
var _bouche: MultiMeshInstance3D


func _gueule() -> Vector3:
	return (gueule.call() if gueule.is_valid() else global_position + Vector3.UP * 3.0) - global_position


func _semer() -> Dictionary:
	var fumees := PackedFloat32Array()
	for i in int(fiche["fumees"]):
		var p := un_point()
		Nuees.grain(fumees, p + Vector3.UP * 0.2, Vector3(0, hasard.randf_range(0.7, 1.5), 0),
			hasard.randf_range(0.0, 0.5) + 1.2 * loin(p), hasard.randf_range(1.3, 2.1), hasard.randf_range(0.8, 1.9),
			Vector3(0, 0.3, hasard.randf_range(-0.6, 0.6)), hasard.randf(), 0.9)
	var braises := PackedFloat32Array()
	for i in int(fiche["braises"]):
		var p := un_point()
		Nuees.grain(braises, p + Vector3.UP * 0.1, Vector3(hasard.randf_range(-1, 1), hasard.randf_range(1.5, 3.5), hasard.randf_range(-1, 1)),
			hasard.randf_range(0.2, 1.6), hasard.randf_range(0.8, 1.4), hasard.randf_range(0.04, 0.09),
			Vector3(0, 0.4, 1.0), hasard.randf(), 0.0, 0.0, 1.6)
	var brins := PackedFloat32Array()
	for i in int(fiche["brins"]):
		Nuees.grain(brins, un_point() + Vector3.UP * 0.1, Vector3(hasard.randf_range(-1, 1), hasard.randf_range(1, 2.5), hasard.randf_range(-1, 1)),
			hasard.randf_range(0.0, 1.5), hasard.randf_range(0.9, 1.5), hasard.randf_range(0.05, 0.1),
			Vector3(0, 0.4, 1.5), hasard.randf(), 0.0, 0.0, 1.2)
	return {"fumees": fumees, "braises": braises, "brins": brins}


func _montrer(grains: Dictionary) -> void:
	var feu := teintes({"teinte": "feu", "coeur": "coeur"})
	nuee(Nuees.FUMEE, Nuees.carre(), grains["fumees"], teintes({"teinte": "fumee", "lueur": "braise"}).merged({"boucle_s": 1.7, "braise": 0.8, "opacite": 0.6}))
	nuee(Nuees.ETINCELLES, Nuees.carre(), grains["braises"], feu.merged({"boucle_s": 1.3, "aspire": 1.0}))
	nuee(Nuees.ETINCELLES, Nuees.carre(), grains["brins"], {"teinte": Color(matiere["brin"]), "coeur": Color(matiere["brin"]), "boucle_s": 1.5, "aspire": 1.0, "couvre": 1.0})
	# La gorge qui se charge.
	var gorge := PackedFloat32Array()
	for i in 10:
		Nuees.grain(gorge, Vector3.ZERO, Vector3(hasard.randf_range(-1, 1), hasard.randf_range(-0.5, 1), hasard.randf_range(-1, 1)) * 0.8,
			i * 0.05, 0.5, hasard.randf_range(0.7, 1.2), Vector3(0, 0, hasard.randf_range(-2, 2)), hasard.randf(), 0.3)
	_bouche = nuee(Nuees.FEU, Nuees.carre(), gorge, feu.merged({"boucle_s": 0.5, "teinter": matiere["teinter"], "image_0": 2.0, "image_1": 10.0}))
	_lumiere = OmniLight3D.new()
	_lumiere.light_color = Color(matiere["feu"])
	_lumiere.omni_range = 16.0
	_lumiere.light_energy = 0.0
	add_child(_lumiere)


func _avancer(part: float) -> void:
	if _lumiere == null:
		return
	if age < 0.0:
		var bouche := _gueule()
		for nuage in _nuees:
			nuage.material_override.set_shader_parameter("but", bouche)
		_bouche.position = bouche
		_bouche.scale = Vector3.ONE
		_bouche.material_override.set_shader_parameter("force", smoothstep(0.35, 1.0, part))
		_lumiere.position = bouche
		_lumiere.light_energy = 2.2 * part * part
	else:
		_lumiere.position = Vector3(_lumiere.position.x, 3.0, _lumiere.position.z)
		_lumiere.light_energy = 5.0 * (1.0 - smoothstep(souffle_s, souffle_s + 0.7, age))


func _frapper() -> void:
	var bouche := _gueule()
	var devant := Vector2(dragon.avant().x, dragon.avant().z) if dragon.has_method("avant") else Vector2.DOWN
	var debut := Vector2(bouche.x, bouche.z).length()
	var ouvre := _demi_angle(devant) * 0.95
	var grossit := minf(0.21, 0.6 * tan(minf(ouvre, 1.2)))  # une zone étroite donne un jet étroit
	var jet := PackedFloat32Array()
	for i in int(fiche["jet"]):
		var sens := devant.rotated(hasard.randf_range(-ouvre, ouvre))
		var bout := _jusqu_au_bord(sens)
		var r := maxf(bout * (0.3 + 0.66 * sqrt(hasard.randf())), debut + 1.0)
		var vise := Vector3(sens.x * r, 0.0, sens.y * r)
		vise.y = sol(Vector2(vise.x, vise.z)) + 0.7
		var vol := arrive_s * maxf(r - debut, 1.0) / maxf(_portee - debut, 1.0)
		Nuees.grain(jet, bouche, (vise - bouche) / vol, hasard.randf() * souffle_s, vol * 1.08,
			1.1 + r * grossit, Vector3(0, 0, hasard.randf_range(-3, 3)), hasard.randf(), 0.15, hasard.randf())
	var roule := PackedFloat32Array()
	var essais := 0
	while roule.size() < int(fiche["roule"]) * Nuees.PAR_GRAIN and essais < 400:
		essais += 1
		var p := un_point()
		var taille := hasard.randf_range(2.0, 3.6)
		if _au_bord(Vector2(p.x, p.z)) < taille * 0.45:
			continue
		var dehors := Vector3(p.x, 0, p.z).normalized()
		Nuees.grain(roule, p + Vector3.UP * 0.5, dehors * 2.0 + Vector3.UP * hasard.randf_range(1.5, 4.0),
			arrive_s * loin(p) + hasard.randf() * 0.45, hasard.randf_range(0.45, 0.8), taille,
			Vector3(0, 1.0, hasard.randf_range(-2, 2)), hasard.randf(), 0.4, hasard.randf())
	var flammes := PackedFloat32Array()
	for i in int(fiche["flammes"]):
		var p := un_point()
		var naissance := arrive_s * loin(p) + hasard.randf() * 0.15
		Nuees.grain(flammes, p, Vector3.ZERO, naissance, souffle_s + float(fiche["traine_s"]) * hasard.randf() - naissance + 0.15,
			hasard.randf_range(2.6, 6.0), Vector3.ZERO, hasard.randf(), 0.0, 0.0, hasard.randf_range(0.8, 1.2))
	var panache := PackedFloat32Array()
	for i in int(fiche["panache"]):
		var p := un_point()
		Nuees.grain(panache, p + Vector3.UP * hasard.randf_range(0.5, 2.0), Vector3(0, hasard.randf_range(1.2, 3.2), 0),
			arrive_s * loin(p) + hasard.randf_range(0.2, 1.1), hasard.randf_range(1.8, 4.0), hasard.randf_range(1.8, 3.6),
			Vector3(0, 0.35, hasard.randf_range(-0.5, 0.5)), hasard.randf(), 0.9)
	var etincelles := PackedFloat32Array()
	for i in int(fiche["etincelles"]):
		var p := un_point()
		Nuees.grain(etincelles, p + Vector3.UP * 0.3, Vector3(hasard.randf_range(-1.5, 1.5), hasard.randf_range(2, 6), hasard.randf_range(-1.5, 1.5)),
			arrive_s * loin(p) + hasard.randf() * 1.2, hasard.randf_range(0.8, 2.4), hasard.randf_range(0.04, 0.1),
			Vector3(0.5, 0.8, 2.0), hasard.randf(), 0.0, 0.0, 1.4)
	var feu := teintes({"teinte": "feu", "coeur": "coeur"})
	var teinter := {"teinter": matiere["teinter"]}
	nuee_du_coup(Nuees.FUMEE, Nuees.carre(), panache, teintes({"teinte": "fumee", "lueur": "feu"}).merged({"braise": 0.9, "opacite": 0.62}))
	nuee_du_coup(Nuees.FLAMMES, Nuees.carre(), flammes, feu.merged(teinter))
	nuee_du_coup(Nuees.FEU, Nuees.carre(), roule, feu.merged(teinter).merged({"image_1": 13.0}))
	nuee_du_coup(Nuees.FEU, Nuees.carre(), jet, feu.merged(teinter).merged({"image_1": 11.0}))
	nuee_du_coup(Nuees.ETINCELLES, Nuees.carre(), etincelles, feu)
	_lumiere.position = Vector3(devant.x, 0.0, devant.y) * _portee * 0.45


func _demi_angle(devant: Vector2) -> float:
	var large := 0.0
	for p in _tour:
		if p.length() > 1.0:
			large = maxf(large, absf(devant.angle_to(p)))
	return large


# Dans cette direction, où s'arrête la zone (un mur la coupe).
func _jusqu_au_bord(sens: Vector2) -> float:
	var loin_ := 1.0
	for i in _tour.size():
		var croise: Variant = Geometry2D.segment_intersects_segment(sens * 0.5, sens * (_portee + 1.0), _tour[i], _tour[(i + 1) % _tour.size()])
		if croise != null:
			loin_ = maxf(loin_, croise.length())
	return loin_
