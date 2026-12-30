extends Node3D
## pierre_de_la_cour.gd — Une pierre levée qu'on peut arracher.
## tomber(vers) : de la pose où elle est, elle bascule de ce côté, s'enfonce dans la neige
## et ne barre plus rien.

const Feu := preload("res://scripts/mondes/feu.gd")
const BASCULE := 0.7   # s
const ENFONCE := 0.55  # m : couchée, il n'en dépasse qu'un dos de pierre

var debout := true


func tomber(vers: Vector3) -> void:
	if not debout:
		return
	debout = false
	for forme: CollisionShape3D in find_children("*", "CollisionShape3D", true, false):
		forme.set_deferred("disabled", true)
	var sens := (vers * Vector3(1, 0, 1)).normalized()
	if sens == Vector3.ZERO:
		sens = Vector3.BACK
	get_node("/root/Sons").jouer("rocher_casse", global_position)
	get_node("/root/Debug").noter("gnipa", "la pierre %s tombe en (%.1f, %.1f, %.1f), vers (%.2f, %.2f)" % [name, global_position.x, global_position.y, global_position.z, sens.x, sens.z])
	var debut := global_basis
	var haut := debut.y.normalized()
	var couchee := (sens + Vector3.UP * 0.06).normalized()
	var axe := haut.cross(couchee).normalized()
	var angle := haut.angle_to(couchee)
	var chute := create_tween()
	chute.tween_method(func(part: float) -> void: global_basis = Basis(axe, part * angle) * debut, 0.0, 1.0, BASCULE) \
		.set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	chute.tween_callback(_soulever_la_neige.bind(global_position + sens * 2.5))
	chute.tween_property(self, "position:y", position.y - ENFONCE, 0.5)


func _soulever_la_neige(ou: Vector3) -> void:
	var neige := CPUParticles3D.new()
	var flocon := QuadMesh.new()
	flocon.size = Vector2.ONE * 0.3
	var matiere := StandardMaterial3D.new()
	matiere.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	matiere.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	matiere.albedo_color = Color(0.86, 0.92, 1.0, 0.7)
	matiere.albedo_texture = Feu.lueur()
	flocon.material = matiere
	neige.mesh = flocon
	neige.amount = 120
	neige.lifetime = 1.1
	neige.one_shot = true
	neige.explosiveness = 0.95
	neige.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	neige.emission_sphere_radius = 1.6
	neige.direction = Vector3.UP
	neige.spread = 75.0
	neige.initial_velocity_min = 1.5
	neige.initial_velocity_max = 5.0
	neige.gravity = Vector3(0, -6, 0)
	neige.finished.connect(neige.queue_free)
	get_parent().add_child(neige)
	neige.global_position = ou
	neige.emitting = true
