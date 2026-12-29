extends Node3D
## =============================================================================
## montee_niveau.gd — Monter de niveau, sans colonne dorée ni anneau (carte d'essai)
## =============================================================================
## Trois temps : la poussière est chassée du sol autour du héros ; des volutes de
## lumière pâle s'enroulent en montant, avec des grains de braise ; elles s'ouvrent
## au-dessus de lui et se perdent. Jamais d'or vif : c'est la couleur d'un coup à parer.
## Même vie que l'ancien effet (scenes/effets/montee_niveau.tscn) : ajouté au héros, il
## le suit et se supprime seul. Réglages : « niveau » de bdd/data/signes_realistes.json.

const Signes := preload("res://scripts/signes/signes.gd")
const VOLUTES := preload("res://scripts/signes/volutes.gdshader")
const FUMEE := preload("res://assets/effets/unity_labs/fumee_8x8.webp")

var _temps := 0.0
var _semis: Array[MultiMeshInstance3D] = []
var _lampe := OmniLight3D.new()
var _reglages: Dictionary


func _ready() -> void:
	_reglages = Signes.reglages()["niveau"]
	_semer(int(_reglages["volutes"]), _reglages["taille_volute"], 0.0)
	_semer(int(_reglages["grains"]), 0.05, 1.0)
	_lampe.light_color = Color(String(_reglages["couleur"]))
	_lampe.omni_range = 7.0
	_lampe.position.y = 1.3
	_lampe.light_energy = 0.0
	add_child(_lampe)
	_chasser_la_poussiere()
	appliquer(0.0)


func _process(delta: float) -> void:
	_temps += delta
	appliquer(_temps)
	if _temps >= float(_reglages["duree_s"]):
		queue_free()


## Met l'effet dans l'état qu'il a [param t] secondes après son départ.
func appliquer(t: float) -> void:
	for semis in _semis:
		semis.material_override.set_shader_parameter("age", t)
	var duree := float(_reglages["duree_s"])
	_lampe.light_energy = float(_reglages["lumiere"]) * smoothstep(0.0, 0.18, t) * (1.0 - smoothstep(0.3, duree * 0.9, t))


func _semer(nombre: int, taille: float, grain: float) -> void:
	var semis := MultiMesh.new()
	semis.transform_format = MultiMesh.TRANSFORM_3D
	semis.use_custom_data = true
	semis.mesh = Signes.quad()
	semis.instance_count = nombre
	for i in nombre:
		semis.set_instance_transform(i, Transform3D.IDENTITY)
		# L'angle d'or les répartit sans hasard : deux effets sont identiques.
		semis.set_instance_custom_data(i, Color(fposmod(i * 0.381966, 1.0), float(i) / nombre,
			fposmod(i * 0.618, 1.0), taille * (0.7 + 0.6 * fposmod(i * 0.37, 1.0))))
	var noeud := MultiMeshInstance3D.new()
	noeud.multimesh = semis
	noeud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	noeud.custom_aabb = AABB(Vector3(-2.5, -0.5, -2.5), Vector3(5.0, 5.0, 5.0))
	noeud.material_override = ShaderMaterial.new()
	noeud.material_override.shader = VOLUTES
	noeud.material_override.set_shader_parameter("planche", FUMEE)
	noeud.material_override.set_shader_parameter("couleur", Color(String(_reglages["couleur"])))
	noeud.material_override.set_shader_parameter("pied", Color(String(_reglages["pied"])))
	noeud.material_override.set_shader_parameter("grain", grain)
	add_child(noeud)
	_semis.append(noeud)


func _chasser_la_poussiere() -> void:
	var beaux := get_tree().get_first_node_in_group("beaux_sorts")
	if beaux == null:
		return
	beaux.particules(self, beaux.matiere("fumee", "", "joueur", 1.0, 1.0), {
		"name": "Poussiere", "amount": 16, "lifetime": 1.3, "lifetime_randomness": 0.3, "explosiveness": 0.96,
		"emission_shape": CPUParticles3D.EMISSION_SHAPE_RING, "emission_ring_axis": Vector3.UP,
		"emission_ring_height": 0.05, "emission_ring_radius": 0.75, "emission_ring_inner_radius": 0.5,
		"direction": Vector3.RIGHT, "spread": 180.0, "flatness": 0.97, "position": Vector3.UP * 0.25,
		"initial_velocity_min": 2.2, "initial_velocity_max": 3.6, "damping_min": 2.4, "damping_max": 3.4,
		"scale_amount_min": 0.7, "scale_amount_max": 1.3, "angle_max": 360.0,
		"gravity": Vector3.UP * 0.25, "color": Color(0.42, 0.38, 0.32, 0.5)}, "fumee", true)
