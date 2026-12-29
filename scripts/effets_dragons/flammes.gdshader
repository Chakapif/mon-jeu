// Les flammes debout sur l'herbe, larges et couchées par le vent. Une par instance ; le
// départ est leur pied, la taille leur hauteur. Trois tirages donnent des formes différentes.
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;
#include "nuee.gdshaderinc"

uniform sampler2D planche : source_color, filter_linear_mipmap, repeat_disable;  // 16 × 4 images
uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform vec3 teinte : source_color = vec3(1.0, 0.36, 0.09);
uniform vec3 coeur : source_color = vec3(1.0, 0.8, 0.42);
uniform float teinter = 0.45;
uniform float energie = 1.5;
uniform float couvre = 0.4;    // ce qu'elle cache derrière elle ; plus haut, elle garde mieux sa couleur
uniform vec3 vent = vec3(0.5, 0.0, 0.25);

varying float image;
varying float ici;
varying float tirage;

void vertex() {
	vec3 y = MODEL_MATRIX[1].xyz;
	tirage = INSTANCE_CUSTOM.x;
	float t = vecu(y.x, y.y, tirage);
	float k = clamp(t / y.y, 0.0, 1.0);
	// Elle jaillit, danse, faiblit, puis meurt.
	float vive = t < 0.0 ? 0.0 : smoothstep(0.0, 0.12 / max(y.y, 0.12), k) * (1.0 - 0.45 * k) * (1.0 - smoothstep(0.75, 1.0, k));
	vive *= 1.0 + 0.12 * sin(t * 19.0 + tirage * 30.0);
	vec3 vers = INV_VIEW_MATRIX[2].xyz;
	vec3 cote = normalize(cross(vec3(0.0, 1.0, 0.0), vers));
	float sens = fract(tirage * 5.0) > 0.5 ? 1.0 : -1.0;
	vec2 p = vec2(VERTEX.x * sens * INSTANCE_CUSTOM.w, VERTEX.y + 0.42) * y.z * vive;
	vec3 ou = MODEL_MATRIX[3].xyz + cote * p.x + vec3(0.0, p.y, 0.0);
	ou += vent * p.y * (0.6 + 0.6 * sin(t * 4.0 + tirage * 20.0));
	vec3 vue = (VIEW_MATRIX * vec4(ou, 1.0)).xyz;
	VERTEX = vue * 0.985;
	image = mod(tirage * 64.0 + t * 26.0, 64.0);
	ici = smoothstep(0.0, 0.25, vive) * smoothstep(0.7, 2.0, -vue.z);
}

vec4 lire(float n, vec2 uv) {
	n = mod(floor(n), 64.0);
	return texture(planche, (uv + vec2(mod(n, 16.0), floor(n / 16.0))) / vec2(16.0, 4.0));
}

void fragment() {
	vec4 t = mix(lire(image, UV), lire(image + 1.0, UV), fract(image));
	float vif = max(t.r, max(t.g, t.b));
	// Teinte à teinter : sombre sur les bords, vive au milieu, pour que les langues se détachent.
	vec3 couleur = mix(teinte * mix(0.08, 1.4, smoothstep(0.2, 0.95, vif)), coeur * 1.1, smoothstep(0.86, 1.0, t.g));
	vec3 feu = mix(t.rgb, couleur, teinter);
	ALBEDO = feu * energie * t.a * ici;
	ALPHA = t.a * couvre * ici;
}
