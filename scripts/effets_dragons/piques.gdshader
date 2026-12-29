// Les pics de roche que le coup fait jaillir du sol, puis qui s'écroulent. Départ : leur
// pied ; colonne x : vers où ils penchent ; y : naissance, durée, hauteur ; z.z : leur tour.
// CUSTOM0 : le milieu de chaque face et son tirage : elles se détachent une à une.
shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled, skip_vertex_transform;
#include "nuee.gdshaderinc"

uniform sampler2D matiere : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform vec3 teinte : source_color = vec3(1.0);
uniform vec3 lueur : source_color = vec3(1.0, 0.36, 0.09);
uniform float chaud = 1.0;
uniform float sort_s = 0.09;

varying vec3 repos;
varying float t_ici;
varying float tirage;

void vertex() {
	vec3 y = MODEL_MATRIX[1].xyz;
	tirage = INSTANCE_CUSTOM.x;
	float t = vecu(y.x, y.y, tirage);
	t_ici = t;
	float h = y.z;
	repos = VERTEX * h;
	float tour = MODEL_MATRIX[2].z;
	mat3 r = mat3(vec3(cos(tour), 0.0, sin(tour)), vec3(0.0, 1.0, 0.0), vec3(-sin(tour), 0.0, cos(tour)));
	vec3 p = r * VERTEX * h * vec3(INSTANCE_CUSTOM.w, 1.0, INSTANCE_CUSTOM.w);
	vec3 face = r * CUSTOM0.xyz * h * vec3(INSTANCE_CUSTOM.w, 1.0, INSTANCE_CUSTOM.w);
	// Il sort d'un coup, dépasse un peu, se tasse.
	float k = clamp(t / sort_s, 0.0, 1.0);
	float haut = k * (2.0 - k) + 0.09 * sin(min(t / sort_s, 3.0) * 2.2) * step(1.0, t / sort_s);
	// Puis chaque face tombe, du haut vers le bas.
	float part = clamp((t / y.y - 0.45) / 0.55, 0.0, 1.0);
	float c = CUSTOM0.w;
	float lache = max(part * 1.5 - 0.5 * (1.0 - face.y / h) - 0.25 * c, 0.0);
	vec3 dehors = normalize(vec3(face.x, 0.02, face.z)) * (0.5 + c) + (r * vec3(c - 0.5, 0.0, fract(c * 9.0) - 0.5));
	p = mix(p, face + (p - face) * (1.0 - 0.4 * lache), step(0.001, lache));
	p += dehors * lache * 0.9 - vec3(0.0, 5.0 * lache * lache * h, 0.0);
	p.y -= (1.0 - haut) * h * 1.15;
	// Penché vers le dehors, d'autant plus qu'on monte.
	p.xz += MODEL_MATRIX[0].xz * max(p.y, 0.0);
	vec3 ou = MODEL_MATRIX[3].xyz + p;
	VERTEX = t < 0.0 ? vec3(0.0, 0.0, 10.0) : (VIEW_MATRIX * vec4(ou, 1.0)).xyz;
	NORMAL = normalize((VIEW_MATRIX * vec4(r * NORMAL, 0.0)).xyz);
}

void fragment() {
	vec4 n = texture(bruit, repos.xy * 0.35 + repos.z * 0.3 + tirage);
	vec3 roche = texture(matiere, vec2(repos.x + repos.z, repos.y) * 0.45 + tirage).rgb * teinte;
	float pied = 1.0 - smoothstep(0.0, 0.5, repos.y);
	ALBEDO = roche * (0.7 + 0.6 * n.r) * mix(1.0, 0.55, pied);
	ROUGHNESS = 1.0;
	// La braise ne tient que par morceaux, surtout près du sol.
	float veine = smoothstep(0.68, 0.86, n.b) * smoothstep(0.38, 0.62, n.r) * mix(1.0, 0.12, smoothstep(0.3, 1.7, repos.y));
	EMISSION = lueur * chaud * (veine * 2.0 + 0.7 * pied * n.b) * exp(-max(t_ici, 0.0) * 1.6);
}
