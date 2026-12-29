// Le nuage filmé qu'un coup soulève : il monte d'un bloc, s'ouvre, puis se défait en
// retombant. Une bouffée par instance, posée d'où elle part ; INSTANCE_CUSTOM : trois
// tirages, puis le retard (part de 0,15 s).
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform sampler2D planche : source_color, filter_linear_mipmap, repeat_disable;  // 8 × 8 images
uniform vec3 teinte : source_color = vec3(0.5, 0.44, 0.36);
uniform float rayon = 4.5;
uniform float haut_m = 5.0;
uniform float vie_s = 2.0;
uniform float opacite = 0.75;
uniform float age = 0.0;

varying float k;
varying float dessus;

void vertex() {
	float t = max(age - INSTANCE_CUSTOM.w * 0.15, 0.0);
	k = clamp(t / (vie_s * mix(0.55, 1.0, INSTANCE_CUSTOM.x)), 0.0, 1.0);
	float freine = 1.0 - exp(-4.0 * t);
	vec3 pied = MODEL_MATRIX[3].xyz;
	vec3 ecart = pied - NODE_POSITION_WORLD;
	vec3 dehors = normalize(vec3(ecart.x, 0.0, ecart.z) + vec3(0.001, 0.0, 0.0));
	float b = INSTANCE_CUSTOM.y;
	float taille = rayon * mix(0.38, 0.68, INSTANCE_CUSTOM.z) * (0.35 + 0.65 * freine + 0.45 * k);
	vec3 ici = pied + dehors * rayon * mix(0.45, 0.05, b) * freine
			+ vec3(0.0, taille * 0.3 + haut_m * b * b * freine - haut_m * 0.35 * b * k * k, 0.0);
	taille *= step(0.0001, t);
	float angle = (INSTANCE_CUSTOM.x - 0.5) * 6.0 + (b - 0.5) * 0.8 * t;
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], vec4(ici, 1.0));
	vec2 coin = mat2(vec2(cos(angle), sin(angle)), vec2(-sin(angle), cos(angle))) * VERTEX.xy;
	dessus = coin.y;
	VERTEX = vec3(coin * taille, 0.0);
}

void fragment() {
	float n = 3.0 + k * 52.0;
	vec2 un = (UV + vec2(mod(floor(n), 8.0), floor(floor(n) / 8.0))) / 8.0;
	vec2 deux = (UV + vec2(mod(floor(n) + 1.0, 8.0), floor((floor(n) + 1.0) / 8.0))) / 8.0;
	vec4 t = mix(texture(planche, un), texture(planche, deux), fract(n));
	float a = t.a * opacite * (1.0 - k) * smoothstep(1.5, 5.0, length(VERTEX));
	// Le haut prend le jour, le dessous reste dans l'ombre du nuage.
	ALBEDO = teinte * (0.35 + 1.15 * t.r) * (0.85 + 0.5 * dessus) * a;
	ALPHA = a;
}
