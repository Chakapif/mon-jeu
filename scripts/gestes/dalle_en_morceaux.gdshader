shader_type spatial;
// Une dalle en morceaux sans décor : la couleur de chaque morceau, et un trait sombre entre eux.

#include "res://scripts/gestes/morceaux.gdshaderinc"

void vertex() {
	PLACER_LE_MORCEAU
}

void fragment() {
	ALBEDO = teinte_du_morceau * (1.0 - 0.4 * smoothstep(0.08, 0.02, UV2.y));
	EMISSION = vec3(0.5, 0.15, 0.8) * allume * (0.3 + exp(-UV2.y * 8.0));
	ROUGHNESS = 1.0;
}
