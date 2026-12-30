shader_type spatial;
// Une moitié d'un rocher KayKit fendu à la pioche : son dessin dehors, et dans la cassure la
// même couleur, en vraie pierre et plus claire.
render_mode cull_disabled;
uniform sampler2D dessin : source_color, filter_linear_mipmap;
uniform float lueur = 0.0;

vec3 couleur_du_dehors(vec2 uv) {
	return texture(dessin, uv).rgb;
}

// Une palette : à cet endroit du dessin, sa couleur est déjà unie.
vec3 couleur_moyenne(vec2 uv) {
	return texture(dessin, uv).rgb;
}

#include "res://scripts/rocher_cassure.gdshaderinc"

void vertex() {
	point = VERTEX;
	oeil = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
	metres = length(MODEL_MATRIX[0].xyz);
}
