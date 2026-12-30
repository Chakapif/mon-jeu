shader_type spatial;
render_mode unshaded, blend_premul_alpha, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// La fumée de néant qui suinte de lui. Un seul dessin pour toutes les volutes : chacune naît sur un de ses
// os, grossit, monte, s'effiloche, et recommence ailleurs. Images animées d'une vraie fumée (Unity Labs).
// INSTANCE_CUSTOM : x, son hasard ; y, sa durée ; z, sa taille en mètres ; w, vers où elle part, en tours.

uniform sampler2D fumee : source_color, filter_linear_mipmap, repeat_disable;
uniform vec2 cases = vec2(8.0);
uniform vec3 noir : source_color = vec3(0.010, 0.006, 0.022);
uniform vec3 vif : source_color = vec3(0.70, 0.42, 1.0);
uniform float force = 0.9;    // ce qu'elle cache
uniform float violet = 0.5;   // la braise violette au coeur des plus jeunes
uniform float monte = 0.45;   // mètres
uniform float recul = 0.32;   // mètres : elle passe derrière lui, son armure reste lisible

varying float vie;
varying float hasard;
varying float pres;

float h(float n) {
	return fract(sin(n * 127.1) * 43758.5453);
}

void vertex() {
	float tours = TIME / INSTANCE_CUSTOM.y + INSTANCE_CUSTOM.x;
	vie = fract(tours);
	hasard = h(floor(tours) + INSTANCE_CUSTOM.x * 91.0);
	float taille = length(MODEL_MATRIX[0].xyz);
	float a = (INSTANCE_CUSTOM.w + (hasard - 0.5) * 0.3) * TAU;
	vec3 ici = MODEL_MATRIX[3].xyz;
	ici += vec3(cos(a), 0.0, sin(a)) * taille * (0.06 + 0.16 * vie);
	ici.y += taille * monte * (0.5 + hasard) * vie * vie;
	ici += taille * 0.05 * sin(vec3(TIME * 1.3, TIME * 0.9, TIME * 1.1) + hasard * 40.0);
	float grand = INSTANCE_CUSTOM.z * (0.45 + 0.9 * sqrt(vie)) * (0.7 + 0.6 * hasard) * taille;
	float tour = hasard * TAU + (hasard - 0.5) * vie * 1.6;
	mat2 roule = mat2(vec2(cos(tour), sin(tour)), vec2(-sin(tour), cos(tour)));
	vec4 vue = VIEW_MATRIX * vec4(ici, 1.0);
	pres = smoothstep(0.8, 2.6, -vue.z);
	vue.xy += roule * VERTEX.xy * grand;
	vue.xyz *= 1.0 + recul * taille / length(vue.xyz);
	POSITION = PROJECTION_MATRIX * vue;
}

vec4 image(float n, vec2 uv) {
	n = mod(floor(n), cases.x * cases.y);
	return texture(fumee, (uv + vec2(mod(n, cases.x), floor(n / cases.x))) / cases);
}

void fragment() {
	float n = (0.12 + 0.75 * vie) * cases.x * cases.y;
	vec4 t = mix(image(n, UV), image(n + 1.0, UV), fract(n));
	float a = t.a * smoothstep(0.0, 0.18, vie) * smoothstep(1.0, 0.45, vie) * pres;
	float clair = max(t.r, max(t.g, t.b));
	// Violette au ras du corps et sur les bords éclairés, puis elle noircit en s'éloignant.
	float braise = smoothstep(0.18, 0.75, clair) * pow(1.0 - vie, 1.4) * smoothstep(0.15, 0.6, hasard);
	ALBEDO = (noir * force + vif * violet * (0.03 + braise)) * a;
	ALPHA = a * force;
}
