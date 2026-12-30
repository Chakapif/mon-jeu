// Particule face à la caméra, tirée d'une planche d'images animées (flamme,
// explosion, fumée). Un seul dessin lit deux images et les fond : pas d'à-coups.
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform sampler2D planche : source_color, filter_linear_mipmap, repeat_disable;
uniform vec2 cases = vec2(1.0);
// 1 : pas de planche, un simple halo rond aux bords fondus.
uniform float halo = 0.0;
// Rapprochée de la caméra de cette part de sa demi-taille, sans changer
// l'image : le sol ne tranche plus la boule de feu d'un trait net.
uniform float relief = 0.0;
// 0 : lumière pure, qui s'ajoute ; 1 : matière, qui cache ce qui est derrière.
uniform float opacite = 1.0;
uniform float energie = 1.0;
// 1 : planche sur fond noir, sans transparence. Sa clarté en tient lieu.
uniform float fond_noir = 0.0;
// Part gardée de la fumée noire d'une explosion, une fois le feu passé (1 : telle
// quelle). On doit toujours voir l'ennemi et sa barre de vie derrière.
uniform float suie = 1.0;
// 1 : une explosion. Ses premières images sont une boule toute blanche, sans détail : on les
// saute, et la couleur suit la chaleur de chaque bouffée (rouge sombre, orange, puis un peu de
// jaune au plus chaud). Le blanc reste rare : le feu garde ses plis.
uniform float brasier = 0.0;
uniform float premiere = 0.0;  // l'image où commence la planche
uniform vec3 gris_suie = vec3(0.12);
// 1 : les couleurs de la planche sont remplacées par les trois ci-dessous.
uniform float recolore = 0.0;
uniform vec3 sombre : source_color = vec3(0.0);
uniform vec3 milieu : source_color = vec3(0.5);
uniform vec3 clair : source_color = vec3(1.0);

varying float v_image;
varying float v_pres;

void vertex() {
	float c = cos(INSTANCE_CUSTOM.x);
	float s = sin(INSTANCE_CUSTOM.x);
	vec2 coin = mat2(vec2(c, -s), vec2(s, c)) * VERTEX.xy * length(MODEL_MATRIX[0].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1],
			INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	VERTEX = vec3(coin, 0.0);
	float loin = -(VIEW_MATRIX * MODEL_MATRIX[3]).z;
	float demi = 0.5 * length(MODEL_MATRIX[0].xyz) * relief;
	float pres = clamp((loin - demi) / max(loin, 0.01), 0.3, 1.0);
	POSITION = PROJECTION_MATRIX * vec4((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz * pres, 1.0);
	v_image = INSTANCE_CUSTOM.z * cases.x * cases.y;
	v_image = mix(v_image, mix(premiere, cases.x * cases.y - 1.01, INSTANCE_CUSTOM.z), brasier);
	// Tout contre la caméra, elle s'efface : jamais l'écran entier.
	v_pres = smoothstep(0.7, 2.5, -(MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).z);
}

vec4 image(float n, vec2 uv) {
	n = mod(floor(n), cases.x * cases.y);
	return texture(planche, (uv + vec2(mod(n, cases.x), floor(n / cases.x))) / cases);
}

void fragment() {
	vec4 t = mix(image(v_image, UV), image(v_image + 1.0, UV), fract(v_image));
	float force = max(t.r, max(t.g, t.b));
	t.a = mix(t.a, smoothstep(0.02, 0.45, force), fond_noir);
	float noir = (1.0 - smoothstep(0.04, 0.22, force))
			* smoothstep(0.1, 0.28, v_image / (cases.x * cases.y)) * step(suie, 0.999);
	t.a *= mix(1.0, suie, noir);
	float rond = max(1.0 - length(UV * 2.0 - 1.0), 0.0);
	// L'orange a déjà tout son rouge : sa plus forte couleur ne dit pas s'il est chaud.
	float chaud = dot(t.rgb, vec3(0.34, 0.46, 0.20));
	chaud = smoothstep(0.03, 1.05, chaud) * (0.72 + 0.28 * chaud);
	force = mix(force, chaud, brasier);
	force = mix(force, rond * rond, halo);
	t.a = mix(t.a, force, halo);
	vec3 teinte = force < 0.5 ? mix(sombre, milieu, force * 2.0) : mix(milieu, clair, force * 2.0 - 1.0);
	t.rgb = mix(t.rgb, teinte * mix(smoothstep(0.0, 0.12, force), 1.0, halo), recolore);
	t.rgb = mix(t.rgb, gris_suie / max(energie, 0.01), noir);
	float a = t.a * COLOR.a * v_pres;
	ALBEDO = t.rgb * COLOR.rgb * energie * a;
	ALPHA = a * opacite;
}
