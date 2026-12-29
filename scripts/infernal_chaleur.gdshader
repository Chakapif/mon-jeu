shader_type spatial;
// L'air qui tremble au-dessus de l'infernal. Relit l'écran : de près seulement (infernal_flammes.gd).
render_mode unshaded, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform sampler2D ecran : hint_screen_texture, repeat_disable, filter_linear;
uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform float force = 1.0;

void vertex() {
	vec3 centre = MODEL_MATRIX[3].xyz;
	vec3 cote = normalize(cross(vec3(0.0, 1.0, 0.0), CAMERA_POSITION_WORLD - centre) + vec3(0.0001, 0.0, 0.0));
	vec3 ici = centre + cote * VERTEX.x + vec3(0.0, VERTEX.y, 0.0);
	VERTEX = (inverse(MODEL_MATRIX) * vec4(ici, 1.0)).xyz;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float voile = 1.0 - smoothstep(0.35, 1.0, length(p));
	vec2 onde = texture(bruit, UV * vec2(0.7, 0.45) + vec2(0.03, 0.35) * TIME).rb - 0.5;
	ALBEDO = textureLod(ecran, clamp(SCREEN_UV + onde * 0.012 * voile * force, vec2(0.002), vec2(0.998)), 0.0).rgb;
	ALPHA = smoothstep(0.0, 0.25, voile);
}
