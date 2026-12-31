extends MultiMeshInstance3D
## =============================================================================
## fil.gd — Le fil que le héros déroule dans le labyrinthe
## =============================================================================
## Une suite de points au sol, du plus ancien au plus récent. Il a une longueur : au-delà,
## le bout le plus ancien se détache et suit. Revenir près d'un ancien point le rembobine
## jusque-là. Un fil par héros.
##
##     fil.nouer(point)        où il est attaché
##     fil.suivre(point)       à chaque image, où est le héros (x, z du monde)
##     fil.cases(murs)         les cases qu'il traverse : leurs murs ne bougent pas

const EPAISSEUR := 0.022
const MOU := 1.2              # m de détour avant qu'il se rembobine

var points := PackedVector2Array()
var _pas: float
var _reprend: float
var _maximum: int             # points
var _sol: Callable
var _detache := false  # le bout le plus ancien a quitté la porte


func _noter(texte: String) -> void:
	var debug: Node = get_node_or_null("/root/Debug") if is_inside_tree() else null
	if debug != null:
		debug.noter("labyrinthe", texte)


func preparer(reglages: Dictionary, hauteur_du_sol: Callable) -> void:
	_pas = reglages["pas_m"]
	_reprend = reglages["reprend_m"]
	_maximum = int(float(reglages["long_m"]) / _pas) + 1
	_sol = hauteur_du_sol
	var brin := CylinderMesh.new()
	brin.top_radius = EPAISSEUR
	brin.bottom_radius = EPAISSEUR
	brin.height = 1.0
	brin.radial_segments = 5
	brin.rings = 0
	brin.cap_top = false
	brin.cap_bottom = false
	var laine := StandardMaterial3D.new()
	laine.albedo_color = Color(0.62, 0.02, 0.025)
	laine.roughness = 0.9
	laine.emission_enabled = true
	laine.emission = Color(0.75, 0.03, 0.03)
	laine.emission_energy_multiplier = 0.3
	brin.material = laine
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = brin
	multimesh.instance_count = _maximum
	multimesh.visible_instance_count = 0
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb = AABB(Vector3(-200, -20, -200), Vector3(400, 80, 400))


func noue() -> bool:
	return not points.is_empty()


func nouer(ou: Vector2) -> void:
	_detache = false
	points = PackedVector2Array([ou])
	_dessiner()


func couper() -> void:
	points.clear()
	_dessiner()


func longueur() -> float:
	return maxi(points.size() - 1, 0) * _pas


func suivre(ici: Vector2) -> void:
	if not noue():
		return
	var change := false
	# Il repasse sur son fil : le détour fait depuis ce point se rembobine.
	for i in points.size():
		var droit := points[i].distance_to(ici)
		if droit < _reprend and (points.size() - 1 - i) * _pas > droit + MOU:
			_noter("le fil se rembobine de %.0f m, en (%.1f, %.1f)" % [(points.size() - 1 - i) * _pas, ici.x, ici.y])
			points.resize(i + 1)
			change = true
			break
	while points[-1].distance_to(ici) >= _pas:
		points.append(points[-1].move_toward(ici, _pas))
		change = true
	if points.size() > _maximum:
		points = points.slice(points.size() - _maximum)
		if not _detache:
			_noter("le fil se détache de la porte : %.0f m déroulés, en (%.1f, %.1f)" % [longueur(), ici.x, ici.y])
		_detache = true
	if change:
		_dessiner()


func cases(murs: Node3D) -> Dictionary:
	var trouvees := {}
	for p in points:
		var case: int = murs.case_de(p.x, p.y)
		if case >= 0:
			trouvees[case] = true
	return trouvees


func _dessiner() -> void:
	multimesh.visible_instance_count = maxi(points.size() - 1, 0)
	for i in points.size() - 1:
		var a := _pose(i)
		var b := _pose(i + 1)
		var axe := b - a
		var long := maxf(axe.length(), 0.001)
		axe /= long
		var cote := axe.cross(Vector3.UP).normalized()
		multimesh.set_instance_transform(i, Transform3D(Basis(cote, axe * long * 1.04, cote.cross(axe)), (a + b) / 2.0))


# Un fil lâche ne tombe pas droit : il ondule, sans que ses anciens points bougent.
func _pose(i: int) -> Vector3:
	var p := points[i]
	var q := p + Vector2(sin(p.y * 1.9 + p.x * 0.7), sin(p.x * 1.7 - p.y * 0.6)) * 0.14
	return Vector3(q.x, float(_sol.call(q.x, q.y)) + 0.04, q.y)
