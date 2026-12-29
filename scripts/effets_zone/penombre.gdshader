// La lumière du décor baisse pendant qu'un sort se charge. Un carré qui couvre l'écran,
// dessiné avant les autres effets : eux restent vifs.
shader_type spatial;
render_mode unshaded, blend_mul, depth_draw_never, depth_test_disabled, cull_disabled, shadows_disabled, fog_disabled;

uniform vec3 teinte : source_color = vec3(0.62, 0.55, 0.8);
uniform float force = 0.0;

void vertex() {
	POSITION = vec4(UV * 2.0 - 1.0, 1.0, 1.0);
}

void fragment() {
	ALBEDO = mix(vec3(1.0), teinte, force);
}
