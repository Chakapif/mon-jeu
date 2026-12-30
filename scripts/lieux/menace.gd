extends CanvasLayer
## =============================================================================
## menace.gd — La vue se ferme à l'approche d'un danger mortel
## =============================================================================
##     menace.regler(0.7)     0 : rien ; 1 : on ne voit plus que devant soi
## Ni phrase ni question : les bords de l'image s'enfoncent dans le noir, de plus en plus, et
## battent lentement. Reculer rend la vue. Sous l'interface, qui reste lisible.

const OMBRE := """
shader_type canvas_item;
uniform float force = 0.0;
uniform vec3 teinte : source_color = vec3(0.02, 0.0, 0.05);
void fragment() {
	vec2 p = (UV - 0.5) * vec2(2.0, 1.7);
	float bat = 0.94 + 0.06 * sin(TIME * 2.4);
	float bord = smoothstep(mix(1.7, 0.35, force * bat), mix(2.3, 1.15, force * bat), length(p));
	COLOR = vec4(teinte, bord * min(force * 1.6, 0.96));
}
"""

static var _code: Shader

var _voile := ColorRect.new()
var _force := 0.0


func _init() -> void:
	name = "Menace"
	layer = 0  # l'interface est au-dessus
	if _code == null:
		_code = Shader.new()
		_code.code = OMBRE
	var matiere := ShaderMaterial.new()
	matiere.shader = _code
	_voile.material = matiere
	_voile.set_anchors_preset(Control.PRESET_FULL_RECT)
	_voile.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_voile.visible = false
	add_child(_voile)


func regler(force: float) -> void:
	force = clampf(force, 0.0, 1.0)
	if is_equal_approx(force, _force):
		return
	_force = force
	_voile.visible = force > 0.01
	_voile.material.set_shader_parameter("force", force)


func force() -> float:
	return _force
