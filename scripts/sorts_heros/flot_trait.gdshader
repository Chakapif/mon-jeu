// L'air fendu derrière chaque flèche du flot : un trait court et fin, en pointe aux deux bouts.
//   UV.y : 0 à la flèche, 1 au bout du trait
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
#include "flot.gdshaderinc"

uniform vec3 teinte : source_color = vec3(0.80, 0.78, 0.72);
uniform float opacite = 0.5;
uniform float long_m = 2.2;

varying float reste;

void vertex() {
	float t = age - INSTANCE_CUSTOM.x;
	float loin = INSTANCE_CUSTOM.z;
	float fait = parcouru(t, loin);
	// Il ne passe jamais derrière l'arc, et meurt aussitôt la flèche plantée.
	reste = step(0.0, t) * (1.0 - smoothstep(0.0, 0.08, t - loin / vitesse));
	VERTEX.y = (fait - UV.y * min(long_m, fait)) / max(length(MODEL_MATRIX[1].xyz), 0.001);
	VERTEX *= step(0.001, reste);
}

void fragment() {
	float large = smoothstep(0.0, 0.25, UV.y) * (1.0 - UV.y);
	float bord = clamp(1.0 - abs(UV.x * 2.0 - 1.0) / max(large, 0.001), 0.0, 1.0);
	float a = opacite * reste * bord * smoothstep(0.0, 0.15, UV.y) * (1.0 - UV.y);
	ALBEDO = teinte * a;
	ALPHA = a * 0.8;
}
