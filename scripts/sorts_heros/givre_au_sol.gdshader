// Le givre que laisse un sort du héros : ce n'est pas une zone, il n'a donc pas de bord.
// Des fougères de glace partent du centre, chacune s'arrête où elle veut ; entre elles, le
// sol se voit. Puis il fond et laisse la terre mouillée. Voir effets_lances/sol_givre.gdshader
// pour le givre d'une fiole, qui, lui, montre sa zone exacte.
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, skip_vertex_transform, diffuse_lambert, specular_schlick_ggx;
#include "res://scripts/effets_lances/sol.gdshaderinc"

uniform vec3 givre : source_color = vec3(0.60, 0.66, 0.70);
uniform vec3 glace : source_color = vec3(0.30, 0.40, 0.46);
uniform float gagne_s = 0.3;
uniform float tient_s = 1.0;
uniform float fond_s = 1.6;

void vertex() {
	VERTEX = poser(VERTEX, MODELVIEW_MATRIX);
	haut = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
}

void fragment() {
	float d = length(UV) / rayon;
	float gros = nuage(UV * 0.34);
	float fin = nuage(UV * 1.6);
	float grain = nuage(UV * 4.7);
	// La tige de chaque fougère, tordue, et ses folioles de travers.
	float cap = autour(UV + (gros - 0.5) * 0.30, 17.0, 0.31);
	float tige = pow(crete(cap), 4.0);
	float folioles = pow(crete(nuage(UV * 1.05 + (gros - 0.5) * 0.25)), 3.0);
	float plume = clamp(tige * 0.9 + folioles * (0.35 + 0.5 * cap) + (grain - 0.5) * 0.35, 0.0, 1.0);
	// Jusqu'où elle va : loin le long des tiges, presque rien entre deux.
	float portee = mix(0.30, 0.98, smoothstep(0.25, 0.85, cap * 0.6 + gros * 0.55));
	float front = course(gagne_s);
	float fonte = clamp((age - tient_s) / fond_s, 0.0, 1.0);
	float reste = front * portee - d;
	float pousse = smoothstep(0.0, 0.34, reste);
	float seuil = mix(0.72, 0.16, pousse) + fonte * 0.95;
	float blanc = smoothstep(seuil - 0.10, seuil + 0.26, plume) * smoothstep(0.0, 0.05, reste);
	float film = pousse * (1.0 - fonte) * 0.22;
	float mouille = smoothstep(0.0, 0.3, portee - d) * smoothstep(0.1, 0.6, fonte) * (1.0 - smoothstep(0.7, 1.0, fonte)) * 0.36;
	float paillette = smoothstep(0.82, 0.90, nuage(UV * 5.3 + VIEW.xy * 0.4)) * blanc;

	NORMAL = normalize(haut + (VIEW_MATRIX * vec4(fin - 0.5, 0.0, plume - 0.5, 0.0)).xyz * 0.7);
	ALBEDO = mix(mix(vec3(0.02, 0.022, 0.02), glace, clamp(film * 3.0, 0.0, 1.0)), givre * mix(0.75, 1.05, fin), blanc);
	ROUGHNESS = mix(0.25, 0.7, blanc);
	SPECULAR = 0.5;
	EMISSION = givre * paillette * 0.5;
	ALPHA = clamp(max(max(blanc * mix(0.55, 0.85, fin), film), mouille), 0.0, 1.0) * COLOR.a;
}
