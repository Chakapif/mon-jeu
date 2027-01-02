extends MeshInstance3D
## =============================================================================
## foule_cercle.gd — Le cercle qui se ferme sur les pieds du héros, puis s'ouvre
## =============================================================================
## Rouge, il se ferme pendant l'alerte : quand il touche ses pieds, le héros tombe. Clair,
## il s'ouvre quand il se relève : la foule vient de reculer. Affichage seulement.

const DESSIN := preload("res://scripts/foule_cercle.gdshader")
const ROUGE := Color(1.0, 0.1, 0.04)
const CLAIR := Color(1.0, 0.9, 0.62)
const DEPART_M := 3.2
const PIEDS_M := 0.55
const DEMI_COTE := 4.4
const AU_SOL_M := 0.12
const OUVERTURE_S := 0.4
const EFFACE_S := 0.12

enum { FERME, OUVRE, EFFACE }

var sens := EFFACE
var rayon := DEPART_M

var _heros: CharacterBody3D
var _matiere := ShaderMaterial.new()
var _duree := 1.0
var _depuis := 0.0
var _force := 0.0
var _sol := 0.0


func _init(heros: CharacterBody3D) -> void:
	name = "CercleDeLaFoule"
	_heros = heros
	var carre := PlaneMesh.new()
	carre.size = Vector2.ONE * DEMI_COTE * 2.0
	mesh = carre
	_matiere.shader = DESSIN
	_matiere.set_shader_parameter("demi_cote", DEMI_COTE)
	_matiere.set_shader_parameter("bout", PIEDS_M)
	_matiere.render_priority = 5
	material_override = _matiere
	cast_shadow = SHADOW_CASTING_SETTING_OFF
	physics_interpolation_mode = PHYSICS_INTERPOLATION_MODE_OFF
	visible = false


func fermer(duree: float) -> void:
	_commencer(FERME, duree, ROUGE)


func ouvrir() -> void:
	_commencer(OUVRE, OUVERTURE_S, CLAIR)


func effacer() -> void:
	if visible:
		sens = EFFACE


func _commencer(vers: int, duree: float, couleur: Color) -> void:
	sens = vers
	_duree = duree
	_depuis = 0.0
	_force = 1.0
	_sol = _heros.global_position.y
	_matiere.set_shader_parameter("couleur", couleur)
	visible = true
	_dessiner()


func _process(delta: float) -> void:
	if not visible:
		return
	_depuis += delta
	if sens == EFFACE:
		_force -= delta / EFFACE_S
	elif sens == OUVRE and _depuis >= _duree:
		_force = 0.0
	if _force <= 0.0:
		visible = false
		return
	_dessiner()


func _dessiner() -> void:
	var part := clampf(_depuis / _duree, 0.0, 1.0)
	var force := _force
	if sens == FERME:
		rayon = lerpf(DEPART_M, PIEDS_M, part)
		force *= 0.75 + 0.25 * part
	elif sens == OUVRE:
		rayon = lerpf(PIEDS_M, DEPART_M, ease(part, 0.4))
		force *= 1.0 - part * part
	_matiere.set_shader_parameter("rayon", rayon)
	_matiere.set_shader_parameter("force", force)
	var ici := _heros.get_global_transform_interpolated().origin
	if _heros.is_on_floor():
		_sol = ici.y
	global_position = Vector3(ici.x, _sol + AU_SOL_M, ici.z)
