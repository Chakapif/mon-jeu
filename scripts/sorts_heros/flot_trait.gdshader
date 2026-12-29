// L'air fendu derrière chaque flèche du flot. Le trait garde un instant toute la courbe : de dos,
// on voit le tir s'ouvrir des deux côtés du héros, puis se refermer sur sa cible.
// Un ruban par instance, à plat : UV.x va du bout du trait (0) à la flèche (1).
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
#include "flot.gdshaderinc"

uniform vec3 teinte : source_color = vec3(0.96, 0.93, 0.84);
uniform float opacite = 0.8;
uniform float dure_s = 0.17;    // ce que le trait garde derrière la flèche
uniform float large_m = 0.05;   // la moitié de sa largeur
uniform float large_vue = 0.0032;  // et jamais moins, vue d'ici, par mètre de distance

varying float vif;
varying float cote;

void vertex() {
	vec4 h = INSTANCE_CUSTOM;
	float t = age - h.x;
	float tete = parcouru(t, h.z);
	float bout = parcouru(max(t - dure_s, 0.0), h.z);
	float d = mix(bout, tete, UV.x);
	float taille = max(length(MODEL_MATRIX[1].xyz), 0.001);
	vec3 ici = (MODELVIEW_MATRIX * vec4(place(d, h) / taille, 1.0)).xyz;
	vec3 apres = (MODELVIEW_MATRIX * vec4(place(d + 0.1, h) / taille, 1.0)).xyz;
	vec3 travers = normalize(cross(apres - ici, ici) + vec3(0.0001));
	cote = UV.y * 2.0 - 1.0;
	float large = max(large_m, large_vue * length(ici)) * smoothstep(0.0, 0.5, UV.x);  // en pointe au bout
	vif = step(0.0, t) * step(bout + 0.05, tete) * mix(0.15, 1.0, UV.x * UV.x) * smoothstep(0.6, 2.0, length(ici));
	POSITION = PROJECTION_MATRIX * vec4(ici + travers * cote * large, 1.0);
}

void fragment() {
	float a = opacite * vif * (1.0 - cote * cote);
	ALBEDO = teinte * a;
	ALPHA = a * 0.85;
}
