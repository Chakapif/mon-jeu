// Aimant, au sol : la limaille de fer se range en lignes vers le centre et la terre
// file avec elle, depuis le bord exact de la zone. Restent des trous et des griffures.
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, skip_vertex_transform, diffuse_lambert, specular_schlick_ggx;
#include "sol.gdshaderinc"

uniform sampler2D terre : source_color, filter_linear_mipmap, repeat_enable;
uniform float tient_s = 1.5;
uniform float reste_s = 2.6;

void vertex() {
	VERTEX = poser(VERTEX, MODELVIEW_MATRIX);
	haut = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
}

void fragment() {
	float d = length(UV) / rayon;
	float t = min(age, tient_s);
	// Tout glisse vers le centre, de plus en plus vite.
	float file = d + t * t * 0.32 + t * 0.22;
	float tourne = (1.0 - d) * t * 0.05;
	vec2 vu = mat2(vec2(cos(tourne), sin(tourne)), vec2(-sin(tourne), cos(tourne))) * UV;
	float gros = nuage(UV * 0.12);
	float fin = nuage(vu * 0.63);
	vec2 flou = vu + (vec2(gros, fin) - 0.5) * 1.1;
	float limaille = autour(flou, 34.0, file * 1.7);
	float sillons = autour(flou, 9.0, file * 0.5 + 0.3);

	float montre = smoothstep(0.0, 0.12, age) * (1.0 - smoothstep(tient_s, tient_s + reste_s, age + gros * 0.8));
	// Le bord : une ligne de terre soulevée, qui part ensuite vers l'intérieur.
	float ligne = smoothstep(0.90, 0.985, d + (gros - 0.5) * 0.16 + (fin - 0.5) * 0.08) * smoothstep(1.0, 0.988, d)
			* smoothstep(0.38, 0.62, sillons * 0.4 + fin * 0.6);
	ligne *= 1.0 - smoothstep(tient_s * 0.75, tient_s + 0.3, age);
	float dedans = 1.0 - smoothstep(0.97, 1.0, d);
	float traits = smoothstep(0.60, 0.72, limaille) * smoothstep(1.05, 0.35, d) * dedans;
	float creux = smoothstep(0.48, 0.72, sillons) * smoothstep(1.0, 0.55, d + (gros - 0.5) * 0.5) * dedans;
	float tas = smoothstep(0.16, 0.05, d + (gros - 0.5) * 0.08) * smoothstep(0.3, 1.0, age);

	// Là où les mottes se sont arrachées, du plus près au plus loin : la terre est à nu.
	float trou = smoothstep(0.57, 0.72, nuage(UV * 0.15 + 0.37) * 0.62 + nuage(UV * 0.77) * 0.38) * dedans * smoothstep(0.02, 0.14, age - d * 0.32);

	vec3 sol = texture(terre, vu / 2.3 + hasard).rgb;
	sol = mix(sol, texture(terre, UV / 1.7 + hasard).rgb * mix(0.85, 0.5, trou), trou);
	vec3 fer = vec3(0.085, 0.078, 0.070);
	float noir = clamp(traits * 0.9 + tas * 0.5, 0.0, 1.0);
	NORMAL = haut;
	ALBEDO = mix(sol * mix(0.6, 1.0, limaille), fer, noir);
	ROUGHNESS = mix(1.0, 0.35, noir);
	SPECULAR = 0.5;
	ALPHA = clamp(max(max(max(creux * 0.62, trou * 0.85), traits * 0.8), max(ligne * 0.85, tas)), 0.0, 1.0) * montre * COLOR.a;
}
