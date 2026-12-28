extends Node3D
## =============================================================================
## esprit_vent.gd — L'Esprit du vent rattrape celui qui tombe et le remonte
## =============================================================================
## Une silhouette de vent et de feuilles, sous les îlots. Elle prend le joueur là
## où il est, avec l'élan qu'il a, le laisse tomber un instant, puis le remonte en
## tournant jusqu'à son îlot. Ce que ça coûte (vie, secondes, voix) est à
## Punitions ; ici, seulement le voyage.

signal repose(joueur: Node3D)

const Courant := preload("res://scripts/boss_final/air/courant_air.gd")
const PART_DE_CHUTE := 0.3   # du voyage : il tombe encore
const GRAVITE := 14.0
const PROFONDEUR := 16.0     # il ne descend pas plus bas

## (joueur) -> l'endroit où le reposer, dans le monde, relu jusqu'au bout.
var retour: Callable

var _portes := {}  # joueur -> {depart, elan, temps, duree, silhouette}


func porte(joueur: Node3D) -> bool:
	return _portes.has(joueur)


## Prend [param joueur] avec l'élan [param elan] ; il est reposé en [param duree] s.
func prendre(joueur: Node3D, elan: Vector3, duree: float) -> void:
	if porte(joueur):
		return
	joueur.set_physics_process(false)
	joueur.velocity = Vector3.ZERO
	var silhouette := _silhouette()
	add_child(silhouette)
	silhouette.global_position = joueur.global_position + Vector3.DOWN * 6.0
	_portes[joueur] = {"depart": joueur.global_position, "elan": elan, "temps": 0.0,
		"duree": maxf(duree, 0.1), "silhouette": silhouette, "bas": joueur.global_position}


## Le pose tout de suite, là où il est.
func lacher(joueur: Node3D) -> void:
	if not _portes.has(joueur):
		return
	_portes[joueur]["silhouette"].queue_free()
	_portes.erase(joueur)
	if is_instance_valid(joueur):
		joueur.velocity = Vector3.ZERO
		joueur.set_physics_process(true)
		joueur.reprendre_animation()


func tout_lacher() -> void:
	for joueur in _portes.keys():
		lacher(joueur)


func _exit_tree() -> void:
	tout_lacher()


func _physics_process(delta: float) -> void:
	for joueur in _portes.keys():
		if not is_instance_valid(joueur):
			_portes[joueur]["silhouette"].queue_free()
			_portes.erase(joueur)
			continue
		var porte_: Dictionary = _portes[joueur]
		porte_["temps"] += delta
		var part: float = porte_["temps"] / porte_["duree"]
		var but: Vector3 = retour.call(joueur)
		if part >= 1.0:
			joueur.global_position = but
			joueur.reset_physics_interpolation()
			lacher(joueur)
			repose.emit(joueur)
			continue
		if part < PART_DE_CHUTE:
			joueur.global_position = _en_chute(porte_, but.y)
			porte_["bas"] = joueur.global_position
		else:
			# Il remonte en spirale, de plus en plus serrée.
			var montee := smoothstep(0.0, 1.0, (part - PART_DE_CHUTE) / (1.0 - PART_DE_CHUTE))
			var tour := montee * TAU * 1.5
			var large := sin(montee * PI) * 4.0
			var bas: Vector3 = porte_["bas"]
			joueur.global_position = Vector3(
				lerpf(bas.x, but.x, montee) + cos(tour) * large,
				lerpf(bas.y, but.y, 1.0 - pow(1.0 - montee, 2.0)) + sin(montee * PI) * 3.0,
				lerpf(bas.z, but.z, montee) + sin(tour) * large)
		porte_["silhouette"].global_position = joueur.global_position + Vector3.DOWN * 0.8
		porte_["silhouette"].rotate_y(delta * 7.0)


# Une vraie chute, avec son élan, mais jamais plus bas que « PROFONDEUR ».
func _en_chute(porte_: Dictionary, sol: float) -> Vector3:
	var t: float = porte_["temps"]
	var ici: Vector3 = porte_["depart"] + porte_["elan"] * t + Vector3.DOWN * GRAVITE * 0.5 * t * t
	ici.y = maxf(ici.y, minf(sol - PROFONDEUR, porte_["depart"].y))
	return ici


func _silhouette() -> Node3D:
	var groupe := Node3D.new()
	for i in 4:
		var forme := CylinderMesh.new()
		forme.cap_top = false
		forme.cap_bottom = false
		forme.height = 1.2
		forme.bottom_radius = 0.35 + i * 0.3
		forme.top_radius = forme.bottom_radius + 0.35
		forme.material = Courant.matiere_de_vent(0.8, 3.0)
		var anneau := MeshInstance3D.new()
		anneau.mesh = forme
		anneau.position.y = -0.8 + i * 0.8
		groupe.add_child(anneau)
	var feuille := QuadMesh.new()
	feuille.size = Vector2(0.22, 0.14)
	var vert := StandardMaterial3D.new()
	vert.albedo_color = Color(0.45, 0.75, 0.3)
	vert.cull_mode = BaseMaterial3D.CULL_DISABLED
	vert.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	feuille.material = vert
	var feuilles := CPUParticles3D.new()
	feuilles.mesh = feuille
	feuilles.amount = 40
	feuilles.lifetime = 1.2
	feuilles.local_coords = false
	feuilles.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	feuilles.emission_sphere_radius = 1.4
	feuilles.gravity = Vector3(0.0, 2.0, 0.0)
	feuilles.angular_velocity_max = 400.0
	groupe.add_child(feuilles)
	return groupe
