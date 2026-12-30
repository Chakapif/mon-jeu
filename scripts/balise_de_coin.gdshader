// La colonne de lumière d'un coin ouvert (balise_de_coin.gd) : une bande debout, toujours de
// face. Un cœur franc et un halo doré, des volutes lentes qui montent. Elle garde sa largeur à
// l'écran quand on s'éloigne, et s'efface de près (« pres ») : le gardien se bat à son pied.
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, world_vertex_coords;
uniform float haut = 60.0;     // m
uniform float large = 7.0;     // m, halo compris, jusqu'à « plein » mètres ; plus large au-delà
uniform float plein = 60.0;
uniform vec2 pres = vec2(24.0, 42.0); // m : invisible avant, entière après
uniform vec3 dore : source_color = vec3(1.0, 0.78, 0.25);
varying float montre;
void vertex() {
	vec3 pied = MODEL_MATRIX[3].xyz;
	vec2 vers = CAMERA_POSITION_WORLD.xz - pied.xz;
	float loin = max(length(vers), 0.01);
	vec3 droite = vec3(vers.y, 0.0, -vers.x) / loin;
	VERTEX = pied + droite * (UV.x - 0.5) * large * max(loin / plein, 1.0) + vec3(0.0, (1.0 - UV.y) * haut, 0.0);
	montre = smoothstep(pres.x, pres.y, loin);
}
float alea(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float bruit(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(alea(i), alea(i + vec2(1.0, 0.0)), f.x), mix(alea(i + vec2(0.0, 1.0)), alea(i + vec2(1.0, 1.0)), f.x), f.y);
}
void fragment() {
	float y = 1.0 - UV.y;
	float x = abs(UV.x - 0.5) * 2.0;
	float volutes = 0.7 + 0.3 * bruit(vec2(UV.x * 6.0, y * 14.0 - TIME * 0.8));
	float coeur = 1.0 - smoothstep(0.08, 0.3, x);
	float halo = (1.0 - x) * (1.0 - x) * 0.45;
	float a = max(coeur * 0.85, halo) * volutes * (1.0 - smoothstep(0.35, 1.0, y)) * montre;
	ALBEDO = mix(dore, vec3(1.0, 0.95, 0.75), coeur * 0.5) * a;
	ALPHA = a * 0.75; // un peu de lumière en plus de la couleur : elle se lit sur le ciel comme sur la forêt
}
