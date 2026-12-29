// La poussière sombre que la vague de roche traîne derrière elle ; au coup, elle est chassée
// tout autour. INSTANCE_CUSTOM : angle, deux tirages, rang.
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

#include "vague.gdshaderinc"

uniform sampler2D planche : source_color, filter_linear_mipmap, repeat_disable;  // 8 × 8 images
uniform vec3 poudre : source_color = vec3(0.12, 0.1, 0.17);
uniform vec3 magie : source_color = vec3(0.7, 0.42, 1.0);
uniform float rayon = 5.0;
uniform float rayon_max = 9.0;
uniform float force = 1.0;
uniform float age = -1.0;
uniform float reste_s = 0.8;

varying float u;
varying float dense;

void vertex() {
	vec4 t = INSTANCE_CUSTOM;
	float loin = au_large(rayon);
	float r;
	if (age < 0.0) {
		u = fract(TIME * mix(0.7, 1.2, t.y) + t.z);
		r = rayon + 0.3 + u * mix(1.3, 2.4, loin);
		dense = smoothstep(0.0, 0.2, u) * (1.0 - u) * smoothstep(0.0, 0.08, max(rayon / rayon_max, 0.2) - t.w) * force;
	} else {
		u = clamp(age / reste_s, 0.0, 1.0);
		r = 0.6 + 3.8 * sqrt(u) * mix(0.6, 1.0, t.y);
		dense = (1.0 - u) * smoothstep(0.0, 0.1, u);
	}
	float taille = mix(0.9, 1.7, t.z) * mix(0.6, 1.0, sqrt(u)) * mix(1.0, 2.4, age < 0.0 ? loin : 0.4);
	vec3 ici = (MODEL_MATRIX * vec4(cos(t.x * TAU) * r, sommet_a(rayon) * mix(0.15, mix(0.5, 1.15, t.y), u), sin(t.x * TAU) * r, 1.0)).xyz;
	// Elle s'éclaircit là où elle passerait devant le héros ou le boss.
	vec3 pied = vec3(ici.x, MODEL_MATRIX[3].y, ici.z);
	dense *= smoothstep(-0.3, 0.7, plafond(pied, CAMERA_POSITION_WORLD, MODEL_MATRIX[3].xyz, 0.3 * taille, 0.0) + pied.y - ici.y);
	float a = (t.z - 0.5) * 2.0 + (t.y - 0.5) * u;
	vec2 coin = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * VERTEX.xy * taille * vec2(1.0, 0.75);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], vec4(ici, 1.0));
	VERTEX = vec3(coin, 0.0);
}

void fragment() {
	float n = 8.0 + u * 40.0;
	vec2 un = (UV + vec2(mod(floor(n), 8.0), floor(floor(n) / 8.0))) / 8.0;
	vec4 t = texture(planche, un);
	// Rien contre la caméra : elle passe souvent derrière la vague.
	float a = t.a * dense * 0.9 * smoothstep(1.0, 3.5, length(VERTEX));
	// Presque noire ; la lueur du creux n'en touche que le bas.
	ALBEDO = (poudre * (0.4 + 0.9 * t.r) + magie * 0.12 * (1.0 - u) * t.r) * a;
	ALPHA = a;
}
