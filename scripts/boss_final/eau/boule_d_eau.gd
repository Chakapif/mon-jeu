extends MeshInstance3D
## =============================================================================
## boule_d_eau.gd — La grande boule d'eau dans le ciel, et l'ambiance dedans
## =============================================================================
## Se dessine toute seule ; « ambiance » se pose sur la caméra de celui qui est
## dedans (elle remplace alors celle du monde) et se retire quand il en sort.

const EAU := "shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never;
void fragment() {
	float bord = pow(1.0 - abs(dot(NORMAL, VIEW)), 2.0);
	float onde = sin(UV.x * 90.0 + TIME) * sin(UV.y * 60.0 - TIME * 0.7);
	ALBEDO = mix(vec3(0.05, 0.3, 0.5), vec3(0.6, 0.9, 1.0), bord * 0.7 + onde * 0.08);
	ALPHA = 0.3 + bord * 0.4;
}"

var ambiance: Environment


func _init(rayon := 75.0) -> void:
	var sphere := SphereMesh.new()
	sphere.radius = rayon
	sphere.height = rayon * 2.0
	sphere.radial_segments = 48
	sphere.rings = 24
	var eau := ShaderMaterial.new()
	eau.shader = Shader.new()
	eau.shader.code = EAU
	sphere.material = eau
	mesh = sphere
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ambiance = Environment.new()
	ambiance.background_mode = Environment.BG_COLOR
	ambiance.background_color = Color(0.03, 0.2, 0.33)
	ambiance.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	ambiance.ambient_light_color = Color(0.55, 0.85, 1.0)
	ambiance.ambient_light_energy = 0.9
	ambiance.fog_enabled = true
	ambiance.fog_light_color = Color(0.05, 0.28, 0.42)
	ambiance.fog_density = 0.011
