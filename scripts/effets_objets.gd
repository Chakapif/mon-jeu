extends RefCounted
## =============================================================================
## effets_objets.gd — Ce qu'on voit quand un objet lancé arrive
## =============================================================================
## Purement visuel : rien ici ne touche au jeu (voir effet_objet.gd). Système
## « beaux_sorts » actif : tout passe par scripts/effets_lances/effets_lances.gd. Sinon,
## les effets simples ci-dessous ; l'explosion de la bombe de feu est alors celle des
## sorts (explosion.gd). Particules de Godot sur le processeur : le rendu
## « compatibilité » les affiche toutes.

const GROUPE := "effets_objets"
const FUMEE := "res://assets/effets/buff_pickup_vfx_lite/textures/t_smokepuff.png"
const DUREE_ONDE := 0.45
const AU_SOL := Vector3(0.0, 0.1, 0.0)


## [param maximum] : effets à la fois ; au-delà, le plus ancien s'efface.
static func montrer(monde: Node3D, lancer: Dictionary, point: Vector3, maximum: int) -> void:
	var en_cours := monde.get_tree().get_nodes_in_group(GROUPE).filter(
		func(e: Node) -> bool: return not e.is_queued_for_deletion())
	while en_cours.size() >= maxi(maximum, 1):
		en_cours.pop_front().queue_free()
	var beaux := monde.get_tree().get_first_node_in_group("effets_lances")
	if beaux != null and beaux.montre(lancer["effet"]):
		beaux.montrer(monde, lancer, point, GROUPE)
		return
	var rayon: float = lancer["rayon"]
	var couleur := Color(str(lancer["couleur"]))
	match lancer["effet"]:
		"repousser":
			var racine := _racine(monde, point, DUREE_ONDE * 2.0)
			_onde(racine, rayon, couleur, 0.1, 1.0)
			_eclats(racine, couleur, rayon, 30)
		"attirer":
			var racine := _racine(monde, point, lancer["immobiliser_s"])
			_onde(racine, rayon, couleur, 1.0, 0.1)
			_onde(racine, rayon, couleur, 1.0, 0.1, DUREE_ONDE)
			_vers_le_centre(racine, couleur, rayon)
		"givre":
			var duree: float = lancer["ralentir_s"] + lancer["immobiliser_s"]
			var racine := _racine(monde, point, duree)
			_onde(racine, rayon, couleur, 0.1, 1.0)
			_eclats(racine, couleur, rayon, 40)
			_plaque(racine, rayon, couleur, duree)
		"fumee":
			_nuage(_racine(monde, point, lancer["duree_s"]), rayon, couleur, lancer["duree_s"])


static func _racine(monde: Node3D, point: Vector3, duree: float) -> Node3D:
	var racine := Node3D.new()
	racine.name = "EffetObjet"
	racine.add_to_group(GROUPE)
	monde.add_child(racine, true)
	racine.global_position = point + AU_SOL
	racine.reset_physics_interpolation()
	racine.create_tween().tween_callback(racine.queue_free).set_delay(duree)
	return racine


static func _matiere(couleur: Color) -> StandardMaterial3D:
	var matiere := StandardMaterial3D.new()
	matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	matiere.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	matiere.albedo_color = couleur
	return matiere


static func _forme(racine: Node3D, maillage: Mesh, matiere: Material) -> MeshInstance3D:
	var forme := MeshInstance3D.new()
	forme.mesh = maillage
	forme.material_override = matiere
	forme.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	racine.add_child(forme)
	return forme


