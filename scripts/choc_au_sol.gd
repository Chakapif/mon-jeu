extends RefCounted
## Le marteau frappe la terre : une couronne de poussière basse, vite retombée, et des
## éclats de pierre. Un effet seulement, il ne touche personne.
## Particules de Godot et images de fumée déjà dans le jeu (assets/effets/particules).

const PARTICULE_DOUCE := preload("res://scripts/particule_douce.gdshader")
const FUMEES := [
	preload("res://assets/effets/particules/smoke_01.png"),
	preload("res://assets/effets/particules/smoke_02.png"),
]
const TERRE := Color(0.40, 0.35, 0.29)
const PIERRE := Color(0.27, 0.25, 0.23)


## [param centre] : au sol, là où l'arme tombe. La poussière s'arrête à [param rayon] mètres.
static func lancer(parent: Node, centre: Vector3, rayon: float) -> Node3D:
	var choc := Node3D.new()
	choc.name = "ChocAuSol"
	parent.add_child(choc)
	choc.global_position = centre
	for image: Texture2D in FUMEES:
		choc.add_child(_poussiere(image, rayon))
	var eclats := _eclats(rayon)
	choc.add_child(eclats)
	eclats.finished.connect(choc.queue_free)  # les éclats durent le plus longtemps
	return choc


static func _poussiere(image: Texture2D, rayon: float) -> CPUParticles3D:
	var matiere := ShaderMaterial.new()
	matiere.shader = PARTICULE_DOUCE
	matiere.set_shader_parameter("image", image)
	var bouffee := QuadMesh.new()
	bouffee.size = Vector2.ONE * rayon * 0.55
	bouffee.material = matiere
	var nuage := _un_tir(bouffee, 14, 0.9)
	nuage.position.y = 0.2
	# À plat, tout autour : elle part vite, freine, et s'arrête au bord de la zone.
	nuage.direction = Vector3.RIGHT
	nuage.spread = 180.0
	nuage.flatness = 0.92
	nuage.initial_velocity_min = rayon * 1.4
	nuage.initial_velocity_max = rayon * 2.4
	nuage.damping_min = rayon * 2.8
	nuage.damping_max = rayon * 3.2
	nuage.gravity = Vector3(0.0, 0.3, 0.0)
	nuage.angle_max = 360.0
	var gonfle := Curve.new()
	gonfle.add_point(Vector2(0.0, 0.35))
	gonfle.add_point(Vector2(1.0, 1.0))
	nuage.scale_amount_curve = gonfle
	var teinte := Gradient.new()
	teinte.set_color(0, Color(TERRE, 0.55))
	teinte.set_color(1, Color(TERRE, 0.0))
	nuage.color_ramp = teinte
	return nuage


static func _eclats(rayon: float) -> CPUParticles3D:
	var matiere := StandardMaterial3D.new()
	matiere.albedo_color = PIERRE
	matiere.roughness = 1.0
	var eclat := PrismMesh.new()
	eclat.size = Vector3(0.09, 0.06, 0.07)
	eclat.material = matiere
	var gerbe := _un_tir(eclat, 16, 1.0)
	gerbe.direction = Vector3.UP
	gerbe.spread = 60.0
	gerbe.initial_velocity_min = rayon
	gerbe.initial_velocity_max = rayon * 2.2
	gerbe.gravity = Vector3(0.0, -12.0, 0.0)
	gerbe.angle_max = 360.0
	gerbe.scale_amount_min = 0.4
	return gerbe


static func _un_tir(forme: Mesh, nombre: int, duree: float) -> CPUParticles3D:
	var effet := CPUParticles3D.new()
	effet.one_shot = true
	effet.explosiveness = 0.95
	effet.amount = nombre
	effet.lifetime = duree
	effet.mesh = forme
	effet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return effet
