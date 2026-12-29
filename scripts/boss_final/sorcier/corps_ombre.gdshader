shader_type spatial;
// Ton ombre : du noir plein. Un reste de violet sur ce qui tourne le dos à la caméra, pour
// lire un bras devant le buste. Elle se défait en lambeaux quand « presence » tombe à 0.
render_mode unshaded, blend_mix, depth_draw_always, cull_back, shadows_disabled;

uniform vec3 violet : source_color = vec3(0.7, 0.42, 1.0);
uniform float presence : hint_range(0.0, 1.0) = 1.0;
uniform sampler2D trous : hint_default_white, filter_linear_mipmap;  // blanc : aucun

varying vec3 monde;

float hasard(vec3 p) {
	p = fract(p * 0.3183099 + 0.1) * 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float bruit(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(mix(hasard(i), hasard(i + vec3(1, 0, 0)), f.x), mix(hasard(i + vec3(0, 1, 0)), hasard(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hasard(i + vec3(0, 0, 1)), hasard(i + vec3(1, 0, 1)), f.x), mix(hasard(i + vec3(0, 1, 1)), hasard(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void vertex() {
	monde = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	if (texture(trous, UV).a < 0.4) {
		discard;
	}
	float bord = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 3.0);
	ALBEDO = mix(vec3(0.004, 0.003, 0.008), violet * 0.35, bord * 0.6);
	ALPHA = smoothstep(0.0, 0.2, presence * 1.2 - bruit(monde * 7.0 - vec3(0.0, TIME * 0.9, 0.0)));
}
