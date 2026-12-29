// Des pierres noires qui flottent en cercle autour d'un point et le suivent, allumées du dedans.
// INSTANCE_CUSTOM : sa place sur le tour (0 à 1), puis deux tirages.
shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_schlick_ggx, shadows_disabled, fog_disabled;

uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
#include "res://scripts/effets_zone/roche_vue.gdshaderinc"
uniform vec3 lueur : source_color = vec3(0.64, 0.3, 1.0);
uniform vec3 pierre : source_color = vec3(0.13, 0.12, 0.16);
uniform float rayon = 4.0;
uniform float taille_m = 0.5;   // les plus grosses
uniform float haut_m = 0.55;    // jusqu'où flottent les plus légères
uniform float tours = 0.06;     // par seconde

varying float allume;
varying vec2 grain;
varying float face;

mat3 tourner(vec3 axe, float angle) {
	float c = cos(angle);
	float s = sin(angle);
	vec3 t = axe * (1.0 - c);
	return mat3(vec3(t.x * axe.x + c, t.x * axe.y + s * axe.z, t.x * axe.z - s * axe.y),
			vec3(t.y * axe.x - s * axe.z, t.y * axe.y + c, t.y * axe.z + s * axe.x),
			vec3(t.z * axe.x + s * axe.y, t.z * axe.y - s * axe.x, t.z * axe.z + c));
}

void vertex() {
	float a = INSTANCE_CUSTOM.y;
	float b = INSTANCE_CUSTOM.z;
	float angle = (INSTANCE_CUSTOM.x + TIME * tours) * TAU;
	vec3 dehors = vec3(cos(angle), 0.0, sin(angle));
	// Le cercle se resserre : elles rapetissent un peu, pour ne pas se rentrer dedans.
	float grand = taille_m * mix(0.45, 1.0, a * a) * mix(0.55, 1.0, smoothstep(0.8, 3.0, rayon));
	mat3 pose = tourner(normalize(vec3(a - 0.5, 0.7, b - 0.5)), a * 6.0 + TIME * mix(0.3, 1.2, b));
	vec3 ici_m = VERTEX * grand;
	grain = grain_de_roche(ici_m, NORMAL) * 0.8 + vec2(a, b) * 7.0;
	face = CUSTOM0.w;
	NORMAL = pose * NORMAL;
	float haut = 0.5 * grand + haut_m * b + 0.05 * sin(TIME * 3.0 + a * 40.0);
	VERTEX = pose * ici_m + dehors * rayon + vec3(0.0, haut, 0.0);
	// Le feu est au milieu et en dessous : il prend les faces qui le regardent.
	allume = clamp(0.35 - 0.75 * dot(NORMAL, dehors) - 0.35 * NORMAL.y, 0.0, 1.0);
}

void fragment() {
	float clarte;
	float rugueux;
	vec3 normale = NORMAL;
	roche_vue(bruit, grain, face, VERTEX, normale, clarte, rugueux);
	NORMAL = normale;
	ALBEDO = pierre * clarte;
	ROUGHNESS = rugueux;
	SPECULAR = 0.3;
	// Des veines, qui se voient aussi de dessus : c'est de là-haut qu'on tombe.
	float veine = 1.0 - smoothstep(0.0, 0.07, abs(texture(bruit, grain * 0.6).r - 0.5));
	EMISSION = lueur * (veine * 1.8 + allume * allume * 1.1);
}
