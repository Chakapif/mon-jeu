extends Node3D
## =============================================================================
## mort_du_chef.gd — Comment tombe le chef de la dernière vague du siège
## =============================================================================
##     MortDuChef.jouer(self, chef, "armure")
## Le corps du modèle est caché, ce qui en reste est posé sur la carte :
##   armure  la fumée bleue de son casque s'échappe d'un coup, puis l'armure, vide, tombe
##           en morceaux avec les os (effets_os.gd) ;
##   roche   il éclate en rochers.

const EffetsOs := preload("res://scripts/effets_os.gd")
const FUMEE := preload("res://assets/effets/particules/smoke_07.png")
const BLEU := Color(0.35, 0.65, 1.0, 0.55)
const FUMEE_S := 0.7         # la fumée sort seule, avant que l'armure tombe
const HAUT_DU_CASQUE := 2.3  # m, pour un modèle sans fumée à lui
const SA_FUMEE := "FumeeDuCasque"  # accrochée à sa tête (fumee_du_casque.gd)
const ECLATS := 14
const ROCHE := Color(0.16, 0.14, 0.13)
const RESTE_S := 8.0


static func jouer(parent: Node, chef: Node3D, mort: String) -> void:
	var scene: Node3D = (load("res://scripts/mort_du_chef.gd") as GDScript).new()
	scene.name = "MortDuChef"
	parent.add_child(scene, true)
	scene.global_position = chef.global_position
	scene.get_tree().create_timer(RESTE_S, false).timeout.connect(scene.queue_free)
	if mort == "armure":
		scene._liberer_la_fumee(chef.find_child(SA_FUMEE, true, false) as Node3D)
		var suite := scene.create_tween()
		suite.tween_interval(FUMEE_S)
		suite.tween_callback(scene._vider_l_armure.bind(chef))
	else:
		scene._eclater()
		chef.modele_racine.visible = false


# [param d_ou] : la fumée de ses yeux, où que soit sa tête. null : à hauteur de casque.
func _liberer_la_fumee(d_ou: Node3D) -> void:
	var matiere := StandardMaterial3D.new()
	matiere.albedo_texture = FUMEE
	matiere.vertex_color_use_as_albedo = true
	matiere.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	matiere.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	matiere.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	var carre := QuadMesh.new()
	carre.size = Vector2.ONE * 1.1
	carre.material = matiere
	var fumee := CPUParticles3D.new()
	fumee.name = "Fumee"
	fumee.mesh = carre
	fumee.amount = 48
	fumee.lifetime = 1.8
	fumee.one_shot = true
	fumee.explosiveness = 0.85
	fumee.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	fumee.emission_sphere_radius = 0.25
	fumee.direction = Vector3.UP
	fumee.spread = 40.0
	fumee.gravity = Vector3.UP * 1.5
	fumee.initial_velocity_min = 2.0
	fumee.initial_velocity_max = 6.0
	fumee.damping_min = 2.0
	fumee.damping_max = 3.0
	fumee.angle_max = 360.0
	fumee.angular_velocity_min = -60.0
	fumee.angular_velocity_max = 60.0
	var grossit := Curve.new()
	grossit.add_point(Vector2(0.0, 0.35))
	grossit.add_point(Vector2(1.0, 1.0))
	fumee.scale_amount_curve = grossit
	var s_efface := Gradient.new()
	s_efface.set_color(0, BLEU)
	s_efface.set_color(1, Color(BLEU, 0.0))
	fumee.color_ramp = s_efface
	fumee.position.y = HAUT_DU_CASQUE
	add_child(fumee)
	if d_ou != null:
		fumee.global_position = d_ou.global_position + Vector3.UP * 0.2
	fumee.emitting = true


# Sans type : la carte a pu être quittée entre-temps.
func _vider_l_armure(chef) -> void:
	if is_instance_valid(chef) and chef.is_inside_tree():
		EffetsOs.pour(chef).exploser(chef, Vector3.ZERO)
		chef.modele_racine.visible = false


func _eclater() -> void:
	var matiere := StandardMaterial3D.new()
	matiere.albedo_color = ROCHE
	matiere.roughness = 1.0
	for i in ECLATS:
		var eclat := MeshInstance3D.new()
		var bloc := BoxMesh.new()
		bloc.size = Vector3(randf_range(0.2, 0.7), randf_range(0.2, 0.6), randf_range(0.2, 0.7))
		bloc.material = matiere
		eclat.mesh = bloc
		add_child(eclat)
		var debut := Vector3.UP * 1.5
		var angle := TAU * i / ECLATS
		var loin := Vector3(cos(angle), 0.0, sin(angle)) * randf_range(3.0, 7.0)
		var haut := randf_range(2.0, 4.5)
		eclat.position = debut
		var vol := eclat.create_tween()
		vol.tween_method(func(t: float) -> void:
			eclat.position = debut.lerp(loin, t) + Vector3.UP * sin(t * PI) * haut
			eclat.rotation = Vector3(t * 7.0, t * 5.0, 0.0), 0.0, 1.0, randf_range(0.6, 0.9))
		vol.tween_interval(5.5)
		vol.tween_property(eclat, "scale", Vector3.ONE * 0.01, 1.0)
