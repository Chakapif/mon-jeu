shader_type spatial;
// Une moitié d'un rocher de nature.gd, fendu à la pioche : dehors comme nature_roche.gdshader,
// et dans la cassure la même pierre, plus claire.
render_mode cull_disabled, diffuse_lambert, specular_disabled;
#define AVEC_RELIEF
#include "res://scripts/nature_roche.gdshaderinc"

// Toute son image, d'un seul ton : la même couleur d'un bord à l'autre de la cassure.
vec3 couleur_moyenne(vec2 uv) {
	vec3 c = textureLod(image, vec2(0.5), 12.0).rgb;
	return mix(vec3(dot(c, vec3(0.3, 0.59, 0.11))), c, saturation) * teinte;
}

#include "res://scripts/rocher_cassure.gdshaderinc"

void vertex() {
	point = VERTEX;
	oeil = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
	metres = length(MODEL_MATRIX[0].xyz);
	monde = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	nm = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}
