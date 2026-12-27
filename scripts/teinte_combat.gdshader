shader_type spatial;
// Voile posé sur un personnage (material_overlay) : une teinte pleine (coup
// annoncé, éclair d'impact) et un liseré sur ses contours (il te poursuit).
render_mode unshaded, shadows_disabled, depth_draw_never;

uniform vec4 teinte : source_color = vec4(0.0);
uniform vec4 lisere : source_color = vec4(0.0);

void fragment() {
	float contour = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 2.0) * lisere.a;
	ALBEDO = mix(lisere.rgb, teinte.rgb, teinte.a / max(teinte.a + contour, 0.001));
	ALPHA = clamp(teinte.a + contour, 0.0, 1.0);
}
