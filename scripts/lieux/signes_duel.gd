extends Node3D
## =============================================================================
## signes_duel.gd — Ce que le sol dit pendant qu'un coup du duelliste est levé
## =============================================================================
##     var signe := Signes.esquiver(carte, coup, pied, sens)   le bord exact, en braise déchirée
##     var signe := Signes.parer(carte, heros, d_ou)           une lumière d'or monte sous le héros
##     signe.suivre(part)                                      à chaque image, de 0 à 1
##     signe.accompagner(heros, part)                          la même, pour la lumière
##     signe.lacher(carte, il_frappe)                          le coup est tombé, ou annulé
## Avec les zones en relief du jeu (scenes/effets_zone/), ce sont elles qu'on voit. Sans
## elles, ce fichier en dessine une version sobre : même bord, mêmes couleurs, pas de relief.

const EFFET := "res://scenes/effets_zone/annonce.tscn"
const EFFET_ZONE := "res://scripts/effets_zone/effet_zone.gd"
const TRAIT := preload("res://scripts/lieux/signe_duel.gdshader")
const Calques := preload("res://scripts/calques.gd")
const GRAIN := preload("res://assets/effets/particules/circle_05.png")
const BRAISE := Color("d8561c")
const OR := Color("f2cf90")
const PARER_M := 1.7       # la lumière autour de celui qui doit parer
const LARGE_M := 0.16
const PAS_M := 0.35
const AU_SOL := 0.05
const RAIS_M := 2.4
const EFFACE_S := 0.35

var _matieres: Array[ShaderMaterial] = []
var _grains: CPUParticles3D
var _lampe: OmniLight3D


static func esquiver(carte: Node3D, coup: Dictionary, pied: Vector3, sens: Vector3) -> Node3D:
	if ResourceLoader.exists(EFFET):
		var outil := load(EFFET_ZONE) as GDScript
		var effet: Node3D = (load(EFFET) as PackedScene).instantiate()
		effet.boss = "pierre"
		effet.geste = "esquiver"
		effet.relief = outil.relief_du_monde(carte, Calques.DECOR)
		carte.add_child(effet)
		var zone: Array
		match coup["forme"]:
			"bande": zone = outil.bande(Vector3.ZERO, sens, float(coup["largeur_m"]), float(coup["portee_m"]))
			"rond": zone = outil.rond(float(coup["portee_m"]))
			_: zone = outil.cone(Vector3.ZERO, sens, float(coup["demi_angle_deg"]) * 2.0, float(coup["portee_m"]))
		effet.annoncer(Transform3D(Basis.IDENTITY, pied), zone[0], zone[1], pied)
		return effet
	var signe: Node3D = (load("res://scripts/lieux/signes_duel.gd") as GDScript).new()
	carte.add_child(signe)
	signe.global_position = pied
	signe._tracer(contour(coup, sens), true, BRAISE, false)
	return signe


static func parer(carte: Node3D, heros: Node3D, depuis: Vector3) -> Node3D:
	if ResourceLoader.exists(EFFET):
		return (load("res://scripts/effets_zone/annonce.gd") as GDScript).sous(carte, "pierre", heros, depuis)
	var signe: Node3D = (load("res://scripts/lieux/signes_duel.gd") as GDScript).new()
	carte.add_child(signe)
	signe.global_position = heros.global_position
	signe._tracer(contour({"forme": "rond", "portee_m": PARER_M}, Vector3.FORWARD), false, OR, true)
	signe._eclairer()
	return signe


## Le tour de la zone d'un coup, à plat autour de celui qui frappe.
static func contour(coup: Dictionary, sens: Vector3) -> PackedVector3Array:
	var points := PackedVector3Array()
	var portee := float(coup["portee_m"])
	match coup["forme"]:
		"bande":
			var cote := sens.cross(Vector3.UP).normalized() * float(coup["largeur_m"]) / 2.0
			points = PackedVector3Array([-cote, cote, cote + sens * portee, -cote + sens * portee])
		"rond":
			for i in 40:
				points.append(Vector3.FORWARD.rotated(Vector3.UP, i * TAU / 40.0) * portee)
		_:
			var demi := deg_to_rad(float(coup["demi_angle_deg"]))
			points.append(Vector3.ZERO)
			for i in 17:
				points.append(sens.rotated(Vector3.UP, lerpf(-demi, demi, i / 16.0)) * portee)
	return points


func suivre(part: float) -> void:
	for matiere in _matieres:
		matiere.set_shader_parameter("part", part)
	if _lampe != null:
		_lampe.light_energy = 1.6 * smoothstep(0.0, 0.3, part)


## Elle reste au sol, même s'il saute.
func accompagner(cible: Node3D, part: float) -> void:
	var ici := cible.global_position
	if cible is CharacterBody3D and not cible.is_on_floor():
		ici.y = global_position.y
	global_position = ici
	suivre(part)


