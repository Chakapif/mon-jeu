// Un corps qui vient de prendre le feu : la suie le gagne par plaques, leur bord rougeoie
// puis s'éteint, et la suie s'efface. Posé par-dessus ses propres matières
// (material_overlay). Le blanc et l'orange ne durent qu'un instant : la lumière est dans
// les bords, jamais sur tout le corps.
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, diffuse_burley, specular_disabled;

uniform sampler2D nuages : filter_linear_mipmap, repeat_enable;
uniform float age = 0.0;
uniform float hasard = 0.0;
uniform float part = 0.62;     // de peau noircie, au plus fort
uniform float braise_s = 1.5;
uniform float suie_s = 4.5;

varying vec3 ou;

void vertex() {
	ou = VERTEX + vec3(hasard * 3.0);
	VERTEX += NORMAL * 0.010;
}

// Du blanc-jaune au rouge sombre, en refroidissant.
vec3 chauffe(float t) {
	return vec3(1.0, 0.0, 0.0) * smoothstep(0.02, 0.45, t) + vec3(0.0, 0.42, 0.03) * smoothstep(0.3, 0.9, t)
		+ vec3(0.0, 0.28, 0.22) * smoothstep(0.8, 1.3, t);
}

void fragment() {
	float gros = texture(nuages, ou.xy * 0.62 + ou.z * 0.41).r;
	float fin = texture(nuages, ou.zy * 2.3 + ou.x * 1.3).r;
	float bruit = gros * 0.62 + fin * 0.38;
	float gagne = part * smoothstep(0.0, 0.28, age) * (1.0 - smoothstep(suie_s * 0.45, suie_s, age));
	float bord = bruit - (1.0 - gagne);
	float noir = smoothstep(-0.03, 0.10, bord) * smoothstep(0.0, 0.08, gagne);
	// La braise court au bord des plaques et dans les creux fins.
	float chaud = exp(-age * 3.0 / braise_s) * 1.25;
	float lisere = smoothstep(0.07, 0.0, abs(bord - 0.015));
	float veines = smoothstep(0.42, 0.34, fin) * noir;
	float feu = clamp(lisere + veines * 0.7, 0.0, 1.0) * chaud * mix(0.7, 1.15, fract(gros * 9.0));
	feu *= smoothstep(0.0, 0.08, gagne);
	ALBEDO = mix(vec3(0.035, 0.030, 0.027), vec3(0.11, 0.10, 0.095), fin);
	ROUGHNESS = 1.0;
	EMISSION = chauffe(feu) * 2.6 * smoothstep(0.02, 0.2, feu);
	ALPHA = clamp(noir * mix(0.62, 0.90, fin) + smoothstep(0.04, 0.3, feu), 0.0, 0.94);
}
