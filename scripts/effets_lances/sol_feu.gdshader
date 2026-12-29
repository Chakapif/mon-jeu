// Bombe de feu, au sol : un front de feu court jusqu'au bord de la zone, l'herbe
// noircit derrière lui, des braises y couvent, puis la marque s'efface.
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, skip_vertex_transform, diffuse_lambert, specular_disabled;
#include "sol.gdshaderinc"

uniform vec3 feu : source_color = vec3(1.0, 0.36, 0.07);
uniform vec3 coeur : source_color = vec3(1.0, 0.8, 0.42);
uniform float onde_s = 0.26;
uniform float braises_s = 3.0;
uniform float marque_s = 8.0;

void vertex() {
	VERTEX = poser(VERTEX, MODELVIEW_MATRIX);
	haut = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
}

void fragment() {
	float d = length(UV) / rayon;
	float gros = nuage(UV * 0.13);
	float fin = nuage(UV * 0.61);
	float langues = autour(UV, 9.0, d * 0.35);
	// L'herbe ne brûle pas en rond parfait, mais ne dépasse jamais le bord.
	float bord = course(onde_s) * (1.0 - 0.13 * smoothstep(0.35, 0.75, langues * 0.6 + fin * 0.4));
	float dedans = 1.0 - smoothstep(bord - 0.035, bord, d);
	float reste = 1.0 - smoothstep(marque_s * 0.55, marque_s, age + gros * 1.5);
	float brule = dedans * smoothstep(1.25, 0.25, d + (gros - 0.5) * 0.9 + (fin - 0.5) * 0.7);
	brule = max(brule, dedans * 0.45 * smoothstep(0.3, 0.6, fin));

	float refroidit = exp(-age * 2.6 / braises_s);
	// Le liseré ardent : là où l'herbe brûle encore.
	float lisere = exp(-abs(d - bord + 0.02) * mix(26.0, 60.0, clamp(age * 2.0, 0.0, 1.0))) * step(d, bord);
	lisere *= smoothstep(0.28, 0.62, fin + 0.35 * (1.0 - age)) * refroidit * refroidit;
	float veines = pow(crete(nuage(UV * 0.29 + 0.37)), 9.0) * dedans * refroidit * smoothstep(1.0, 0.2, d);
	float ardent = lisere * 1.5 + veines * (1.0 + 2.0 * smoothstep(0.5, 0.8, fin));

	NORMAL = haut;
	ALBEDO = mix(vec3(0.030, 0.024, 0.019), vec3(0.010, 0.009, 0.009), brule);
	EMISSION = mix(feu, coeur, clamp(ardent - 0.35, 0.0, 1.0)) * ardent * 2.2;
	ALPHA = clamp(max(brule * 0.93 * reste, ardent), 0.0, 1.0) * COLOR.a;
}
