// Les feux d'alarme qui répondent hors de la carte, tous dessinés en une fois : une lueur au
// sommet, puis sa fumée qui monte. Aucune lampe, aucune ombre, rien qui bouge ailleurs qu'ici.
// Chaque feu (INSTANCE_CUSTOM) : quand il prend (s), sa taille, son hasard.
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, world_vertex_coords;
uniform float depuis = -1.0;        // s depuis que la chaîne est partie ; négatif : rien
uniform float haut = 70.0;          // m, à la taille 1
uniform float large = 34.0;
uniform float monte_s = 16.0;       // la fumée met ce temps à atteindre toute sa hauteur
uniform vec2 vent = vec2(12.0, 5.0);
uniform vec3 gris : source_color = vec3(0.23, 0.22, 0.22);
uniform vec3 clair : source_color = vec3(0.52, 0.50, 0.48);
uniform vec3 feu : source_color = vec3(1.0, 0.45, 0.13);
varying vec3 v; // âge, hasard, taille
void vertex() {
	vec3 pied = MODEL_MATRIX[3].xyz;
	vec2 vers = CAMERA_POSITION_WORLD.xz - pied.xz;
	float loin = max(length(vers), 0.01);
	float taille = INSTANCE_CUSTOM.y;
	float y = 1.0 - UV.y;
	vec2 ecart = vent * y * y * taille;
	VERTEX = pied + vec3(vers.y, 0.0, -vers.x) / loin * (UV.x - 0.5) * large * taille
		+ vec3(ecart.x, (y * haut - 6.0) * taille, ecart.y);
	v = vec3(depuis - INSTANCE_CUSTOM.x, INSTANCE_CUSTOM.z, taille);
	if (depuis < 0.0 || v.x < 0.0) { VERTEX = pied; } // pas encore pris : rien à dessiner
}
float alea(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float bruit(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(alea(i), alea(i + vec2(1.0, 0.0)), f.x), mix(alea(i + vec2(0.0, 1.0)), alea(i + vec2(1.0, 1.0)), f.x), f.y);
}
void fragment() {
	float x = (UV.x - 0.5) * large;
	float m = (1.0 - UV.y) * haut - 6.0;
	float pris = smoothstep(0.0, 1.2, v.x);
	float flambee = 1.0 + 1.6 * exp(-v.x * 1.1); // il s'embrase, puis se calme
	float sommet = 8.0 + (haut - 14.0) * (1.0 - exp(-max(v.x - 1.0, 0.0) * 3.0 / monte_s));
	vec2 p = vec2(x * 0.26, m * 0.17 - TIME * 0.5) + v.y;
	float n = bruit(p) * 0.6 + bruit(p * 2.3 + 5.3) * 0.4;
	float rayon = mix(1.2, large * 0.30, pow(clamp(m / haut, 0.0, 1.0), 0.7));
	float bord = 1.0 - smoothstep(0.35, 1.0, abs(x) / rayon + (n - 0.5) * 1.2);
	float a = bord * smoothstep(0.5, 4.0, m) * (1.0 - smoothstep(sommet * 0.6, sommet, m)) * mix(0.55, 1.0, n) * 0.85 * smoothstep(1.0, 4.0, v.x);
	float vacille = 0.9 + 0.1 * sin(TIME * 7.0 + v.y * 9.0) * sin(TIME * 4.1 + v.y);
	vec3 fumee = mix(gris, clair, n) + feu * exp(-max(m, 0.0) / 13.0) * vacille;
	float d = length(vec2(x, m - 2.0));
	// une lueur diffuse, jamais un rond : son bord ondule, tremble, et la fumée la mange en haut
	float tremble = bruit(vec2(atan(m - 2.0, x) * 1.6 + v.y, TIME * 1.7)) - 0.5;
	float halo = max(1.0 - d / (large * (0.47 + 0.10 * tremble)), 0.0);
	halo *= 0.72 + 0.56 * bruit(vec2(x, m) * 0.21 + vec2(v.y, -TIME * 0.9));
	float coeur = 1.0 - smoothstep(1.2, 3.4, d);
	vec3 lueur = (feu * halo * halo * halo * 1.15 + vec3(1.0, 0.82, 0.52) * coeur) * vacille * flambee * pris;
	ALBEDO = fumee * a + lueur;
	ALPHA = a;
}
