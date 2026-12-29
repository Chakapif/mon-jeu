// Les grosses bouffées de l'onde : elles naissent sur son front, montent en roulant et restent
// en arrière. Contre un mur, elles giclent vers le haut, puis se défont. Une par instance ;
// INSTANCE_CUSTOM : angle en radians, où un mur l'arrête (mètres), deux tirages.
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform sampler2D planche : source_color, filter_linear_mipmap, repeat_disable;  // 8 × 8 images
uniform vec3 poudre : source_color = vec3(0.5, 0.47, 0.41);
uniform float front = 0.0;
uniform float vitesse = 14.0;
uniform float hauteur = 6.0;
uniform float portee = 34.0;

varying float u;
varying float dense;
varying float haut;

void vertex() {
	float a = INSTANCE_CUSTOM.z;
	float b = INSTANCE_CUSTOM.w;
	float arret = INSTANCE_CUSTOM.y;
	u = fract(TIME * mix(0.55, 1.0, a) + b * 7.3);
	float grandi = 0.35 + 0.65 * smoothstep(0.0, 9.0, front);
	float bute = max(front - arret, 0.0) / vitesse;
	float r = max(min(front, arret) + 0.5 - u * 7.0 * (1.0 - step(0.001, bute)), 0.2);
	haut = mix(0.05, 0.95, pow(a, 1.3)) * mix(0.75, 1.1, u);
	float taille = mix(2.0, 4.2, b) * mix(0.55, 1.15, u) * grandi;
	vec3 ici = (MODEL_MATRIX * vec4(cos(INSTANCE_CUSTOM.x) * r, 0.3 * taille + haut * hauteur * grandi * (1.0 + 1.5 * bute), sin(INSTANCE_CUSTOM.x) * r, 1.0)).xyz;
	dense = smoothstep(0.0, 0.2, u) * (1.0 - u) * 1.5 * step(0.5, front)
		* (1.0 - smoothstep(0.1, 0.8, bute)) * (1.0 - smoothstep(portee, portee + 10.0, front));
	float angle = (a - 0.5) * 6.0 + (b - 0.5) * 1.6 * u;
	vec2 coin = mat2(vec2(cos(angle), sin(angle)), vec2(-sin(angle), cos(angle))) * VERTEX.xy * taille;
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], vec4(ici, 1.0));
	VERTEX = vec3(coin, 0.0);
}

void fragment() {
	float n = 3.0 + u * 44.0;
	vec2 un = (UV + vec2(mod(floor(n), 8.0), floor(floor(n) / 8.0))) / 8.0;
	vec2 deux = (UV + vec2(mod(floor(n) + 1.0, 8.0), floor((floor(n) + 1.0) / 8.0))) / 8.0;
	vec4 t = mix(texture(planche, un), texture(planche, deux), fract(n));
	float a = t.a * min(dense, 0.85) * mix(0.75, 0.35, clamp(haut, 0.0, 1.0)) * smoothstep(2.0, 6.0, length(VERTEX));
	ALBEDO = poudre * (0.22 + 0.95 * t.r) * mix(0.55, 1.15, haut) * a;
	ALPHA = a;
}
