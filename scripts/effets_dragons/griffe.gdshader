// Trois sillons ouverts par un coup de griffe : le fond noir, la terre retournée en lèvres
// des deux côtés. UV.x : d'un bord à l'autre d'un sillon ; UV.y : le long, dans le sens du
// coup. COLOR.r : quand la griffe y passe, de 0 à 1. Avant le coup (« age » négatif), un trait
// de braise s'allonge à leur place, jusqu'à « trace ».
shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled, skip_vertex_transform;

uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform sampler2D terre : source_color, filter_linear_mipmap, repeat_enable;
uniform vec3 teinte_terre : source_color = vec3(1.0);
uniform vec3 suie : source_color = vec3(0.02, 0.017, 0.015);
uniform vec3 braise : source_color = vec3(0.82, 0.34, 0.11);
uniform float age = 0.0;
uniform float trace = 0.0;
uniform float ouvre_s = 0.14;
uniform float reste_s = 3.0;
uniform float bosse_m = 0.24;

varying vec3 place;
varying float la;
varying float ouvert;

void vertex() {
	float t = age - COLOR.r * ouvre_s;
	ouvert = age < 0.0 ? 0.0 : smoothstep(0.0, 0.05, t);
	float annonce = smoothstep(COLOR.r * 0.85, COLOR.r * 0.85 + 0.08, trace);
	la = max(ouvert, annonce) * (1.0 - smoothstep(reste_s * 0.6, reste_s, age));
	float x = abs(UV.x * 2.0 - 1.0);
	float n = textureLod(bruit, VERTEX.xz * 0.6, 0.0).r;
	float levre = smoothstep(0.25, 0.55, x) * (1.0 - smoothstep(0.7, 1.0, x));
	float bout = smoothstep(0.0, 0.12, UV.y) * (1.0 - smoothstep(0.8, 1.0, UV.y));
	place = VERTEX;
	VERTEX.y += 0.03 + bosse_m * levre * bout * (0.4 + 1.2 * n) * la * mix(0.25 * trace, 1.0, ouvert);
	VERTEX = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz * 0.99;
}

void fragment() {
	vec3 n = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	NORMAL = n.z < 0.0 ? -n : n;
	float x = abs(UV.x * 2.0 - 1.0);
	float g = texture(bruit, place.xz * 1.3).r;
	float bout = smoothstep(0.0, 0.1, UV.y) * (1.0 - smoothstep(0.75, 1.0, UV.y + (g - 0.5) * 0.3));
	float fond = 1.0 - smoothstep(mix(0.02, 0.12, ouvert), mix(0.12 + 0.12 * trace, 0.42, ouvert), x + (g - 0.5) * 0.25);
	ALBEDO = mix(texture(terre, place.xz * 0.4).rgb * teinte_terre * (0.5 + 0.8 * g), suie * 0.5, fond);
	EMISSION = braise * fond * mix(0.6 + 1.6 * trace * trace, exp(-max(age, 0.0) * 1.4) * 1.6, ouvert) * (0.4 + g);
	ALPHA = la * bout * mix(max(fond, 0.8 * trace * (1.0 - smoothstep(0.3, 0.6, x + (g - 0.5) * 0.5))), 1.0 - smoothstep(0.7, 1.0, x + (g - 0.5) * 0.5), ouvert);
}
