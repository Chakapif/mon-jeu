shader_type spatial;
render_mode unshaded, depth_draw_never, shadows_disabled, cull_disabled;
// Une bouffée de poussière : un nuage déchiré, tourné vers la caméra. Sa taille, son angle et
// sa couleur viennent du CPUParticles3D qui la porte.

uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;

varying flat float hasard;

void vertex() {
	hasard = fract(sin(float(INSTANCE_ID) * 12.9898) * 43758.5453);
	float large = length(MODEL_MATRIX[0].xyz);
	float a = INSTANCE_CUSTOM.x;
	VERTEX.xy = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * VERTEX.xy * large;
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}

void fragment() {
	vec2 ailleurs = hasard * vec2(7.3, 3.1);
	float nuage = 0.6 * texture(bruit, UV * 0.30 + ailleurs).b + 0.4 * texture(bruit, UV * 0.85 - ailleurs.yx).b;
	float rond = 1.0 - smoothstep(0.15, 1.0, length(UV - 0.5) * 2.0);
	ALBEDO = COLOR.rgb * (0.55 + 0.9 * nuage);
	ALPHA = COLOR.a * rond * smoothstep(0.40, 0.70, nuage + 0.22 * rond);  // déchirée : pas de rond net
}
