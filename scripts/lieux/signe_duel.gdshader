shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;
// Le bord d'une zone du duelliste, et la lumière qui en monte quand il faut parer.
// UV.x : les mètres le long du bord. UV.y : 0 dehors, 1 dedans (ou de bas en haut).

uniform vec3 couleur : source_color = vec3(0.85, 0.34, 0.11);
uniform int allure = 0;       // 0 : le trait au sol, 1 : les rayons qui montent
uniform bool doux = false;    // l'or est lisse, la braise est déchirée
uniform float part = 0.0;
uniform float reste = 1.0;

float hasard(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float nuage(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hasard(i), hasard(i + vec2(1.0, 0.0)), f.x),
		mix(hasard(i + vec2(0.0, 1.0)), hasard(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	float bientot = smoothstep(0.75, 1.0, part);
	float la = smoothstep(0.0, 0.08, part) * reste;
	if (allure == 1) {
		float rai = nuage(vec2(UV.x * 2.3 + TIME * 0.12, 3.0)) * nuage(vec2(UV.x * 5.1 - TIME * 0.2, 9.0));
		float monte = pow(1.0 - UV.y, 1.8);
		ALBEDO = couleur;
		ALPHA = clamp(rai * 1.5 * monte * (0.35 + 0.45 * bientot), 0.0, 0.6) * la;
	} else {
		float n = doux ? 0.75 : nuage(vec2(UV.x * 4.0, 1.0)) * 0.6 + nuage(vec2(UV.x * 15.0, 5.0)) * 0.55;
		float large = doux ? 0.45 : mix(0.12, 1.0, n * n);
		float trait = 1.0 - smoothstep(large * 0.65, large, UV.y);
		float vif = doux ? 0.8 : 0.45 + 0.55 * nuage(vec2(UV.x * 2.0, TIME * 1.5));
		ALBEDO = couleur * mix(0.75, 1.25, vif) * (1.0 + 0.5 * bientot);
		ALPHA = trait * la * 0.95;
	}
}
