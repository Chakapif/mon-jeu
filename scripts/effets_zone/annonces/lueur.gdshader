// La lumière du boss monte des fentes, de plus en plus haut jusqu'au coup. Des carrés debout sur le bord
// des morceaux (sol_brise.gd, rideaux()) ; UV.y : hauteur, de 0 à 1.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
#include "annonce.gdshaderinc"

uniform float haut_m = 0.7;

varying float force;
varying vec2 lu;

void vertex() {
	force = max(smoothstep(0.35, 1.0, travail(VERTEX.xz)), 0.55 * eclaire(VERTEX.xz));
	lu = vec2(VERTEX.x + VERTEX.z, UV.y);
	VERTEX.y += sol_a(VERTEX.xz) + UV.y * haut_m * (0.4 + 0.6 * force) * dans_la_limite((MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz);
}

void fragment() {
	float n = texture(bruit, vec2(lu.x * 0.3, lu.y * 0.1 - TIME * 0.16)).b;
	float ici = texture(bruit, vec2(lu.x * 0.09, 0.4)).r;
	ALBEDO = lueur * pow(1.0 - lu.y, 2.2) * smoothstep(0.2, 0.75, n) * smoothstep(0.35, 0.65, ici) * force * (0.7 + 0.5 * rayonne);
}
