shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// Une bouffée de la fumée d'un volcan, pour GPUParticles3D : tournée vers la caméra, éclairée par
// dessous tant qu'elle est jeune, dissoute en vieillissant. Hors du brouillard, comme la montagne.

uniform sampler2D bouffees : filter_linear_mipmap, repeat_disable;  // quatre, en damier
uniform vec3 couleur : source_color = vec3(0.17, 0.16, 0.165);
uniform vec3 braise : source_color = vec3(0.95, 0.26, 0.07);
uniform float lueur = 1.5;
/// Plus c'est haut, plus la lueur s'arrête près du cratère.
uniform float chute = 3.2;
uniform float force : hint_range(0.0, 1.0) = 0.88;

varying float age;
varying float hasard;

void vertex() {
	age = INSTANCE_CUSTOM.y;
	hasard = fract(float(INSTANCE_ID) * 0.618);
	float taille = length(MODEL_MATRIX[0].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	VERTEX *= taille;
}

void fragment() {
	float angle = hasard * TAU + age * (hasard - 0.5) * 1.5;
	vec2 p = UV - 0.5;
	p = clamp(mat2(vec2(cos(angle), sin(angle)), vec2(-sin(angle), cos(angle))) * p + 0.5, 0.01, 0.99);
	vec2 place = floor(vec2(fract(hasard * 7.0), fract(hasard * 13.0)) * 2.0);
	vec4 t = texture(bouffees, (p + place) * 0.5);
	float dessous = smoothstep(0.25, 0.85, UV.y);
	float chaud = lueur * pow(1.0 - age, chute) * mix(0.5, 1.2, fract(hasard * 5.0));
	ALBEDO = couleur * mix(0.75, 1.3, hasard) * t.r * mix(1.25, 0.7, dessous) + braise * chaud * dessous * t.r;
	ALPHA = t.a * force * smoothstep(0.0, 0.04, age) * (1.0 - smoothstep(0.55, 1.0, age));
}
