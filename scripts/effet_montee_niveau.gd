extends Node3D
## =============================================================================
## effet_montee_niveau.gd — Animation de scenes/effets/montee_niveau.tscn
## =============================================================================
## Colonne de lumière dorée, anneau au sol et particules, environ 1,5 s, puis
## la scène se supprime. Tout se déduit du temps écoulé (voir appliquer), ce
## qui permet de figer l'effet à un instant précis pour une capture.

const DUREE := 1.5
const VIE_PARTICULE := 0.8

var _temps := 0.0

@onready var _colonne: MeshInstance3D = $Colonne
@onready var _anneau: MeshInstance3D = $Anneau
@onready var _particules: MultiMeshInstance3D = $Particules


func _ready() -> void:
	appliquer(0.0)


func _process(delta: float) -> void:
	_temps += delta
	appliquer(_temps)
	if _temps >= DUREE:
		queue_free()


## Met l'effet dans l'état qu'il a [param t] secondes après son départ.
func appliquer(t: float) -> void:
	# Colonne : monte vite, puis s'efface sur la fin.
	var montee := ease(clampf(t / 0.3, 0.0, 1.0), 0.4)
	var largeur := lerpf(1.3, 0.7, clampf(t / DUREE, 0.0, 1.0))
	_colonne.scale = Vector3(largeur, maxf(montee, 0.01), largeur)
	_colonne.position.y = 1.9 * _colonne.scale.y
	var presence := clampf(t / 0.15, 0.0, 1.0) * (1.0 - smoothstep(0.8, DUREE, t))
	(_colonne.material_override as ShaderMaterial).set_shader_parameter("intensite", presence)

	# Anneau : s'étend au sol en s'effaçant.
	var etendue := ease(clampf(t / 1.1, 0.0, 1.0), 0.5)
	var rayon := lerpf(0.5, 3.0, etendue)
	_anneau.scale = Vector3(rayon, 1.0, rayon)
	(_anneau.material_override as ShaderMaterial).set_shader_parameter(
		"intensite", 1.0 - smoothstep(0.6, 1.3, t))

	_placer_particules(t)


# Répartition fixe (angle d'or) : pas de hasard, deux effets sont identiques.
func _placer_particules(t: float) -> void:
	var grappe := _particules.multimesh
	for i in grappe.instance_count:
		var depart := fposmod(i * 0.37, 1.0) * 0.6
		var age := (t - depart) / VIE_PARTICULE
		var taille := 0.0
		var opacite := 0.0
		if age > 0.0 and age < 1.0:
			opacite = sin(age * PI)
			taille = 0.6 + 0.4 * opacite
		var angle := i * 2.399963 + t * 1.5
		var distance := 0.5 + 0.45 * fposmod(i * 0.618, 1.0)
		var lieu := Vector3(cos(angle) * distance, 0.1 + 2.8 * age, sin(angle) * distance)
		grappe.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ONE * taille), lieu))
		grappe.set_instance_color(i, Color(1.0, 0.88, 0.4, opacite))
