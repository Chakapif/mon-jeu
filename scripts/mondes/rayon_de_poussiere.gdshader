// rayon_de_poussiere.gdshader — Un rayon de soleil chargé de poussière, dans le noir
// (la tombe du Livre, tombe_du_livre.gd). Il s'ajoute à ce qui est derrière lui : plus clair au
// cœur qu'au bord, plus faible en haut et à ras du sable, des voiles de poussière qui passent.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec4 couleur : source_color = vec4(1.0, 0.85, 0.64, 1.0);
uniform float force = 0.35;
uniform float voiles = 0.35;  // part de la lumière qui suit la poussière

float bruit(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	float a = fract(sin(dot(i, vec2(127.1, 311.7))) * 43758.5453);
	float b = fract(sin(dot(i + vec2(1.0, 0.0), vec2(127.1, 311.7))) * 43758.5453);
	float c = fract(sin(dot(i + vec2(0.0, 1.0), vec2(127.1, 311.7))) * 43758.5453);
	float d = fract(sin(dot(i + vec2(1.0, 1.0), vec2(127.1, 311.7))) * 43758.5453);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

void fragment() {
	float face = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float coeur = pow(face, 2.5);
	float long = smoothstep(0.0, 0.18, UV.y) * (1.0 - smoothstep(0.9, 1.0, UV.y)) * mix(0.55, 1.0, UV.y);
	float poussiere = bruit(vec2(UV.x * 9.0, UV.y * 3.0 - TIME * 0.05)) * bruit(vec2(UV.x * 23.0 + TIME * 0.02, UV.y * 7.0));
	float part = coeur * long * mix(1.0, 0.4 + poussiere * 1.6, voiles);
	ALBEDO = couleur.rgb * part * force;
}
