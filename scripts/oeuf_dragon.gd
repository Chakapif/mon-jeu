extends Node3D
## =============================================================================
## oeuf_dragon.gd — L'œuf : une coquille de pierre qui rougeoit quand il chauffe
## =============================================================================
## Purement visuel. Le modèle et sa lueur, froid puis brûlant, sont dans « oeuf » de
## data/oeuf_dragon.json. Il fait un demi-mètre à l'échelle 1, posé sur le sol, et son
## image d'émission dit par où passe la braise.
## « chaleur », de 0 à 1 : la braise ; près de 1, il bouge. eclore() le fait éclater,
## puis le retire.

const HAUTEUR_DU_MODELE := 0.5
const MORCEAUX := 16

var chaleur := 0.0:
	set(valeur):
		chaleur = clampf(valeur, 0.0, 1.0)
		_rougeoyer()

var _regle: Dictionary
var _corps: Node3D
var _matiere: StandardMaterial3D


func _init(regle: Dictionary) -> void:
	_regle = regle


func _ready() -> void:
	_corps = (load(_regle["modele"]) as PackedScene).instantiate()
	_corps.scale = Vector3.ONE * float(_regle["hauteur_m"]) / HAUTEUR_DU_MODELE
	_corps.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF  # il tremble à l'image
	add_child(_corps)
	var maille: MeshInstance3D = _corps.find_children("*", "MeshInstance3D", true, false)[0]
	_matiere = maille.get_active_material(0).duplicate()  # sa chaleur n'est qu'à lui
	_matiere.emission_enabled = true
	maille.material_override = _matiere
	_rougeoyer()


func _process(_delta: float) -> void:
	_rougeoyer()
	# Il ne tremble que sur la fin, par à-coups.
	var t := Time.get_ticks_msec() / 1000.0
	var force := smoothstep(0.7, 1.0, chaleur) * maxf(sin(t * 1.7), 0.0)
	_corps.rotation = Vector3(sin(t * 23.0), 0.0, cos(t * 19.0)) * 0.05 * force


# La braise monte avec la chaleur, et bat de plus en plus vite.
func _rougeoyer() -> void:
	if _matiere == null:
		return
	var pouls := 1.0 + 0.2 * chaleur * sin(Time.get_ticks_msec() / 1000.0 * (2.0 + 5.0 * chaleur))
	_matiere.emission_energy_multiplier = pouls * lerpf(_regle["lueur"][0], _regle["lueur"][1], chaleur * chaleur)


## Des éclats de coquille, et il n'est plus là.
func eclore() -> void:
	_corps.visible = false
	var hauteur: float = _regle["hauteur_m"]
	var eclats := CPUParticles3D.new()
	var morceau := PrismMesh.new()
	morceau.size = Vector3(0.16, 0.18, 0.03) * hauteur * 1.4
	morceau.material = _matiere
	eclats.mesh = morceau
	eclats.amount = MORCEAUX
	eclats.one_shot = true
	eclats.explosiveness = 1.0
	eclats.lifetime = 1.6
	eclats.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	eclats.emission_sphere_radius = hauteur * 0.3
	eclats.position.y = hauteur * 0.5
	eclats.direction = Vector3.UP
	eclats.spread = 75.0
	eclats.initial_velocity_min = 1.5
	eclats.initial_velocity_max = 3.6
	eclats.angular_velocity_min = -420.0
	eclats.angular_velocity_max = 420.0
	eclats.gravity = Vector3(0.0, -9.0, 0.0)
	add_child(eclats)
	eclats.emitting = true
	get_tree().create_timer(2.0, false).timeout.connect(queue_free)
