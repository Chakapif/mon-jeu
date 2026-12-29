shader_type spatial;
render_mode unshaded, cull_front, depth_draw_never, shadows_disabled, fog_disabled;
// Un ciel couvert autour du combat : cendre ou nuages, en vagues qui passent. Il bouche
// l'horizon et laisse, plus haut, des trous sur le vrai ciel de la carte. Les ventres
// des nuages prennent la lueur du sol, leurs bords la lumière froide d'en haut.

uniform sampler2D bruit : repeat_enable, filter_linear_mipmap;
uniform vec3 horizon : source_color = vec3(0.15, 0.08, 0.05);
uniform vec3 ventre : source_color = vec3(0.10, 0.07, 0.065);
uniform vec3 bord : source_color = vec3(0.30, 0.31, 0.36);
uniform vec3 rougeoie : source_color = vec3(0.0);
uniform float tuile = 0.16;
uniform vec2 derive = vec2(0.004, 0.0025);
uniform float vide = 0.30;
uniform float plein = 0.52;
// Au-dessous de cette part de la hauteur, plus un trou.
uniform float couvre = 0.35;
uniform float densite : hint_range(0.0, 1.0) = 1.0;

varying vec3 sens;

void vertex() {
	sens = VERTEX;
}

float nuage(vec2 p) {
	float a = texture(bruit, p + derive * TIME).r;
	float b = texture(bruit, p * 2.7 - derive * TIME * 1.7 + 0.3).r;
	float c = texture(bruit, p * 7.0 + derive * TIME * 3.0 + 0.6).r;
	return a * 0.56 + b * 0.3 + c * 0.14;
}

void fragment() {
	vec3 d = normalize(sens);
	float h = max(d.y, 0.0);
	vec2 p = d.xz / (h + 0.22) * tuile;
	float n = nuage(p);
	float n2 = nuage(p + vec2(0.018, 0.011));
	float pose = smoothstep(0.0, couvre, h);
	float pris = mix(1.0, smoothstep(vide, plein, n), pose * pose);
	float bosse = clamp(0.5 + (n - n2) * 5.0, 0.0, 1.0);
	float epais = smoothstep(vide, plein + 0.25, n);
	vec3 c = mix(bord, ventre, smoothstep(0.0, 0.7, epais)) * mix(0.55, 1.45, bosse);
	c += rougeoie * pow(1.0 - h, 2.0) * smoothstep(0.35, 0.7, n) * (0.5 + bosse);
	ALBEDO = mix(horizon * mix(1.0, mix(0.85, 1.15, bosse), smoothstep(0.02, 0.16, h)), c, smoothstep(0.0, 0.32, h));
	ALPHA = pris * densite;
}
