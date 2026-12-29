extends Node3D
## =============================================================================
## charge.gd — Le sort qui grandit dans la main pendant l'incantation
## =============================================================================
## Suit la main (position seulement : le modèle du héros a sa propre échelle).

const EXTINCTION := 0.35

var _beaux: Node
var _porteur: Node3D
var _lampe: OmniLight3D
var _reglages := {}
var _corps := Node3D.new()       # ce qui grandit
var _emetteurs: Array[CPUParticles3D] = []
var _part := 0.0
var _temps := 0.0
var _reste := -1.0


func preparer(beaux: Node, porteur: Node3D, genre: String, camp: String) -> void:
	_beaux = beaux
	_porteur = porteur
	_reglages = beaux.reglages[genre]["charge"]
	name = "Charge"
	add_to_group(beaux.GROUPE_EFFETS)
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	top_level = true
	porteur.get_parent().add_child(self, true)
	global_position = beaux.main_de(porteur)
	add_child(_corps)
	if genre == "feu":
		_emetteurs.append(beaux.particules(_corps, beaux.matiere("boule", "feu", camp, 0.45, 1.8), {
			"amount": 5, "lifetime": 0.6, "local_coords": true, "angle_max": 360.0,
			"anim_offset_max": 1.0, "angular_velocity_max": 80.0, "preprocess": 0.4,
			"scale_amount_min": 0.85, "scale_amount_max": 1.1}))
		_emetteurs.append(beaux.particules(_corps, beaux.matiere("flamme", "feu", camp, 0.3, 1.5), {
			"amount": 7, "lifetime": 0.5, "local_coords": true, "direction": Vector3.UP, "spread": 20.0,
			"initial_velocity_min": 0.5, "initial_velocity_max": 1.0, "anim_offset_max": 1.0,
			"scale_amount_min": 0.7, "scale_amount_max": 1.1}, "flamme"))
	else:
		var arcs = beaux.ArcsCorps.new()
		arcs.preparer(_corps, beaux.palette_arcs(camp), INF, 0.5)
		_corps.add_child(arcs)
	_emetteurs.append(beaux.particules(_corps, beaux.matiere("halo", genre, camp, 0.0,
		0.7 if genre == "feu" else 1.1), {"amount": 1, "lifetime": 1.0, "local_coords": true,
		"preprocess": 0.5, "scale_amount_min": 1.7, "scale_amount_max": 1.7}))
	# Des étincelles aspirées vers la main.
	_emetteurs.append(beaux.particules(self, beaux.matiere_trait(genre, camp), {
		"amount": 14, "lifetime": 0.45, "local_coords": true,
		"emission_shape": CPUParticles3D.EMISSION_SHAPE_SPHERE_SURFACE, "emission_sphere_radius": 0.75,
		"radial_accel_min": -9.0, "radial_accel_max": -6.0, "scale_amount_min": 0.3,
		"scale_amount_max": 0.6}, "eteint", false, Vector2(0.03, 0.22)))
	_lampe = beaux.lampe(self, genre, camp, _reglages["portee_lumiere"])
	avancer(0.0)


## [param part] : avancement de l'incantation, de 0 à 1.
func avancer(part: float) -> void:
	_part = part
	var doux := 1.0 - (1.0 - part) * (1.0 - part)
	_corps.scale = Vector3.ONE * lerpf(_reglages["taille_debut"], _reglages["taille_fin"], doux)


## [param lancee] : le sort est parti ; sinon l'incantation est annulée.
func finir(lancee: bool) -> void:
	if _reste >= 0.0:
		return
	_reste = EXTINCTION
	for p in _emetteurs:
		p.emitting = false
	if lancee:
		_corps.visible = false


func _process(delta: float) -> void:
	_temps += delta
	if is_instance_valid(_porteur) and _porteur.is_inside_tree():
		global_position = _beaux.main_de(_porteur)
	var force: float = _reglages["lumiere"] * _part * (0.9 + 0.08 * sin(_temps * 11.0) + 0.05 * sin(_temps * 27.0))
	if _reste >= 0.0:
		_reste -= delta
		var vie := maxf(_reste / EXTINCTION, 0.0)
		force *= vie
		_corps.scale *= 1.0 - minf(delta * 6.0, 0.9)
		if _reste < 0.0:
			queue_free()
	if is_instance_valid(_lampe):
		_lampe.light_energy = force
