// Un fil d'ombre du Tisseombre (fil_ombre.gd) : un cœur presque noir, deux bords prune,
// qui s'effiloche. Une lueur sourde y court vers le héros : il aspire. Elle n'éclaire rien
// autour ; une attaque ennemie, elle, brille et porte la braise.
// UV.x : en travers ; UV.y : le long du fil depuis le héros, en mètres.
shader_type spatial;
render_mode unshaded, depth_draw_never, cull_disabled, shadows_disabled;

uniform vec3 coeur : source_color = vec3(0.11, 0.04, 0.09);
uniform vec3 bord : source_color = vec3(0.27, 0.10, 0.21);
uniform vec3 lueur : source_color = vec3(0.86, 0.71, 0.80);
uniform float vie = 1.0;

float hasard(vec2 p) {
	return fract(sin(dot(p, vec2(41.3, 289.1))) * 43758.5453);
}

float bruit(vec2 p) {
	vec2 i = floor(p);
	vec2 f = smoothstep(0.0, 1.0, fract(p));
	return mix(mix(hasard(i), hasard(i + vec2(1.0, 0.0)), f.x),
			mix(hasard(i + vec2(0.0, 1.0)), hasard(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	float travers = abs(UV.x * 2.0 - 1.0);
	float usure = bruit(vec2(UV.x * 5.0, UV.y * 3.0 - TIME * 5.0));
	float largeur = mix(0.45, 0.95, usure) * vie + 0.001;
	float pale = smoothstep(largeur - 0.28, largeur - 0.05, travers);
	float gorgee = pow(0.5 + 0.5 * sin(UV.y * 3.2 + TIME * 22.0), 6.0) * smoothstep(0.7, 0.0, travers);
	ALBEDO = mix(mix(coeur, bord, pale * 0.9), lueur, gorgee * 0.65);
	ALPHA = (1.0 - smoothstep(largeur - 0.06, largeur, travers)) * smoothstep(0.0, 0.25, vie);
}
