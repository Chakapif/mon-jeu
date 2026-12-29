// L'eau blanche d'un remous : des nuages de micro-bulles, qui tournent puis que le choc chasse.
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
#include "remous.gdshaderinc"

uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform sampler2D planche : source_color, filter_linear_mipmap, repeat_disable;  // 8 × 8 images

varying float u;
varying float dense;
varying float tirage;

void vertex() {
	float ou;
	vec3 ici = NODE_POSITION_WORLD + trajet(MODEL_MATRIX[3].xyz - NODE_POSITION_WORLD, INSTANCE_CUSTOM, ou) * 0.85;
	u = ou;
	tirage = INSTANCE_CUSTOM.x;
	float taille = rayon * mix(0.5, 0.95, INSTANCE_CUSTOM.y);
	if (age >= 0.0) {
		taille *= mix(0.6, 1.5, 1.0 - exp(-age * 5.0));
		dense = 0.75 * (1.0 - u) * (1.0 - u);
	} else {
		taille *= mix(1.0, 0.45, u);
		dense = (geste == 2 ? 0.12 : 0.5) * part * smoothstep(0.0, 0.25, u) * (1.0 - smoothstep(0.7, 1.0, u));
	}
	dense *= reste * smoothstep(1.5, 5.0, distance(CAMERA_POSITION_WORLD, ici));
	float angle = INSTANCE_CUSTOM.z * 6.0 + cours * 0.8;
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], vec4(ici, 1.0));
	VERTEX = vec3(mat2(vec2(cos(angle), sin(angle)), vec2(-sin(angle), cos(angle))) * VERTEX.xy * taille, 0.0);
}

void fragment() {
	float n = 6.0 + (age >= 0.0 ? u : fract(u * 0.6 + 0.2)) * 46.0;
	vec2 un = (UV + vec2(mod(floor(n), 8.0), floor(floor(n) / 8.0))) / 8.0;
	vec2 deux = (UV + vec2(mod(floor(n) + 1.0, 8.0), floor((floor(n) + 1.0) / 8.0))) / 8.0;
	vec4 t = mix(texture(planche, un), texture(planche, deux), fract(n));
	// Du grain : ce sont des bulles, pas de la fumée.
	float grain = 0.55 + 0.9 * texture(bruit, UV * 2.3 + tirage).b;
	// Avant le coup, l'encre que l'eau entraîne ; après, l'écume.
	vec3 blanche = geste == 2 ? couleur : (age >= 0.0 ? vec3(0.55, 0.74, 0.78) : vec3(0.10, 0.19, 0.22));
	float a = t.a * dense * clamp(grain, 0.0, 1.0);
	ALBEDO = blanche * (0.35 + 0.9 * t.r) * a;
	ALPHA = a * 0.8;
}