# Un anneau au sol qui s'ouvre (choc) ou se referme (aimant).
static func _onde(racine: Node3D, rayon: float, couleur: Color, de: float, a: float, attente := 0.0) -> void:
	var anneau := TorusMesh.new()
	anneau.outer_radius = rayon
	anneau.inner_radius = rayon * 0.88
	var matiere := _matiere(Color(couleur, 0.0))
	var forme := _forme(racine, anneau, matiere)
	forme.scale = Vector3(de, 1.0, de)
	var trajet := racine.create_tween()
	trajet.tween_interval(attente)
	trajet.tween_property(matiere, "albedo_color:a", 0.9, 0.05)
	trajet.tween_property(forme, "scale", Vector3(a, 1.0, a), DUREE_ONDE).set_ease(Tween.EASE_OUT)
	trajet.parallel().tween_property(matiere, "albedo_color:a", 0.0, DUREE_ONDE).set_ease(Tween.EASE_IN)


# Le sol gelé, qui s'efface à la fin.
static func _plaque(racine: Node3D, rayon: float, couleur: Color, duree: float) -> void:
	var disque := CylinderMesh.new()
	disque.top_radius = rayon
	disque.bottom_radius = rayon
	disque.height = 0.05
	var matiere := _matiere(Color(couleur, 0.35))
	_forme(racine, disque, matiere)
	racine.create_tween().tween_property(matiere, "albedo_color:a", 0.0, 0.4).set_delay(maxf(duree - 0.4, 0.0))


static func _particules(racine: Node3D, maillage: Mesh, matiere: Material, nombre: int, vie: float) -> CPUParticles3D:
	var nuee := CPUParticles3D.new()
	nuee.mesh = maillage
	nuee.material_override = matiere
	nuee.amount = nombre
	nuee.lifetime = vie
	nuee.gravity = Vector3.ZERO
	nuee.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	racine.add_child(nuee)
	return nuee


static func _grain(cote: float) -> BoxMesh:
	var grain := BoxMesh.new()
	grain.size = Vector3.ONE * cote
	return grain


static func _eclats(racine: Node3D, couleur: Color, rayon: float, nombre: int) -> void:
	var nuee := _particules(racine, _grain(0.18), _matiere(Color(couleur, 0.9)), nombre, 0.4)
	nuee.one_shot = true
	nuee.explosiveness = 1.0
	nuee.direction = Vector3.UP
	nuee.spread = 85.0
	nuee.initial_velocity_min = rayon
	nuee.initial_velocity_max = rayon / nuee.lifetime
	nuee.scale_amount_min = 0.3


static func _vers_le_centre(racine: Node3D, couleur: Color, rayon: float) -> void:
	var nuee := _particules(racine, _grain(0.15), _matiere(Color(couleur, 0.8)), 40, 0.5)
	nuee.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	nuee.emission_ring_axis = Vector3.UP
	nuee.emission_ring_radius = rayon
	nuee.emission_ring_inner_radius = rayon * 0.5
	nuee.emission_ring_height = 1.0
	nuee.radial_accel_min = -rayon * 6.0
	nuee.radial_accel_max = -rayon * 6.0
	nuee.scale_amount_min = 0.4


static func _nuage(racine: Node3D, rayon: float, couleur: Color, duree: float) -> void:
	var matiere := _matiere(Color.WHITE)
	matiere.vertex_color_use_as_albedo = true
	matiere.albedo_texture = load(FUMEE)
	matiere.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	matiere.billboard_keep_scale = true
	var bouffee := QuadMesh.new()
	bouffee.size = Vector2.ONE * rayon * 0.8
	var nuee := _particules(racine, bouffee, matiere, 36, 1.5)
	nuee.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	nuee.emission_sphere_radius = rayon * 0.6
	nuee.direction = Vector3.UP
	nuee.initial_velocity_min = 0.3
	nuee.initial_velocity_max = 0.9
	nuee.explosiveness = 0.3
	nuee.angle_max = 360.0
	nuee.scale_amount_min = 0.7
	nuee.scale_amount_max = 1.3
	var voile := Gradient.new()
	voile.colors = [Color(couleur, 0.0), Color(couleur, 0.75), Color(couleur, 0.0)]
	voile.offsets = [0.0, 0.3, 1.0]
	nuee.color_ramp = voile
	racine.create_tween().tween_callback(func() -> void: nuee.emitting = false) \
		.set_delay(maxf(duree - nuee.lifetime, 0.1))
