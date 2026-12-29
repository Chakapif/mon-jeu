// Bombe fumigène, au sol : une nappe basse qui roule jusqu'au bord exact de la zone.
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, skip_vertex_transform, diffuse_lambert, specular_disabled;
#include "sol.gdshaderinc"

uniform vec3 fumee : source_color = vec3(0.52, 0.51, 0.48);
uniform float gagne_s = 0.8;
uniform float tient_s = 5.0;
uniform float part_s = 1.6;

void vertex() {
	VERTEX = poser(VERTEX, MODELVIEW_MATRIX);
	haut = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
}

void fragment() {
	float d = length(UV) / rayon;
	vec2 derive = vec2(age * 0.035, age * 0.012);
	float gros = nuage(UV * 0.11 - derive);
	float fin = nuage(UV * 0.31 + derive * 1.7);
	float n = gros * 0.6 + fin * 0.4;
	float front = course(gagne_s);
	float dedans = 1.0 - smoothstep(front - 0.10 - 0.05 * fin, front, d);
	float part = clamp((age - tient_s) / part_s, 0.0, 1.0);
	float epais = smoothstep(0.30 + part * 0.5, 0.62 + part * 0.4, n + 0.16 * smoothstep(0.6, 0.95, d));
	NORMAL = haut;
	ALBEDO = fumee * mix(0.55, 1.05, n);
	ALPHA = dedans * mix(0.10, 0.66, epais) * (1.0 - part) * COLOR.a;
}
