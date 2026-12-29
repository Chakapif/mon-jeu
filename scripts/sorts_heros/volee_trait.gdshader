// L'air fendu derrière chaque flèche d'une volée : un trait pâle, qui meurt avec le vol.
//   UV.y : 0 à la pointe, 1 au bout du trait
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
#include "volee.gdshaderinc"

uniform vec3 teinte : source_color = vec3(0.80, 0.78, 0.72);
uniform float opacite = 0.6;

varying float reste;

void vertex() {
	float t = age - INSTANCE_CUSTOM.x;
	float monte = INSTANCE_CUSTOM.z;
	float apres = monte > 0.5 ? t - vol_s : t;  // le trait survit un instant à la flèche
	reste = max(en_vol(t, monte), step(0.0, apres) * (1.0 - smoothstep(0.0, 0.14, apres)));
	VERTEX.y += (monte > 0.5 ? min(t, vol_s) * vitesse : avance(t, monte)) / max(length(MODEL_MATRIX[1].xyz), 0.001);
	VERTEX *= step(0.001, reste);
}

void fragment() {
	float bord = 1.0 - abs(UV.x * 2.0 - 1.0);
	float a = opacite * reste * bord * pow(1.0 - UV.y, 1.4);
	ALBEDO = teinte * a;
	ALPHA = a * 0.8;
}
