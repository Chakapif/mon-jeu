// Une rafale de sable devant les yeux : elle couvre la vue, puis se déchire et s'en va. Une
// bulle autour de la tête du héros. « cache » : 0 rien, 1 tout.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, depth_test_disabled, shadows_disabled, fog_disabled;

uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform vec3 teinte : source_color = vec3(0.5, 0.44, 0.36);
uniform vec3 ombre : source_color = vec3(0.25, 0.21, 0.17);
uniform float cache = 0.0;

void fragment() {
	vec2 p = SCREEN_UV * vec2(VIEWPORT_SIZE.x / VIEWPORT_SIZE.y, 1.0);
	float a = texture(bruit, p * vec2(0.45, 0.9) - vec2(TIME * 0.9, TIME * 0.06)).r;
	float b = texture(bruit, p * vec2(1.1, 2.6) - vec2(TIME * 1.9, 0.4)).g;
	float n = a * 0.65 + b * 0.35;
	ALBEDO = mix(ombre, teinte, smoothstep(0.05, 0.95, n));
	ALPHA = smoothstep(0.0, 0.42, cache * 1.42 - (1.0 - n) * 0.9 * (1.0 - cache));
}
