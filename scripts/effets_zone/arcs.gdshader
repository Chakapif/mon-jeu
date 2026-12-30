// Les éclairs qui s'enroulent autour du rayon. Des rubans face à la caméra ; UV.x : son
// numéro, UV.y : long, de 0 à 1 ; UV2.x : de quel côté du ruban.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
#include "rayon.gdshaderinc"

uniform vec3 magie : source_color = vec3(0.4, 0.2, 1.0);

varying float cote;
varying float vif;

float hasard(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

vec3 brin(float s, float n) {
	float saccade = floor(TIME * 16.0 + n * 0.37);
	float a = n * 1.9 + s * mix(6.0, 13.0, hasard(vec2(n, 1.0))) - TIME * 9.0;
	a += (hasard(vec2(floor(s * 48.0 + 0.5), saccade + n)) - 0.5) * 0.45;
	vec3 ici = axe_du_rayon(s);
	vec3 long = normalize(fin - foyer);
	vec3 travers = normalize(cross(vec3(0.0, 1.0, 0.0), long));
	float r = grosseur_en(s) * (1.04 + 0.2 * hasard(vec2(floor(s * 48.0 + 0.5) + 7.0, saccade - n))) + 0.04;
	return ici + (travers * cos(a) + vec3(0.0, 1.0, 0.0) * sin(a)) * r;
}

void vertex() {
	vec3 ici = (MODELVIEW_MATRIX * vec4(brin(UV.y, UV.x), 1.0)).xyz;
	vec3 apres = (MODELVIEW_MATRIX * vec4(brin(UV.y + 1.0 / 48.0, UV.x), 1.0)).xyz;
	vec3 travers = normalize(cross(apres - ici, ici) + vec3(0.0001));
	cote = UV2.x;
	vif = ouverture(UV.y) * step(0.35, hasard(vec2(floor(TIME * 11.0), UV.x))) * step(UV.y, age / part_s);
	POSITION = PROJECTION_MATRIX * vec4(ici + travers * cote * 0.075, 1.0);
}

void fragment() {
	float c = 1.0 - abs(cote);
	ALBEDO = (magie * pow(c, 1.5) * 0.6 + mix(magie, vec3(1.0), 0.3) * smoothstep(0.6, 0.95, c) * 0.55) * vif;
}
