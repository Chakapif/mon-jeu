// Fiole de givre, au sol : le givre gagne l'herbe en fougères jusqu'au bord de la
// zone, tient tant que les ennemis sont pris, puis fond en laissant le sol mouillé.
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, skip_vertex_transform, diffuse_lambert, specular_schlick_ggx;
#include "sol.gdshaderinc"

uniform vec3 givre : source_color = vec3(0.56, 0.65, 0.71);
uniform vec3 glace : source_color = vec3(0.36, 0.52, 0.62);
uniform float gagne_s = 0.75;
uniform float tient_s = 3.0;
uniform float fond_s = 2.4;

void vertex() {
	VERTEX = poser(VERTEX, MODELVIEW_MATRIX);
	haut = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
}

void fragment() {
	float d = length(UV) / rayon;
	float gros = nuage(UV * 0.21);
	float fin = nuage(UV * 0.83);
	// Des fougères : les nervures partent du centre, les folioles les croisent.
	float nervures = crete(autour(UV + (fin - 0.5) * 0.5, 13.0, d * 0.45));
	float folioles = crete(nuage(UV * 0.47 + (gros - 0.5) * 0.35));
	float fougere = max(nervures * nervures, folioles * folioles * folioles);

	float fonte = clamp((age - tient_s) / fond_s, 0.0, 1.0);
	float front = course(gagne_s) * 1.02;
	// Le bord avance en pointes, puis s'arrête net à la zone.
	float pousse = smoothstep(0.0, 0.16, front - d - (1.0 - fougere) * 0.14 * (1.0 - smoothstep(0.75, 1.0, front)));
	pousse *= 1.0 - smoothstep(0.985, 1.0, d);
	float seuil = mix(0.36, 0.50, d) + smoothstep(0.50, 0.72, gros) * 0.28 * (1.0 - smoothstep(0.75, 0.95, d)) + fonte * fonte * 0.95;
	float couvre = pousse * smoothstep(seuil - 0.12, seuil + 0.22, fougere * 0.75 + fin * 0.4);
	// Au bord exact, une croûte plus épaisse.
	float croute = smoothstep(0.93, 0.975, d + (fin - 0.5) * 0.05) * pousse * (1.0 - smoothstep(0.0, 0.5, fonte));
	float film = pousse * mix(0.42, 0.16, smoothstep(0.35, 0.7, gros)) * (1.0 - fonte);
	float blanc = clamp(couvre * (0.45 + 0.65 * fougere) + croute * 0.55 * smoothstep(0.35, 0.6, fin), 0.0, 1.0);
	float mouille = pousse * smoothstep(0.1, 0.6, fonte) * (1.0 - smoothstep(0.75, 1.0, fonte)) * 0.34 * smoothstep(0.62, 0.38, gros);
	// Des paillettes qui changent avec le regard.
	float paillette = smoothstep(0.80, 0.88, nuage(UV * 2.9 + VIEW.xy * 0.35)) * blanc;

	NORMAL = normalize(haut + (VIEW_MATRIX * vec4(fin - 0.5, 0.0, fougere - 0.5, 0.0)).xyz * 0.5);
	ALBEDO = mix(mix(vec3(0.02, 0.025, 0.02), glace * 0.7, clamp(film * 2.2, 0.0, 1.0)), givre, blanc);
	ROUGHNESS = mix(0.22, 0.6, blanc);
	SPECULAR = 0.5;
	EMISSION = givre * paillette * 0.7;
	ALPHA = clamp(max(max(blanc * 0.86, film), mouille), 0.0, 1.0) * COLOR.a;
}
