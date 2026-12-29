// Les flammes qui restent sur l'herbe, debout, toutes en un seul dessin. Une par
// instance : place : son pied ; échelle x : hauteur (m) ; y : durée (s) ; z : 1 + tirage.
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform sampler2D planche : source_color, filter_linear_mipmap, repeat_disable;  // 16 × 4 images
uniform float age = 0.0;
uniform float energie = 1.8;

varying float image;
varying float force;

void vertex() {
	float haut = length(MODEL_MATRIX[0].xyz);
	float duree = length(MODEL_MATRIX[1].xyz);
	float tirage = length(MODEL_MATRIX[2].xyz) - 1.0;
	float t = max(age - 0.08 * tirage, 0.0);
	float k = clamp(t / duree, 0.0, 1.0);
	// Elle jaillit, faiblit, vacille, puis meurt.
	float vive = smoothstep(0.0, 0.07, k) * mix(1.25, 0.45, smoothstep(0.05, 0.9, k)) * (1.0 - smoothstep(0.85, 1.0, k));
	vive *= 1.0 + 0.09 * sin(t * 23.0 + tirage * 30.0);
	vec3 vers = INV_VIEW_MATRIX[2].xyz;
	vec3 cote = normalize(cross(vec3(0.0, 1.0, 0.0), vers));
	float sens = tirage > 0.5 ? 1.0 : -1.0;
	vec2 p = vec2(VERTEX.x * sens * 0.95, VERTEX.y + 0.42) * haut * vive;
	p.x += p.y * 0.16 * sin(t * 5.0 + tirage * 20.0);  // couchée par le vent
	vec3 ou = MODEL_MATRIX[3].xyz + cote * p.x + vec3(0.0, p.y, 0.0);
	vec3 vue = (VIEW_MATRIX * vec4(ou, 1.0)).xyz;
	POSITION = PROJECTION_MATRIX * vec4(vue * 0.985, 1.0);
	image = mod(tirage * 64.0 + t * 26.0, 64.0);
	force = smoothstep(0.0, 0.25, vive) * smoothstep(0.7, 2.0, -vue.z);
}

vec4 lire(float n, vec2 uv) {
	n = mod(floor(n), 64.0);
	return texture(planche, (uv + vec2(mod(n, 16.0), floor(n / 16.0))) / vec2(16.0, 4.0));
}

void fragment() {
	vec4 t = mix(lire(image, UV), lire(image + 1.0, UV), fract(image));
	ALBEDO = t.rgb * energie * t.a * force;
	ALPHA = t.a * 0.35 * force;
}