func lacher(_carte: Node3D, il_frappe := true) -> void:
	if _grains != null:
		_grains.emitting = false
	var fondu := create_tween().set_parallel()
	for matiere in _matieres:
		if il_frappe:
			matiere.set_shader_parameter("part", 1.0)
		fondu.tween_property(matiere, "shader_parameter/reste", 0.0, EFFACE_S if il_frappe else 0.15)
	if _lampe != null:
		fondu.tween_property(_lampe, "light_energy", 0.0, EFFACE_S)
	fondu.chain().tween_interval(0.6)
	fondu.chain().tween_callback(queue_free)


# --- Le dessin sobre -----------------------------------------------------------------

# Un ruban le long du bord, posé sur le vrai sol ; avec [param rais], une lumière en monte.
func _tracer(tour: PackedVector3Array, suit_le_sol: bool, couleur: Color, rais: bool) -> void:
	var fin := PackedVector3Array()
	for i in tour.size():
		var de := tour[i]
		var a := tour[(i + 1) % tour.size()]
		var parts := maxi(ceili(de.distance_to(a) / PAS_M), 1)
		for k in parts:
			fin.append(de.lerp(a, float(k) / parts))
	var milieu := Vector3.ZERO
	for point in fin:
		milieu += point / fin.size()
	var sol := SurfaceTool.new()
	var rideau := SurfaceTool.new()
	sol.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	rideau.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	var long := 0.0
	for i in fin.size() + 1:
		var ici := fin[i % fin.size()]
		if i > 0:
			long += ici.distance_to(fin[i - 1])
		var dedans := ici + (milieu - ici).normalized() * LARGE_M
		if suit_le_sol:
			ici.y = _sol(ici)
			dedans.y = _sol(dedans)
		for bout: Array in [[ici, 0.0], [dedans, 1.0]]:
			sol.set_uv(Vector2(long, bout[1]))
			sol.add_vertex(bout[0] + Vector3.UP * AU_SOL)
		for bout: Array in [[0.0, 0.0], [RAIS_M, 1.0]]:
			rideau.set_uv(Vector2(long, bout[1]))
			rideau.add_vertex(ici * (1.0 - 0.12 * bout[1]) + Vector3.UP * (AU_SOL + bout[0]))
	_montrer(sol.commit(), couleur, 0)
	if rais:
		_montrer(rideau.commit(), couleur, 1)


func _montrer(forme: Mesh, couleur: Color, allure: int) -> void:
	var matiere := ShaderMaterial.new()
	matiere.shader = TRAIT
	matiere.set_shader_parameter("couleur", couleur)
	matiere.set_shader_parameter("allure", allure)
	matiere.set_shader_parameter("doux", couleur == OR)
	matiere.set_shader_parameter("reste", 1.0)
	_matieres.append(matiere)
	var image := MeshInstance3D.new()
	image.mesh = forme
	image.material_override = matiere
	image.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(image)


# La poussière d'or, et la vraie lumière qui éclaire la pierre.
func _eclairer() -> void:
	var matiere := StandardMaterial3D.new()
	matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	matiere.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	matiere.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	matiere.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	matiere.albedo_texture = GRAIN
	matiere.albedo_color = Color(OR, 0.8)
	var grain := QuadMesh.new()
	grain.size = Vector2.ONE * 0.05
	grain.material = matiere
	_grains = CPUParticles3D.new()
	_grains.mesh = grain
	_grains.amount = 44
	_grains.lifetime = 1.1
	_grains.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_grains.emission_sphere_radius = PARER_M * 0.9
	_grains.gravity = Vector3.ZERO
	_grains.direction = Vector3.UP
	_grains.spread = 8.0
	_grains.initial_velocity_min = 1.0
	_grains.initial_velocity_max = 2.4
	_grains.scale_amount_min = 0.4
	_grains.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_grains)
	_lampe = OmniLight3D.new()
	_lampe.light_color = OR
	_lampe.light_energy = 0.0
	_lampe.omni_range = 5.0
	_lampe.position.y = 0.6
	add_child(_lampe)


func _sol(point: Vector3) -> float:
	var ici := global_position + point
	var exclus: Array[RID] = []  # le héros est sur le calque du décor
	for joueur: CollisionObject3D in get_tree().get_nodes_in_group("joueur"):
		exclus.append(joueur.get_rid())
	var rayon := PhysicsRayQueryParameters3D.create(ici + Vector3.UP * 2.0, ici + Vector3.DOWN * 5.0, Calques.DECOR, exclus)
	var touche := get_world_3d().direct_space_state.intersect_ray(rayon)
	return point.y if touche.is_empty() else touche["position"].y - global_position.y
