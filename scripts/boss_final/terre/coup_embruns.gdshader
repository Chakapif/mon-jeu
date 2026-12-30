// Les embruns du torrent : arrachés à ses flancs et à son front, filmés, sans arrêt tant
// qu'il coule. INSTANCE_CUSTOM : de quel côté (de -1 à 1), où le long (de 0 à 1 ; 1 : au
// front), et deux tirages.
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform sampler2D planche : source_color, filter_linear_mipmap, repeat_disable;  // 8 × 8 images
uniform vec3 teinte : source_color = vec3(0.36, 0.50, 0.18);
uniform float demi = 4.5;
uniform float front = 19.0;
uniform float haut_m = 3.0;
uniform float reste = 1.0;

varying float k;
varying float tirage;

void vertex() {
	float a = INSTANCE_CUSTOM.z;
	float b = INSTANCE_CUSTOM.w;
	k = fract(TIME / mix(0.35, 0.8, a) + b);
	tirage = a;
	bool tete = INSTANCE_CUSTOM.y > 0.55;
	vec3 ou = tete
			? vec3(INSTANCE_CUSTOM.x * demi * 0.9, haut_m * (0.15 + 1.0 * k * a), front - 1.3 + 1.2 * k)
			: vec3(sign(INSTANCE_CUSTOM.x) * demi * mix(0.75, 1.0, b), haut_m * (0.15 + 0.75 * k * a), INSTANCE_CUSTOM.y * front / 0.55 + 2.0 * k);
	vec3 ici = (MODEL_MATRIX * vec4(ou, 1.0)).xyz;
	float taille = mix(1.6, 3.2, b) * (0.5 + 0.8 * k) * (tete ? 1.3 : 1.0);
	float angle = (a - 0.5) * 6.0 + k;
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], vec4(ici, 1.0));
	VERTEX = vec3(mat2(vec2(cos(angle), sin(angle)), vec2(-sin(angle), cos(angle))) * VERTEX.xy * taille, 0.0);
}

void fragment() {
	float n = floor(4.0 + k * 46.0);
	vec4 t = texture(planche, (UV + vec2(mod(n, 8.0), floor(n / 8.0))) / 8.0);
	float a = t.a * 0.42 * reste * smoothstep(0.0, 0.15, k) * (1.0 - k) * smoothstep(1.5, 5.0, length(VERTEX));
	ALBEDO = teinte * (0.35 + 1.1 * t.r) * mix(0.8, 1.2, tirage) * a;
	ALPHA = a;
}
