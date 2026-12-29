// Bombe de choc, au sol : l'onde plaque l'herbe vers l'extérieur jusqu'au bord de la
// zone, arrache la terre au centre et la fend. La terre reste à nu, puis s'efface.
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, skip_vertex_transform, diffuse_lambert, specular_disabled;
#include "sol.gdshaderinc"

uniform sampler2D terre : source_color, filter_linear_mipmap, repeat_enable;
uniform vec3 herbe_couchee : source_color = vec3(0.62, 0.66, 0.38);
uniform float onde_s = 0.3;
uniform float marque_s = 6.5;

void vertex() {
	VERTEX = poser(VERTEX, MODELVIEW_MATRIX);
	haut = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
}

void fragment() {
	float d = length(UV) / rayon;
	float front = course(onde_s);
	float dedans = 1.0 - smoothstep(front - 0.02, front, d);
	float gros = nuage(UV * 0.17);
	float fin = nuage(UV * 0.73);
	// Brins couchés : des traits fins, tous tournés vers l'extérieur.
	vec2 flou = UV + (vec2(gros, fin) - 0.5) * 1.3;
	float brins = autour(flou, 29.0, d * 1.9);
	float gerbes = autour(flou, 7.0, d * 0.45);

	// Le cratère : la terre jaillie s'étire en rayons irréguliers.
	float cratere = smoothstep(0.62, 0.34, d + (gros - 0.5) * 0.35 - (gerbes - 0.5) * 0.75);
	// Au bord exact, un bourrelet de terre poussée jusque-là.
	float bourrelet = smoothstep(0.78, 0.97, d + (gros - 0.5) * 0.35 + (fin - 0.5) * 0.22) * smoothstep(1.0, 0.985, d)
			* smoothstep(0.40, 0.60, gerbes * 0.4 + fin * 0.6);
	float nue = max(cratere, bourrelet * 0.85) * dedans;
	float fente = pow(crete(autour(UV, 6.0, d * 0.5 + 0.2)), 16.0) * smoothstep(0.75, 0.1, d);
	fente = max(fente, pow(crete(gros), 22.0) * cratere);

	float couche = dedans * (1.0 - nue) * smoothstep(0.15, 0.4, d);
	float clair = smoothstep(0.35, 0.70, brins * 0.75 + fin * 0.25);
	float vague = exp(-abs(front - d) * 9.0) * (1.0 - smoothstep(onde_s, onde_s + 0.4, age));

	vec3 sol = texture(terre, UV / 2.3 + hasard).rgb * mix(0.55, 1.05, fin);
	sol *= 1.0 - 0.85 * clamp(fente, 0.0, 1.0);
	vec3 verdure = mix(vec3(0.055, 0.075, 0.025), herbe_couchee * 0.6, clair);
	float reste = 1.0 - smoothstep(marque_s * 0.6, marque_s, age + gros * 1.4);

	NORMAL = haut;
	ALBEDO = mix(verdure, sol, nue / max(nue + couche * 0.4, 0.001));
	ALPHA = clamp(nue * 0.95 + couche * (0.42 * clair * smoothstep(0.30, 0.62, gros * 0.6 + fin * 0.4) + 0.55 * vague * (0.4 + 0.6 * clair)), 0.0, 1.0) * reste * COLOR.a;
}
