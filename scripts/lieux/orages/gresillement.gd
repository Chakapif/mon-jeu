extends Node3D
## =============================================================================
## gresillement.gd — Le nuage est prêt : la lance que tient le héros crache des étincelles
## =============================================================================
##     gresillement.courir(pied, pointe, sol)   à chaque image tant que ça dure ; sinon il s'éteint
## C'est le signe qu'on peut planter. Des arcs courent sur le fer et sautent de la pointe sans
## jamais s'arrêter (redessinés toutes les PAS_S), d'autres rampent au sol dans une lueur déchirée.

const FoudreDuCiel := preload("res://scripts/lieux/foudre_du_ciel.gd")
const LUEUR := preload("res://scripts/lieux/orages/lueur_au_sol.gdshader")
const BRUIT := preload("res://assets/effets/effets_zone/bruit.png")
const PAS_S := 0.06
const TIENT_S := 0.12   # sans nouvelles, il s'éteint
const SUR_LE_FER := 3
const DE_LA_POINTE := 4
const AU_SOL := 4
const LUEUR_M := 4.6

var teinte := Color(0.62, 0.74, 1.0)

var _reste := 0.0
var _depuis := PAS_S
var _hasard := RandomNumberGenerator.new()
var _arcs: MeshInstance3D
var _matiere: ShaderMaterial
var _lueur: MeshInstance3D
var _lampe: OmniLight3D


func _ready() -> void:
	top_level = true
	visible = false
	_matiere = ShaderMaterial.new()
	_matiere.shader = FoudreDuCiel.TRAIT
	_matiere.set_shader_parameter("teinte", teinte)
	_arcs = MeshInstance3D.new()
	_arcs.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_arcs)
	_lueur = MeshInstance3D.new()
	var carre := PlaneMesh.new()
	carre.size = Vector2.ONE * LUEUR_M
	var nappe := ShaderMaterial.new()
	nappe.shader = LUEUR
	nappe.set_shader_parameter("teinte", teinte)
	nappe.set_shader_parameter("bruit", BRUIT)
	carre.material = nappe
	_lueur.mesh = carre
	_lueur.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_lueur)
	_lampe = OmniLight3D.new()
	_lampe.light_color = teinte.lerp(Color.WHITE, 0.25)
	_lampe.omni_range = 7.0
	add_child(_lampe)


## [param pied] et [param pointe] : les deux bouts du fer ; [param sol] : la terre dessous.
func courir(pied: Vector3, pointe: Vector3, sol: Vector3) -> void:
	_reste = TIENT_S
	visible = true
	global_position = pointe
	_lueur.global_position = sol + Vector3.UP * 0.06
	_lampe.global_position = pointe.lerp(sol, 0.35)
	if _depuis < PAS_S:
		return
	_depuis = 0.0
	_lampe.light_energy = _hasard.randf_range(1.2, 4.0)
	_tracer(to_local(pied), to_local(sol))


func _process(delta: float) -> void:
	_depuis += delta
	_reste -= delta
	if _reste <= 0.0:
		visible = false


# La pointe est à l'origine.
func _tracer(pied: Vector3, sol: Vector3) -> void:
	var forme := SurfaceTool.new()
	forme.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in SUR_LE_FER:  # le long du fer, en s'enroulant autour
		var haut := _hasard.randf_range(0.0, 0.45)
		var bas := haut + _hasard.randf_range(0.2, 0.4)
		FoudreDuCiel._ruban(forme, FoudreDuCiel._briser(pied * haut + _autour(0.07), pied * bas + _autour(0.07), 0.2, 4), 0.1, 1.0, 0.7)
	for i in DE_LA_POINTE:
		var vers := Vector3(_hasard.randf_range(-1.0, 1.0), _hasard.randf_range(-0.5, 1.0), _hasard.randf_range(-1.0, 1.0)).normalized()
		FoudreDuCiel._ruban(forme, FoudreDuCiel._briser(Vector3.ZERO, vers * _hasard.randf_range(0.4, 1.0), 0.18, 4), 0.09, 1.0, 0.2)
	for i in AU_SOL:
		var sens := Vector2.from_angle(_hasard.randf() * TAU)
		var de := sol + Vector3(sens.x, 0.0, sens.y) * _hasard.randf_range(0.1, 0.6) + Vector3.UP * 0.12
		var tourne := sens.rotated(_hasard.randf_range(-0.9, 0.9)) * _hasard.randf_range(0.5, 1.4)
		var points := FoudreDuCiel._briser(de, de + Vector3(tourne.x, 0.0, tourne.y), 0.2, 4)
		for n in points.size():
			points[n].y = maxf(points[n].y, sol.y + 0.06)
		FoudreDuCiel._ruban(forme, points, 0.08, 0.9, 0.2)
	forme.set_material(_matiere)
	_arcs.mesh = forme.commit()


func _autour(rayon: float) -> Vector3:
	return Vector3(_hasard.randf_range(-rayon, rayon), 0.0, _hasard.randf_range(-rayon, rayon))
