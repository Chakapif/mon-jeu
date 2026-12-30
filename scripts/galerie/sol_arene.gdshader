shader_type spatial;
// Le sol de l'arène : du sable de combat, et des dalles usées qui en sortent, plus nettes au
// milieu. Chaque image est lue à deux échelles, tournées l'une par rapport à l'autre : son
// motif ne se répète plus à l'œil. Tout vient de la place dans le monde, rien des coordonnées
// de la maille : le seuil et la rampe se raccordent.

uniform sampler2D sable : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D sable_relief : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D dalle : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D dalle_relief : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec3 teinte_sable : source_color = vec3(0.60, 0.63, 0.66);
uniform vec3 teinte_dalle : source_color = vec3(0.62, 0.59, 0.54);
uniform vec2 centre;          // de l'arène, dans le monde
uniform float rayon_dalles = 13.0;

varying vec3 monde;

void vertex() {
	monde = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	TANGENT = vec3(1.0, 0.0, 0.0);
	BINORMAL = vec3(0.0, 0.0, 1.0);
}

float hasard(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float bruit(vec2 p) {
	vec2 i = floor(p);
	vec2 f = smoothstep(0.0, 1.0, fract(p));
	return mix(mix(hasard(i), hasard(i + vec2(1.0, 0.0)), f.x),
		mix(hasard(i + vec2(0.0, 1.0)), hasard(i + vec2(1.0, 1.0)), f.x), f.y);
}

vec2 tourne(vec2 p) {
	return mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * p;
}

void fragment() {
	vec2 ici = monde.xz;
	float grand = bruit(ici * 0.13) * 0.6 + bruit(ici * 0.41) * 0.4;
	float fin = bruit(ici * 1.7);
	vec3 du_sable = mix(texture(sable, ici * 0.31).rgb, texture(sable, tourne(ici) * 0.12).rgb, 0.3 + 0.5 * grand);
	du_sable *= teinte_sable * (1.25 + 0.5 * grand);
	vec3 des_dalles = texture(dalle, ici * 0.22).rgb * teinte_dalle * (1.1 + 0.6 * bruit(ici * 0.23 + 9.0));
	float loin = length(ici - centre) / rayon_dalles;
	float nu = smoothstep(0.42, 0.62, grand * 0.55 + fin * 0.2 + 0.55 - loin * 0.45);
	ALBEDO = mix(du_sable, des_dalles, nu);
	NORMAL_MAP = mix(texture(sable_relief, ici * 0.31).rgb, texture(dalle_relief, ici * 0.22).rgb, nu);
	NORMAL_MAP_DEPTH = 0.9;
	ROUGHNESS = mix(1.0, 0.86, nu);
	SPECULAR = 0.25;
}
