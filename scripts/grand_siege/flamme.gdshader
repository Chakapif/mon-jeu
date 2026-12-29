shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// Une flamme des vivants : une image plate qui tourne vers la caméra, un seul dessin. Orange chez
// nous, froide chez les morts : c'est à la couleur qu'on sait qui tient un endroit.

uniform vec3 coeur : source_color = vec3(1.0, 0.86, 0.55);
uniform vec3 bord : source_color = vec3(0.95, 0.30, 0.05);
uniform float force = 1.0;       // 0 : éteinte
uniform float vent = 0.35;

varying float decale;

void vertex() {
	vec3 ici = MODEL_MATRIX[3].xyz;
	decale = fract(sin(dot(ici.xz, vec2(12.9, 78.2))) * 437.5) * 40.0;
	float taille = length(MODEL_MATRIX[1].xyz);
	vec3 droite = normalize(vec3(INV_VIEW_MATRIX[0].x, 0.0, INV_VIEW_MATRIX[0].z));
	vec3 p = ici + (droite * VERTEX.x + vec3(0.0, 1.0, 0.0) * VERTEX.y) * taille;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(p, 1.0);
}

float hasard(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float bruit(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hasard(i), hasard(i + vec2(1.0, 0.0)), f.x), mix(hasard(i + vec2(0.0, 1.0)), hasard(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	float t = TIME + decale;
	vec2 p = vec2(UV.x * 2.0 - 1.0, 1.0 - UV.y);   // y : 0 en bas, 1 en haut
	float n = bruit(vec2(p.x * 2.6, p.y * 3.2 - t * 2.7)) * 0.6 + bruit(vec2(p.x * 6.0 + 9.0, p.y * 6.5 - t * 4.6)) * 0.4;
	p.x += (n - 0.5) * 0.75 * p.y + vent * p.y * p.y * (0.6 + 0.4 * sin(t * 1.3));
	float large = 0.55 * sqrt(max(p.y, 0.0)) * (1.0 - p.y) * 2.1 * min(1.0, 0.35 + force);
	float haut = 0.35 + 0.65 * force;
	float corps = (1.0 - smoothstep(large * 0.35, large + 0.02, abs(p.x))) * (1.0 - smoothstep(haut * 0.55, haut, p.y + (n - 0.5) * 0.5));
	float chaud = corps * (1.0 - p.y * 0.75);
	ALBEDO = (bord * corps * 1.1 + coeur * chaud * chaud * 1.5) * smoothstep(0.0, 0.12, force);
}
