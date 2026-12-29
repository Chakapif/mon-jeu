// Un gros bloc qui tombe du ciel et se plante (choc.gd) : la même roche que les dalles, et la
// chaleur ou le froid de sa matière sur ce qui fend l'air et dans ses fissures.
shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_schlick_ggx, shadows_disabled, fog_disabled;
#include "roche_vue.gdshaderinc"

uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform vec3 cassure : source_color = vec3(0.09, 0.08, 0.07);
uniform vec3 magie : source_color = vec3(0.0);
uniform float chaud = 1.0;
uniform vec3 chute = vec3(0.0, -1.0, 0.0);  // vers où il tombe, dans le monde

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
	float avant = clamp(dot(NORMAL, (VIEW_MATRIX * vec4(chute, 0.0)).xyz) * 0.5 + 0.5, 0.0, 1.0);
	float gros = texture(bruit, grain * 0.31 + 0.2).r;
	float fin = texture(bruit, grain * 1.9).r;
	// Des fissures irrégulières, presque refermées à l'arrière ; devant, la croûte rougit.
	float creux = pow(texture(bruit, grain * 1.15 + (fin - 0.5) * 0.10 + 0.4).b, 7.0) * smoothstep(0.30, 0.62, gros) * mix(0.35, 1.5, avant);
	float croute = pow(avant, 2.6) * smoothstep(0.25, 0.75, gros * 0.6 + fin * 0.5);
	ALBEDO *= mix(0.55, 1.0, fin);
	EMISSION = magie * chaud * (creux * 2.2 + croute * 1.1 + 0.02);
}
