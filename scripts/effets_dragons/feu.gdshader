// Le feu en vol : le jet du souffle et la gerbe d'un impact. Chaque bouffée part blanche de
// chaleur, roule, rougit, puis finit en suie. Le noir couvre, la lumière s'ajoute.
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;
#include "nuee.gdshaderinc"

uniform sampler2D planche : source_color, filter_linear_mipmap, repeat_disable;  // 5 × 5 images
uniform vec3 teinte : source_color = vec3(1.0, 0.36, 0.09);
uniform vec3 coeur : source_color = vec3(1.0, 0.8, 0.42);
uniform float teinter = 0.45;  // 0 : les couleurs de la planche
uniform float energie = 1.35;
uniform float image_0 = 3.0;   // de quelle image à quelle image
uniform float image_1 = 17.0;

varying float vie;
varying float image;
varying float voile;

void vertex() {
	vec3 y = MODEL_MATRIX[1].xyz;
	float tirage = INSTANCE_CUSTOM.x;
	float t = vecu(y.x, y.y, tirage);
	vie = clamp(t / y.y, 0.0, 1.0);
	vec3 ou = voler(MODEL_MATRIX[3].xyz, MODEL_MATRIX[0].xyz, MODEL_MATRIX[2].xyz, max(t, 0.0), y.y);
	float grand = t < 0.0 ? 0.0 : y.z * mix(0.22, 1.0, 1.0 - pow(1.0 - vie, 2.0)) * (1.0 + INSTANCE_CUSTOM.y * vie);
	float angle = tirage * TAU + MODEL_MATRIX[2].z * t;
	vec2 coin = mat2(vec2(cos(angle), sin(angle)), vec2(-sin(angle), cos(angle))) * VERTEX.xy;
	vec3 vue = (VIEW_MATRIX * vec4(ou, 1.0)).xyz;
	voile = smoothstep(0.6, 2.5, -vue.z);
	float rapproche = clamp(1.0 - grand * 0.3 / max(-vue.z, 0.1), 0.4, 1.0);
	VERTEX = (vue + vec3(coin * grand, 0.0)) * rapproche;
	image = mix(image_0 + 2.0 * INSTANCE_CUSTOM.z, image_1, pow(vie, 0.8));
}

vec4 lire(float n, vec2 uv) {
	n = clamp(floor(n), 0.0, 24.0);
	return texture(planche, (uv + vec2(mod(n, 5.0), floor(n / 5.0))) / 5.0);
}

void fragment() {
	vec2 uv = (UV - 0.5) * 0.92 + 0.5;
	vec4 t = mix(lire(image, uv), lire(image + 1.0, uv), fract(image));
	float vif = max(t.r, max(t.g, t.b));
	vec3 couleur = mix(teinte * vif * 1.25, coeur * 1.3, smoothstep(0.7, 1.0, t.g));
	vec3 feu = mix(t.rgb, couleur, teinter) + teinte * 0.05 * (1.0 - vif);
	float a = t.a * voile * (1.0 - smoothstep(0.72, 1.0, vie));
	ALBEDO = feu * mix(0.7, energie, smoothstep(0.15, 0.6, vif)) * a;
	ALPHA = a * mix(0.72, 0.6, smoothstep(0.4, 0.95, vif));
}
