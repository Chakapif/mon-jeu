shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
// Une paroi scannée sous la pluie. L'image du scan donne les formes ; le grain, répété, donne le
// détail de près, pour une seule lecture de plus.

uniform sampler2D couleur : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D relief : hint_normal, filter_linear_mipmap;
uniform sampler2D grain : hint_default_white, filter_linear_mipmap;
uniform float motif = 9.0;      // combien de fois le grain se répète sur l'image
uniform vec3 teinte = vec3(0.62, 0.62, 0.62);

varying float dessus;

void vertex() {
	dessus = normalize(MODEL_NORMAL_MATRIX * NORMAL).y;
}

void fragment() {
	float g = texture(grain, UV * motif).r * 2.0;
	vec3 c = texture(couleur, UV).rgb;
	c = mix(vec3(dot(c, vec3(0.3, 0.59, 0.11))), c, 0.4);  // des scans de pays différents : une seule pierre, grise
	ALBEDO = c * teinte * mix(1.0, g, 0.75);
	NORMAL_MAP = texture(relief, UV).rgb;
	NORMAL_MAP_DEPTH = 0.9;
	ROUGHNESS = mix(0.78, 0.62, clamp(dessus, 0.0, 1.0)) + 0.12 * (g - 1.0);
	SPECULAR = 0.10;  // au-delà, ses arêtes mouillées, sous la lune, font de la neige
}
