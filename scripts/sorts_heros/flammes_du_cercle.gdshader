// Le feu au bord du cercle des météores : des foyers inégaux, comme une herbe qui prend mal.
// Une flamme par instance, debout, tournée vers la caméra. Toutes viennent de la même image
// filmée ; un bruit qui monte la déchire, et sa largeur, sa hauteur et son allure changent :
// on ne revoit pas deux fois la même.
//   place : son pied ; échelle x : hauteur (m) ; y : largeur / hauteur ; z : 1 + tirage
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform sampler2D planche : filter_linear_mipmap, repeat_disable;  // 16 × 4 images
uniform sampler2D nuages : filter_linear_mipmap, repeat_enable;
uniform vec3 fonce : source_color = vec3(0.42, 0.05, 0.01);
uniform vec3 orange : source_color = vec3(1.0, 0.34, 0.06);
uniform vec3 coeur : source_color = vec3(1.0, 0.74, 0.34);
uniform float age = 0.0;
uniform float meurt_a = 1000000.0;  // l'âge où le cercle s'éteint
uniform float energie = 1.15;

varying float image;
varying float force;
varying float tirage;
varying float t;

void vertex() {
	float haut = length(MODEL_MATRIX[0].xyz);
	float large = length(MODEL_MATRIX[1].xyz);
	tirage = length(MODEL_MATRIX[2].xyz) - 1.0;
	t = age * mix(0.75, 1.2, fract(tirage * 7.0)) + tirage * 50.0;
	// Elle prend, forcit, retombe, reprend : chacune à son heure.
	float vive = 0.62 + 0.26 * sin(t * 2.1 + tirage * 40.0) + 0.16 * sin(t * 5.3 + tirage * 90.0);
	vive *= smoothstep(0.0, 0.5, age - 0.35 * tirage) * (1.0 - smoothstep(0.0, 1.4, age - meurt_a - 0.6 * tirage));
	vec3 pied = MODEL_MATRIX[3].xyz;
	vec3 cote = normalize(cross(vec3(0.0, 1.0, 0.0), INV_VIEW_MATRIX[2].xyz));
	float sens = fract(tirage * 5.0) > 0.5 ? 1.0 : -1.0;
	vec2 p = vec2(VERTEX.x * sens * large, VERTEX.y + 0.42) * haut * vec2(sqrt(max(vive, 0.0)), vive);
	vec3 ou = pied + cote * p.x + vec3(0.0, p.y, 0.0);
	ou.xz += vec2(0.34, 0.16) * p.y * (0.7 + 0.5 * sin(age * 1.7 + pied.x * 0.6));  // le même vent pour toutes
	vec3 vue = (VIEW_MATRIX * vec4(ou, 1.0)).xyz;
	POSITION = PROJECTION_MATRIX * vec4(vue * 0.985, 1.0);
	image = mod(t * 24.0, 64.0);
	force = smoothstep(0.02, 0.3, vive) * smoothstep(0.7, 2.0, -vue.z);
}

float lire(float n, vec2 uv) {
	n = mod(floor(n), 64.0);
	vec4 c = texture(planche, (uv + vec2(mod(n, 16.0), floor(n / 16.0))) / vec2(16.0, 4.0));
	return dot(c.rgb, vec3(0.4, 0.45, 0.15)) * c.a;
}

void fragment() {
	float f = mix(lire(image, UV), lire(image + 1.0, UV), fract(image));
	float trou = texture(nuages, vec2(UV.x * 0.55 + tirage * 3.0, UV.y * 0.40 + tirage * 9.0 + age * 0.55)).r;
	float haut = 1.0 - UV.y;
	// Plus on monte, plus le bruit la déchire ; le pied se perd dans l'herbe.
	f *= smoothstep(0.18, 0.62, trou + 0.55 * (1.0 - haut)) * smoothstep(0.98, 0.80, UV.y + 0.12 * (trou - 0.5));
	float chaud = clamp(f * 1.35, 0.0, 1.0);
	vec3 teinte = mix(fonce, orange, smoothstep(0.05, 0.42, chaud));
	teinte = mix(teinte, coeur, smoothstep(0.55, 0.95, chaud) * 0.8);
	float a = smoothstep(0.02, 0.30, chaud) * force;
	ALBEDO = teinte * energie * a;
	ALPHA = a * 0.5;
}
