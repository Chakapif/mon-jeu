// Les gouttes que le front du torrent projette devant lui, sans arrêt tant qu'il avance.
// Le maillage est une petite boule. INSTANCE_CUSTOM : où en travers (de -1 à 1), puis trois tirages.
shader_type spatial;
render_mode shadows_disabled, diffuse_lambert;
#include "coup_matieres.gdshaderinc"

uniform float demi = 4.5;
uniform float front = 19.0;
uniform float haut_m = 3.0;
uniform float reste = 1.0;

void vertex() {
	vec4 h = INSTANCE_CUSTOM;
	float vie = mix(0.45, 0.85, h.y);
	float t = fract(TIME / vie + h.z) * vie;
	vec3 elan = vec3((h.w - 0.5) * 3.0, mix(2.0, 5.5, h.z), mix(0.5, 3.0, h.y));
	vec3 ou = vec3(h.x * demi * 0.9, haut_m * mix(0.3, 0.9, h.w), front - 1.4) + elan * t - vec3(0.0, 6.5 * t * t, 0.0);
	float gros = mix(0.05, 0.17, h.w * h.w) * step(0.02, ou.y) * step(0.5, reste) * step(2.5, front);
	VERTEX = VERTEX * gros * vec3(1.0, 1.25, 1.0) + ou;
}

void fragment() {
	if (trop_pres(FRAGCOORD.xy, length(VERTEX))) {
		discard;
	}
	float mince = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 1.5);
	ALBEDO = acide_mat(0.15);
	EMISSION = acide_luit(0.15, mince);
	ROUGHNESS = 0.1;
	SPECULAR = 0.7;
}
