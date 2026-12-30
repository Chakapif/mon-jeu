// La poussière qu'un choc chasse au ras du sol (choc.gd) : elle part du milieu, ralentit en
// arrivant au bord de la zone, puis monte et se défait. Une bouffée par instance, posée là où
// elle s'arrête. INSTANCE_CUSTOM : d'où elle part (x, z, en mètres, depuis cette place), deux tirages.
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
#include "annonces/limite.gdshaderinc"

uniform sampler2D planche : source_color, filter_linear_mipmap, repeat_disable;  // 8 × 8 images
uniform vec3 poudre : source_color = vec3(0.3);
uniform vec3 magie : source_color = vec3(0.0);
uniform float taille_m = 1.6;
uniform float haut_m = 1.4;
uniform float opacite = 0.6;
uniform float vie_s = 1.4;
uniform float age = -1.0;

varying float k;

void vertex() {
	float a = INSTANCE_CUSTOM.z;
	float b = INSTANCE_CUSTOM.w;
	float t = max(age - b * 0.05, 0.0);
	k = clamp(t / (vie_s * mix(0.6, 1.0, a)), 0.0, 1.0);
	float freine = 1.0 - exp(-6.0 * t);
	vec3 ou = MODEL_MATRIX[3].xyz + mat3(MODEL_MATRIX) * vec3(INSTANCE_CUSTOM.x, 0.0, INSTANCE_CUSTOM.y) * (1.0 - freine);
	float taille = taille_m * mix(0.65, 1.25, b) * mix(0.35, 1.0, freine) * (1.0 + 0.5 * k);
	ou.y += taille * 0.28 + haut_m * k * mix(0.3, 1.0, fract(a * 9.7));
	taille *= step(0.0001, t) * dans_la_limite(MODEL_MATRIX[3].xyz);
	float angle = (a - 0.5) * 5.0 + (b - 0.5) * 0.7 * t;
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], vec4(ou, 1.0));
	VERTEX = vec3(mat2(vec2(cos(angle), sin(angle)), vec2(-sin(angle), cos(angle))) * VERTEX.xy * taille, 0.0);
}

void fragment() {
	float n = 4.0 + k * 50.0;
	vec2 un = (UV + vec2(mod(floor(n), 8.0), floor(floor(n) / 8.0))) / 8.0;
	vec2 deux = (UV + vec2(mod(floor(n) + 1.0, 8.0), floor((floor(n) + 1.0) / 8.0))) / 8.0;
	vec4 t = mix(texture(planche, un), texture(planche, deux), fract(n));
	float a = t.a * opacite * (1.0 - k) * smoothstep(0.0, 0.03, k) * smoothstep(1.0, 3.5, length(VERTEX));
	ALBEDO = (poudre * (0.3 + 1.1 * t.r) + magie * exp(-k * 9.0) * t.r * 0.8) * a;
	ALPHA = a;
}
