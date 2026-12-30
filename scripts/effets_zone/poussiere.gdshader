// La fumée d'un coup, en un seul dessin, sans aucun calcul du processeur. Les éclats de roche
// sont dans eclats.gdshader. Une instance par bouffée, posée au sol ; INSTANCE_CUSTOM : retard
// (part de l'onde), deux tirages, taille en mètres.
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
#include "annonces/limite.gdshaderinc"

uniform sampler2D planche : source_color, filter_linear_mipmap, repeat_disable;  // 8 × 8 images
uniform vec3 couleur : source_color = vec3(1.0, 0.16, 0.12);
uniform vec3 magie : source_color = vec3(0.4, 0.2, 1.0);
uniform float opacite = 0.4;
uniform float onde_s = 0.12;
uniform float vie_s = 1.0;
uniform float age = 0.0;

varying float k;

void vertex() {
	float a = INSTANCE_CUSTOM.y;
	float b = INSTANCE_CUSTOM.z;
	float t = max(age - INSTANCE_CUSTOM.x * onde_s, 0.0);
	k = clamp(t / (vie_s * mix(0.6, 1.0, b)), 0.0, 1.0);
	float tour = a * TAU;
	vec3 ou = MODEL_MATRIX[3].xyz + vec3(cos(tour), 0.0, sin(tour)) * sqrt(k) * 0.7 + vec3(0.0, 0.3 + k * mix(0.5, 1.6, b), 0.0);
	float taille = INSTANCE_CUSTOM.w * mix(0.5, 1.35, sqrt(k)) * step(0.0001, t) * dans_la_limite(MODEL_MATRIX[3].xyz);
	float angle = tour * 3.0 + 0.4 * t * (b - 0.5);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], vec4(ou, 1.0));
	VERTEX = vec3(mat2(vec2(cos(angle), sin(angle)), vec2(-sin(angle), cos(angle))) * VERTEX.xy * taille, 0.0);
}

void fragment() {
	float n = k * 50.0;
	vec2 un = (UV + vec2(mod(floor(n), 8.0), floor(floor(n) / 8.0))) / 8.0;
	vec2 deux = (UV + vec2(mod(floor(n) + 1.0, 8.0), floor((floor(n) + 1.0) / 8.0))) / 8.0;
	vec4 t = mix(texture(planche, un), texture(planche, deux), fract(n));
	float a = t.a * opacite * smoothstep(0.0, 0.08, k) * (1.0 - k) * smoothstep(0.8, 3.0, length(VERTEX));
	ALBEDO = (magie * 0.22 + couleur * 0.1 * (1.0 - k)) * t.r * a;
	ALPHA = a;
}
