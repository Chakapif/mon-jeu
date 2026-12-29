shader_type spatial;
// Rochers de nature.gd, entiers. Ni trou, ni profondeur écrite ici : la carte graphique saute
// tout de suite ce qu'un autre cache. Un rocher qu'on mine passe à nature_roche_fendue.gdshader.
render_mode cull_disabled, diffuse_lambert, specular_disabled;
#include "res://scripts/nature_roche.gdshaderinc"

void vertex() {
	monde = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	nm = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	ALBEDO = couleur_du_dehors(UV);
	NORMAL_MAP = texture(relief, UV).rgb;
	NORMAL_MAP_DEPTH = 1.1;
	ROUGHNESS = 1.0;
	EMISSION = ALBEDO * lueur;
}
