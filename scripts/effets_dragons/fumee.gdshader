// Fumée et poussière : des bouffées qui montent, gonflent et se trouent. Éclairées par le
// haut, et par la braise d'en dessous quand elles naissent du feu.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, skip_vertex_transform;
#include "nuee.gdshaderinc"

uniform sampler2D planche : source_color, filter_linear_mipmap, repeat_disable;  // 8 × 8 images
uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform vec3 teinte : source_color = vec3(0.1, 0.09, 0.085);
uniform vec3 lueur : source_color = vec3(1.0, 0.36, 0.09);
uniform float braise = 0.0;
uniform float opacite = 0.7;
uniform float lumiere = 1.5;
uniform float jour = 1.0;    // la nuit, seule la braise l'éclaire (nuees.gd)
uniform float pres_m = 3.5;  // plus près de la caméra que cela, elle s'efface
uniform vec3 vent = vec3(0.4, 0.0, 0.2);

varying float vie;
varying float image;
varying float tirage;
varying float voile;
varying vec2 coin;

void vertex() {
	vec3 y = MODEL_MATRIX[1].xyz;
	tirage = INSTANCE_CUSTOM.x;
	float t = vecu(y.x, y.y, tirage);
	vie = clamp(t / y.y, 0.0, 1.0);
	vec3 ou = voler(MODEL_MATRIX[3].xyz, MODEL_MATRIX[0].xyz, MODEL_MATRIX[2].xyz, max(t, 0.0), y.y);
	ou += vent * max(t, 0.0) * vie;
	float grand = t < 0.0 ? 0.0 : y.z * (0.45 + 0.55 * (1.0 - exp(-t * 6.0))) * (1.0 + INSTANCE_CUSTOM.y * vie);
	float angle = tirage * TAU + MODEL_MATRIX[2].z * t;
	coin = mat2(vec2(cos(angle), sin(angle)), vec2(-sin(angle), cos(angle))) * VERTEX.xy;
	vec3 vue = (VIEW_MATRIX * vec4(ou, 1.0)).xyz;
	voile = smoothstep(pres_m * 0.25, pres_m, -vue.z);
	float rapproche = clamp(1.0 - grand * 0.3 / max(-vue.z, 0.1), 0.4, 1.0);  // le sol ne la tranche plus
	VERTEX = (vue + vec3(coin * grand, 0.0)) * rapproche * step(0.002, voile);
	image = abs(mod(tirage * 126.0 + t * 13.0, 126.0) - 63.0);
}

vec4 lire(float n, vec2 uv) {
	n = clamp(floor(n), 0.0, 63.0);
	return texture(planche, (uv + vec2(mod(n, 8.0), floor(n / 8.0))) / 8.0);
}

void fragment() {
	vec2 uv = (UV - 0.5) * 0.74 + 0.5;  // les bords de chaque image sont vides
	vec4 t = mix(lire(image, uv), lire(image + 1.0, uv), fract(image));
	float n = texture(bruit, UV * 0.4 + tirage * 3.7 + vec2(0.0, vie * 0.12)).r;
	// Des bords perdus, jamais une boule. Rien ne dépasse le rond : son maillage s'y arrête.
	float rond = 1.0 - smoothstep(0.06, 0.5, length(UV - 0.5) + max(n - 0.38, 0.0) * 0.6);
	float plein = clamp(t.a * (0.5 + 1.1 * n) * 1.7, 0.0, 1.0) * rond;
	float troue = 0.7 * vie * vie;
	float a = smoothstep(troue, troue + 0.7, plein) * opacite * voile;
	a *= smoothstep(0.0, 0.08, vie) * (1.0 - smoothstep(0.45, 1.0, vie));
	float clarte = clamp(0.42 + coin.y * 0.8 + (t.r - 0.45) * 0.9 + (n - 0.45) * 1.1, 0.0, 1.0);
	ALBEDO = teinte * mix(0.35, 1.3, clarte) * lumiere * jour;
	ALBEDO += lueur * braise * exp(-vie * 5.0) * smoothstep(0.25, 0.7, n) * (1.0 - clarte) * 2.2;
	ALPHA = clamp(a, 0.0, 1.0);
}
