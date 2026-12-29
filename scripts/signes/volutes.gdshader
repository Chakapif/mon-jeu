shader_type spatial;
// Montée de niveau : des volutes de lumière qui s'enroulent autour du héros en montant, et
// des grains de braise. Un seul dessin par sorte ; tout vient de « age ».
// INSTANCE_CUSTOM : angle de départ, retard, tirage, taille en mètres.
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform sampler2D planche : source_color, filter_linear_mipmap, repeat_disable;  // 8 × 8 images
uniform vec3 couleur : source_color = vec3(0.96, 0.90, 0.76);
uniform vec3 pied : source_color = vec3(0.85, 0.42, 0.16);
uniform float grain = 0.0;  // 1 : des grains
uniform float age = 0.0;
uniform float vie_s = 1.1;
uniform float etale_s = 0.6;
uniform float haut_m = 2.9;
uniform float force = 1.0;

varying float k;
varying float tirage;

void vertex() {
	float t = age - INSTANCE_CUSTOM.y * etale_s;
	k = clamp(t / (vie_s * mix(0.7, 1.0, INSTANCE_CUSTOM.z)), 0.0, 1.0);
	tirage = INSTANCE_CUSTOM.z;
	float monte = 1.0 - pow(1.0 - k, 1.7);
	float tour = INSTANCE_CUSTOM.x * TAU + monte * mix(2.2, 4.2, tirage) * (1.0 - grain * 0.7);
	// Large au sol, serré à la taille, il s'ouvre au-dessus de la tête : le héros reste visible.
	float large = mix(1.05, 0.62, smoothstep(0.0, 0.5, monte)) + 0.55 * smoothstep(0.6, 1.0, monte) + (fract(tirage * 7.3) - 0.5) * 0.3;
	vec3 ou = MODEL_MATRIX[3].xyz + vec3(cos(tour) * large, 0.05 + monte * haut_m * mix(0.75, 1.1, tirage), sin(tour) * large);
	float taille = INSTANCE_CUSTOM.w * (grain > 0.5 ? 1.0 - 0.6 * k : mix(0.45, 1.25, k)) * step(0.0001, t);
	float angle = grain > 0.5 ? 0.0 : tour * 0.7 + tirage * TAU;
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], vec4(ou, 1.0));
	vec2 coin = VERTEX.xy * (grain > 0.5 ? vec2(1.0, 2.4) : vec2(1.0));
	VERTEX = vec3(mat2(vec2(cos(angle), sin(angle)), vec2(-sin(angle), cos(angle))) * coin * taille, 0.0);
}

void fragment() {
	float vie = smoothstep(0.0, 0.12, k) * (1.0 - smoothstep(0.45, 1.0, k)) * force;
	vec3 teinte = mix(pied, couleur, smoothstep(0.05, 0.45, k));
	float a;
	if (grain > 0.5) {
		float rond = clamp(1.0 - length(UV * 2.0 - 1.0), 0.0, 1.0);
		a = rond * rond * vie * 2.4;
		ALBEDO = mix(teinte, vec3(1.0, 0.95, 0.85), rond * 0.6) * a;
		ALPHA = a * 0.2;
	} else {
		float n = mix(6.0, 50.0, k) + tirage * 6.0;
		vec2 un = (UV + vec2(mod(floor(n), 8.0), floor(floor(n) / 8.0))) / 8.0;
		vec2 deux = (UV + vec2(mod(floor(n) + 1.0, 8.0), floor((floor(n) + 1.0) / 8.0))) / 8.0;
		vec4 t = mix(texture(planche, un), texture(planche, deux), fract(n));
		a = t.a * vie;
		// Éclairée du dedans : le creux des volutes reste sombre, leurs crêtes brillent.
		ALBEDO = teinte * (0.10 + 1.25 * pow(t.r, 1.6)) * a * 0.62;
		ALPHA = a * 0.24;
	}
}
