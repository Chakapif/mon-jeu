// La fumée d'un feu d'alarme vue de loin, et la lueur à son pied : une seule bande debout,
// toujours de face, dessinée en une fois. Près de la caméra elle s'efface (« pres ») : la
// petite fumée du bûcher prend le relais. Le feu l'éclaire par en dessous.
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, world_vertex_coords;
uniform float haut = 60.0;     // m
uniform float large = 20.0;    // m, toute la bande ; la fumée n'en remplit que le milieu
uniform vec2 vent = vec2(9.0, 4.0); // m : de combien le sommet s'écarte du pied
uniform vec2 pres = vec2(24.0, 48.0); // m : invisible avant, entière après
uniform float force = 0.0;     // 0 éteint, 1 franc
uniform float graine = 0.0;
uniform vec3 gris : source_color = vec3(0.23, 0.22, 0.22);
uniform vec3 clair : source_color = vec3(0.50, 0.48, 0.46);
uniform vec3 feu : source_color = vec3(1.0, 0.45, 0.13);
varying float montre;
void vertex() {
	vec3 pied = MODEL_MATRIX[3].xyz;
	vec2 vers = CAMERA_POSITION_WORLD.xz - pied.xz;
	float loin = max(length(vers), 0.01);
	vec3 droite = vec3(vers.y, 0.0, -vers.x) / loin;
	float y = 1.0 - UV.y;
	vec2 ecart = vent * y * y;
	VERTEX = pied + droite * (UV.x - 0.5) * large + vec3(ecart.x, y * haut, ecart.y);
	montre = smoothstep(pres.x, pres.y, loin) * force;
}
float alea(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float bruit(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(alea(i), alea(i + vec2(1.0, 0.0)), f.x), mix(alea(i + vec2(0.0, 1.0)), alea(i + vec2(1.0, 1.0)), f.x), f.y);
}
void fragment() {
	float y = 1.0 - UV.y;
	float x = (UV.x - 0.5) * large;
	float m = y * haut;
	// elle serpente en montant : son axe se déplace, donc aucun de ses bords n'est droit
	x += ((bruit(vec2(m * 0.085 - TIME * 0.22, graine)) - 0.5) * 0.34 + (bruit(vec2(m * 0.24 - TIME * 0.5, graine + 9.0)) - 0.5) * 0.14) * large * smoothstep(0.02, 0.35, y);
	// des volutes qui montent, plus larges et plus lentes vers le haut
	vec2 p = vec2(x * 0.34, m * 0.22 - TIME * 0.75) + graine;
	float n = bruit(p) * 0.55 + bruit(p * 2.1 + 5.3) * 0.3 + bruit(p * 4.3 + 1.7) * 0.15;
	float rayon = mix(0.9, large * 0.27, pow(y, 0.7)) * mix(0.75, 1.25, bruit(vec2(m * 0.16 - TIME * 0.4, graine + 3.0)));
	float bord = 1.0 - smoothstep(0.35, 1.0, abs(x) / rayon + (n - 0.5) * 1.3);
	float a = bord * smoothstep(0.5, 3.0, m) * (1.0 - smoothstep(0.55, 1.0, y)) * mix(0.55, 1.0, n) * 0.9;
	float vacille = 0.88 + 0.12 * sin(TIME * 9.0 + graine * 7.0) * sin(TIME * 5.3 + graine);
	float par_dessous = exp(-m / 13.0) * vacille;
	vec3 fumee = mix(gris, clair, n) + feu * par_dessous * 1.1;
	float halo = max(1.0 - length(vec2((UV.x - 0.5) * large, m - 2.5)) / (large * 0.46), 0.0);
	vec3 lueur = feu * halo * halo * 0.9 * vacille;
	ALBEDO = (fumee * a + lueur) * montre;
	ALPHA = a * montre;
}
