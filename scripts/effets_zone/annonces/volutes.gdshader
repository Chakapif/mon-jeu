// La poussière qui sort du sol et traîne au ras de la zone, sans jamais cacher le héros.
// Une bouffée par instance ; INSTANCE_CUSTOM : tirage, distance à celui qui frappe
// (0 à 1), deux tirages.
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
#include "annonce.gdshaderinc"

uniform sampler2D planche : source_color, filter_linear_mipmap, repeat_disable;  // 8 × 8 images
uniform vec3 poudre : source_color = vec3(0.3);
uniform float opacite = 0.3;
uniform float large_m = 1.3;
uniform float haut_m = 0.5;

varying float u;
varying float force;

void vertex() {
	vec4 t = INSTANCE_CUSTOM;
	u = fract(t.x + TIME * mix(0.35, 0.6, fract(t.x * 17.3)));
	vec3 ici = MODEL_MATRIX[3].xyz;
	// Un premier souffle, dès le début du délai, puis de plus en plus.
	float souffle = max(travail_a(t.y), smoothstep(0.0, 0.03, part) * (1.0 - smoothstep(0.05, 0.22, part))) * tient();
	force = souffle * smoothstep(0.0, 0.15, u) * (1.0 - u) * opacite;
	float taille = large_m * mix(0.6, 1.1, t.w) * mix(0.45, 1.0, sqrt(u)) * dans_la_limite(MODEL_MATRIX[3].xyz);
	ici += MODEL_MATRIX[1].xyz * (taille * 0.2 + haut_m * u * mix(0.4, 1.0, t.w)) + (MODEL_MATRIX[0].xyz * cos(t.z * TAU) + MODEL_MATRIX[2].xyz * sin(t.z * TAU)) * 0.3 * u;
	float a = (t.z - 0.5) * 1.4 + (t.w - 0.5) * u;
	vec2 coin = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * VERTEX.xy * taille * vec2(1.0, 0.7);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], vec4(ici, 1.0));
	VERTEX = vec3(coin, 0.0);
}

void fragment() {
	float n = 8.0 + u * 40.0;
	vec2 un = (UV + vec2(mod(floor(n), 8.0), floor(floor(n) / 8.0))) / 8.0;
	vec2 deux = (UV + vec2(mod(floor(n) + 1.0, 8.0), floor((floor(n) + 1.0) / 8.0))) / 8.0;
	vec4 t = mix(texture(planche, un), texture(planche, deux), fract(n));
	float a = t.a * force * smoothstep(0.8, 3.0, length(VERTEX));
	ALBEDO = poudre * (0.35 + 0.65 * t.r) * a;
	ALPHA = a;
}
