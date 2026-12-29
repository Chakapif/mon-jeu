// Un gros bloc qui tombe du ciel et se plante (choc.gd) : la même roche que les dalles, et la
// chaleur ou le froid de sa matière dans ses creux.
shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_schlick_ggx, shadows_disabled, fog_disabled;
#include "roche_vue.gdshaderinc"

uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform vec3 cassure : source_color = vec3(0.09, 0.08, 0.07);
uniform vec3 magie : source_color = vec3(0.0);
uniform float chaud = 1.0;

varying vec2 grain;
varying float face;

void vertex() {
	grain = grain_de_roche(VERTEX * 1.6, NORMAL);
	face = CUSTOM0.w;
}

void fragment() {
	float clarte;
	float rugueux;
	roche_vue(bruit, grain, face, VERTEX, NORMAL, clarte, rugueux);
	ALBEDO = cassure * clarte * 0.75;
	ROUGHNESS = rugueux;
	SPECULAR = 0.3;
	float creux = pow(texture(bruit, grain * 0.7 + 0.4).b, 5.0);
	EMISSION = magie * chaud * (creux * 1.8 + 0.04);
}
