shader_type spatial;
// Un corps d'énergie pure : le bord brille, des filets de foudre montent dessus.
render_mode unshaded, cull_back, shadows_disabled;

uniform vec3 teinte : source_color = vec3(0.8, 0.9, 1.0);
uniform float force = 1.6;
// 1 : plein d'énergie ; 0 : vidé dans le sol.
uniform float energie : hint_range(0.0, 1.0) = 1.0;

varying vec3 monde;

float hasard(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float bruit(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hasard(i), hasard(i + vec2(1.0, 0.0)), f.x),
		mix(hasard(i + vec2(0.0, 1.0)), hasard(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	monde = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float bord = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 1.6);
	vec2 place = vec2(monde.x + monde.z, monde.y) * 1.7;
	float filet = abs(bruit(place + vec2(0.0, -TIME * 1.6)) + 0.5 * bruit(place * 2.3 + vec2(TIME, 0.0)) - 0.75);
	float eclat = (1.0 - smoothstep(0.0, 0.14, filet)) * energie;
	vec3 coeur = teinte * mix(0.10, 0.35, energie);
	ALBEDO = coeur + teinte * force * (bord * mix(0.25, 0.9, energie) + eclat);
}
