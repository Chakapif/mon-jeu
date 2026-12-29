// Fiole de givre, au sol : le givre court en langues inégales, prend sur les grains de la
// terre, tient tant que les ennemis sont pris, puis fond en laissant le sol mouillé.
// Les plus longues langues touchent le bord de la zone ; aucune ne le passe.
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, skip_vertex_transform, diffuse_lambert, specular_schlick_ggx;
#include "sol.gdshaderinc"

uniform vec3 givre : source_color = vec3(0.60, 0.65, 0.68);
uniform vec3 glace : source_color = vec3(0.10, 0.14, 0.16);
uniform float gagne_s = 0.75;
uniform float tient_s = 3.0;
uniform float fond_s = 2.4;

void vertex() {
	VERTEX = poser(VERTEX, MODELVIEW_MATRIX);
	haut = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
}

void fragment() {
	float d = length(UV) / rayon;
	float gros = nuage(UV * 0.17);
	float moyen = nuage(UV * 0.52 + 0.31);
	float fin = nuage(UV * 1.45 + 0.13);
	float grain = nuage(UV * 4.3);

	// Jusqu'où va chaque langue : de la moitié de la zone à son bord exact.
	vec2 tordu = UV + (vec2(gros, moyen) - 0.5) * 2.4;
	float langue = autour(tordu, 3.0, 0.21) * 0.62 + autour(tordu, 8.0, d * 0.22 + 0.6) * 0.38;
	float jusqu = mix(0.52, 1.0, smoothstep(0.36, 0.60, langue)) - (moyen - 0.35) * 0.20;
	jusqu = min(jusqu, 0.985) * course(gagne_s) * 1.01;
	float reste = (jusqu - d) / 0.42;  // 1 au milieu, 0 au bout de la langue

	float fonte = clamp((age - tient_s) / fond_s, 0.0, 1.0);
	// Il prend d'abord sur ce qui dépasse. Vers le dehors, il ne reste que les grains.
	float prise = fin * 0.42 + grain * 0.30 + crete(moyen) * 0.28;
	float seuil = mix(0.66, 0.33, clamp(reste, 0.0, 1.0)) + fonte * 0.5 + smoothstep(0.55, 0.75, gros) * 0.13;
	float dans = smoothstep(0.0, 0.10, reste) * (1.0 - smoothstep(0.985, 1.0, d));
	float blanc = smoothstep(seuil - 0.05, seuil + 0.13, prise) * dans * (1.0 - smoothstep(0.75, 1.0, fonte));
	// Dessous, la terre gelée est plus sombre, et lisse par plaques.
	float gele = dans * smoothstep(0.05, 0.6, reste) * (1.0 - fonte) * mix(0.30, 0.62, smoothstep(0.50, 0.32, gros));
	float mouille = smoothstep(0.0, 0.25, (course(gagne_s) * 0.9 - d)) * smoothstep(0.1, 0.55, fonte) * (1.0 - smoothstep(0.7, 1.0, fonte))
			* 0.42 * smoothstep(0.62, 0.40, gros);

	NORMAL = normalize(haut + (VIEW_MATRIX * vec4(fin - 0.5, 0.0, grain - 0.5, 0.0)).xyz * 0.7);
	ALBEDO = mix(mix(vec3(0.018, 0.020, 0.018), glace, clamp(gele * 2.0, 0.0, 1.0)), givre * (0.55 + 0.6 * grain), blanc);
	ROUGHNESS = mix(0.30, 0.92, blanc);
	SPECULAR = mix(0.4, 0.15, blanc);
	ALPHA = clamp(max(max(blanc * mix(0.55, 0.88, clamp(reste, 0.0, 1.0)), gele), mouille), 0.0, 1.0) * COLOR.a;
}
