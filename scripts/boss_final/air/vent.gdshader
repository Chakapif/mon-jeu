shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never, shadows_disabled;
// Le vent : de la vapeur déchirée qui file le long de UV.x. Chaque filet a sa tête, claire,
// et sa traîne qui se défait derrière : on voit d'où il souffle même s'il ne bougeait pas.

uniform sampler2D bruit : repeat_enable, filter_linear_mipmap;
uniform vec4 couleur : source_color = vec4(0.86, 0.93, 0.98, 1.0);
uniform float force = 0.6;
uniform float vitesse = 2.0;
uniform float repetitions = 5.0;
// Effacé à moins de « efface_a » mètres de la caméra, entier à partir de « plein_a ».
uniform float efface_a = -1.0;
uniform float plein_a = 0.0;
// Part de vapeur partout, même entre les filets.
uniform float fond = 0.10;
// UV.y à la fin de la bande : 0,5 pour le tour d'un CylinderMesh.
uniform float v_fin = 1.0;
// Une bande vue par la tranche s'efface, ses deux bouts se défont, et elle s'évanouit avant
// de toucher le sol (à « sol_y » dans son repère) : du vent, pas une feuille posée là.
uniform bool defait = false;
uniform float bouts = 0.0;
uniform float sol_y = -1000.0;

varying float haut;

void vertex() {
	haut = VERTEX.y;
}

float filets(vec2 uv, float couloirs, float nombre, float allure) {
	float y = uv.y * couloirs;
	float hasard = fract(sin(floor(y) * 12.9898 + couloirs) * 43758.5453);
	float avance = fract(uv.x * nombre - TIME * vitesse * allure + hasard);
	return pow(avance, 2.2) * smoothstep(1.0, 0.93, avance) * sin(fract(y) * PI);
}

void fragment() {
	float n = texture(bruit, vec2(UV.x * repetitions * 0.5 - TIME * vitesse * 0.5, UV.y * 0.35)).r;
	float m = texture(bruit, vec2(UV.x * repetitions - TIME * vitesse * 0.8, UV.y * 0.9 + 0.5)).r;
	float v = UV.y / v_fin;
	float bord = smoothstep(0.0, 0.32, v + (n - 0.5) * 0.3) * smoothstep(1.0, 0.68, v + (m - 0.5) * 0.3);
	if (defait) {
		bord *= smoothstep(0.05, 0.6, abs(dot(normalize(NORMAL), VIEW))) * smoothstep(sol_y, sol_y + 1.1, haut + (n - 0.5) * 0.7);
		bord *= smoothstep(0.0, bouts + 0.001, UV.x + (m - 0.5) * bouts) * smoothstep(1.0, 0.999 - bouts, UV.x + (n - 0.5) * bouts);
	}
	vec2 uv = vec2(UV.x, v + (n - 0.5) * 0.22);
	float file = max(filets(uv, 5.0, repetitions, 1.0), 0.7 * filets(uv, 9.0, repetitions * 2.0, 1.5));
	float vapeur = smoothstep(0.38, 0.68, n * 0.5 + m * 0.5);
	ALBEDO = couleur.rgb * mix(0.72, 1.12, file);
	ALPHA = clamp(bord * (fond + 0.34 * vapeur + 0.95 * file), 0.0, 1.0) * force * couleur.a
		* smoothstep(efface_a, plein_a, length(VERTEX));
}
