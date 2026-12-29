shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_always;
// L'onde de choc : un mur de poussière arrachée, à la crête claire et déchirée. Le maillage
// (onde_dessin.gd) est un anneau de rayon 1 ; tout le mouvement est ici.
//   VERTEX  direction du secteur (x, z) et hauteur dans la vague (y, de 0 à 1)
//   UV      x : recul derrière le front, en mètres ; y : place dans le profil
//   UV2     x : où un mur arrête ce secteur ; y : angle, en radians

uniform float front = 0.0;
uniform float vitesse = 14.0;
uniform float hauteur = 6.0;
uniform vec4 corps : source_color = vec4(0.27, 0.26, 0.23, 1.0);
uniform vec4 crete : source_color = vec4(0.80, 0.79, 0.74, 1.0);

varying float v_haut;
varying float v_recul;
varying float v_age;
varying float v_angle;

float hasard(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float bruit(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hasard(i), hasard(i + vec2(1.0, 0.0)), f.x),
		mix(hasard(i + vec2(0.0, 1.0)), hasard(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	float arret = UV2.x;
	v_age = max(front - arret, 0.0) / vitesse; // depuis que le mur l'a arrêtée
	v_haut = VERTEX.y;
	v_recul = UV.x;
	v_angle = UV2.y;
	// Elle grandit en partant du Griffon ; contre un mur, elle gicle vers le haut.
	float taille = hauteur * (0.35 + 0.65 * smoothstep(0.0, 9.0, front));
	taille *= 0.9 + 0.2 * bruit(vec2(v_angle * 14.0, TIME * 3.0));
	float r = max(min(front, arret) + UV.x, 0.0);
	VERTEX = vec3(VERTEX.x * r, VERTEX.y * taille * (1.0 + v_age * 1.5) + 0.06, VERTEX.z * r);
}

void fragment() {
	float remous = bruit(vec2(v_angle * 46.0, v_haut * 3.0 - TIME * 7.0));
	float filets = smoothstep(0.6, 0.85, bruit(vec2(v_angle * 120.0, v_haut * 2.0 + v_recul * 0.4 - TIME * 9.0)));
	float ecume = smoothstep(0.72, 0.98, v_haut + remous * 0.3);
	// Le pied, devant : un trait clair au sol, on voit où elle est.
	float pied = step(0.0, v_recul - 0.02) * (1.0 - step(0.05, v_haut));
	ALBEDO = mix(corps.rgb, crete.rgb, clamp(max(ecume, pied) + 0.45 * filets, 0.0, 1.0));
	float traine = smoothstep(-8.0, -1.5, v_recul);
	ALPHA = clamp(traine * (0.78 + 0.22 * remous), 0.0, 1.0) * (1.0 - smoothstep(0.1, 0.7, v_age));
	// Contre la caméra, une fois passée, elle ne cache pas le héros.
	ALPHA *= smoothstep(1.5, 5.0, length(VERTEX));
	if (ALPHA < 0.02) {
		discard;
	}
}
