extends MeshInstance3D
## =============================================================================
## sillage.gd — L'air que l'arme déplace pendant un coup
## =============================================================================
## Suit l'arme tenue en main (« Equipement_arme », butin_joueur.gd) : un ruban entre sa
## garde et sa pointe, là où elles viennent de passer. Il se libère tout seul.
## Purement visuel. Posé par signes_coups.gd.

const LISSAGE := 8  # morceaux entre deux images : la pointe y fait parfois plus de 2 m

var _arme: Node3D
var _garde := Vector3.ZERO   # dans le repère de l'arme
var _pointe := Vector3.ZERO
var _reste := 0.0            # secondes de geste
var _garde_s := 0.12         # combien de temps un passage se voit
var _vite := Vector2(22.0, 44.0)  # m/s : invisible en dessous, entier au-dessus
var _passages: Array[Dictionary] = []


## Commence à suivre [param arme] pendant [param secondes]. Renvoie faux si elle n'a pas
## de lame à suivre (rien en main, ou trop courte).
func suivre(arme: Node3D, secondes: float, r: Dictionary, avec: ShaderMaterial) -> bool:
	var boite := _boite(arme)
	var axe := boite.size.max_axis_index()
	if boite.size[axe] < float(r["lame_min_m"]):
		return false
	_arme = arme
	_reste = secondes
	_garde_s = r["garde_s"]
	_vite = Vector2(r["vitesse"][0], r["vitesse"][1])
	_garde = boite.get_center()
	_pointe = _garde
	# La pointe est le bout le plus loin de la main.
	var loin := boite.end[axe] if absf(boite.end[axe]) > absf(boite.position[axe]) else boite.position[axe]
	_pointe[axe] = loin
	_garde[axe] = loin * 0.25
	mesh = ImmediateMesh.new()
	material_override = avec
	avec.set_shader_parameter("hasard", randf())
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	top_level = true
	global_transform = Transform3D.IDENTITY
	extra_cull_margin = 4.0
	return true


## Un autre geste commence : ce qui est passé finit de s'effacer.
func finir() -> void:
	_reste = 0.0


func _process(delta: float) -> void:
	_reste -= delta
	for p in _passages:
		p["age"] += delta
	while not _passages.is_empty() and _passages[0]["age"] > _garde_s:
		_passages.pop_front()
	if _reste > 0.0 and is_instance_valid(_arme) and _arme.is_inside_tree():
		_noter(delta)
	elif _passages.is_empty():
		queue_free()
		return
	_dessiner()


func _noter(delta: float) -> void:
	var ou := _arme.global_transform
	var pointe := ou * _pointe
	var force := 0.0
	if not _passages.is_empty():
		force = smoothstep(_vite.x, _vite.y, pointe.distance_to(_passages[-1]["pointe"]) / maxf(delta, 0.001))
	_passages.append({"age": 0.0, "ou": ou, "pointe": pointe, "force": force})


func _dessiner() -> void:
	var ruban := mesh as ImmediateMesh
	ruban.clear_surfaces()
	if _passages.size() < 3 or not _passages.any(func(p: Dictionary) -> bool: return p["force"] > 0.02):
		return
	ruban.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	var dernier := _passages.size() - 1
	for i in dernier:
		var avant: Dictionary = _passages[maxi(i - 1, 0)]
		var a: Dictionary = _passages[i]
		var b: Dictionary = _passages[i + 1]
		var apres: Dictionary = _passages[mini(i + 2, dernier)]
		for n in LISSAGE + (1 if i == dernier - 1 else 0):
			var t := float(n) / LISSAGE
			var age := lerpf(a["age"], b["age"], t) / _garde_s
			var teinte := Color(1.0, 1.0, 1.0, lerpf(a["force"], b["force"], t))
			# La lame tourne autour de la main : entre deux images, l'arc reste rond.
			var ici: Transform3D = (a["ou"] as Transform3D).interpolate_with(b["ou"], t)
			ici.origin = (a["ou"].origin as Vector3).cubic_interpolate(b["ou"].origin, avant["ou"].origin, apres["ou"].origin, t)
			for bout in 2:
				ruban.surface_set_color(teinte)
				ruban.surface_set_uv(Vector2(age, bout))
				ruban.surface_add_vertex(ici * (_garde if bout == 0 else _pointe))
	ruban.surface_end()


# La place que prend le modèle, dans le repère de l'attache.
static func _boite(arme: Node3D) -> AABB:
	var tout := AABB()
	var vide := true
	for piece: MeshInstance3D in arme.find_children("*", "MeshInstance3D", true, false):
		if piece.mesh == null or not piece.visible:
			continue
		var ou := Transform3D.IDENTITY
		var n: Node = piece
		while n != arme and n is Node3D:
			ou = (n as Node3D).transform * ou
			n = n.get_parent()
		var sienne := ou * piece.mesh.get_aabb()
		tout = sienne if vide else tout.merge(sienne)
		vide = false
	return tout
