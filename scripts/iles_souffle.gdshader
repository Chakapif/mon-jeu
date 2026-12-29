shader_type spatial;
// Le souffle du tremplin (tremplin_decor.gd) : une colonne de poussière qui monte en tournant. Vue de
// loin, elle dit où s'élancer. UV.y : 0 au sol, 1 en haut.
render_mode unshaded, blend_mix, depth_draw_never, cull_back, shadows_disabled;
uniform sampler2D filets : filter_linear_mipmap, repeat_enable;
uniform vec3 teinte = vec3(0.5, 0.47, 0.42);
uniform float force = 0.3;
varying float tranche;
void vertex() {
	vec3 vers = normalize(CAMERA_POSITION_WORLD - (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz);
	vec3 n = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	tranche = abs(dot(normalize(n.xz + 0.0001), normalize(vers.xz + 0.0001)));
}
void fragment() {
	float a = texture(filets, vec2(UV.x * 2.0 + UV.y * 0.9 - TIME * 0.10, UV.y * 1.1 - TIME * 0.42)).b;
	float b = texture(filets, vec2(UV.x * 3.0 + UV.y * 1.7 - TIME * 0.17, UV.y * 2.3 - TIME * 0.75)).b;
	float corps = smoothstep(0.42, 0.95, a * 0.6 + b * 0.5);
	ALBEDO = teinte;
	ALPHA = corps * smoothstep(0.05, 0.75, tranche) * smoothstep(0.0, 0.05, UV.y) * pow(1.0 - UV.y, 1.3) * force;
}
