shader_type spatial;
render_mode unshaded, blend_premul_alpha, cull_disabled, shadows_disabled, fog_disabled, depth_draw_never;
// L'onde de choc, au ras du sol : un rouleau de poussière bas et troué, jamais une paroi. Le
// vent se lit dans traines_du_front.gdshader et dans les débris ; les bouffées sont dans
// poussiere_du_front.gdshader. Le maillage (onde_dessin.gd) est un anneau de rayon 1 ; tout le
// mouvement est ici.
//   VERTEX  direction du secteur (x, z) et hauteur dans la vague (y, de 0 à 1)
//   UV      x : recul derrière le front, en mètres ; y : place dans le profil
//   UV2     x : où un mur arrête ce secteur ; y : angle, en radians

uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform float front = 0.0;
uniform float vitesse = 14.0;
uniform float hauteur = 6.0;
uniform float bas = 0.3;  // la part de « hauteur » que prend ce rouleau
uniform vec3 corps : source_color = vec3(0.17, 0.155, 0.135);
uniform vec3 crete : source_color = vec3(0.56, 0.53, 0.47);

varying float v_haut;
varying float v_recul;
varying float v_age;
varying float v_angle;

void vertex() {
	float arret = UV2.x;
	v_age = max(front - arret, 0.0) / vitesse; // depuis que le mur l'a arrêtée
	v_haut = VERTEX.y;
	v_recul = UV.x;
	v_angle = UV2.y;
	// Elle grandit en partant du Griffon ; contre un mur, elle gicle vers le haut.
	float taille = hauteur * bas * (0.35 + 0.65 * smoothstep(0.0, 9.0, front));
	float houle = textureLod(bruit, vec2(v_angle * 0.8, TIME * 0.12), 2.0).r;
	taille *= 0.75 + 0.7 * houle;
	float r = max(min(front, arret) + UV.x + 0.9 * v_haut * (houle - 0.5), 0.0);
	VERTEX = vec3(VERTEX.x * r, VERTEX.y * taille * (1.0 + v_age * 1.5) + 0.06, VERTEX.z * r);
}

void fragment() {
	// Elle bout : de grosses volutes qui montent, et du grain dedans.
	float gros = texture(bruit, vec2(v_angle * 1.75, v_haut * 0.5 - TIME * 0.5)).r;
	float fin = texture(bruit, vec2(v_angle * 5.1 + 0.3, v_haut * 1.3 - TIME * 1.1)).b;
	float masse = 0.65 * gros + 0.35 * fin;
	float pli = clamp((dFdx(masse) - dFdy(masse)) * 9.0, -1.0, 1.0);
	vec3 teinte = mix(corps, crete, clamp(0.75 * v_haut * v_haut + 0.9 * (masse - 0.45) + 0.35 * pli, 0.0, 1.0));
	// La crête se déchire : plus on monte, moins il en reste.
	float corps_plein = smoothstep(0.0, 0.3, masse * 1.5 - v_haut * 0.95 + 0.12);
	float traine = smoothstep(-8.0, -1.0, v_recul);
	// Par paquets : entre deux, on voit à travers.
	float paquet = smoothstep(0.35, 0.6, texture(bruit, vec2(v_angle * 0.95 + 0.1, TIME * 0.15)).r);
	float a = 0.6 * traine * corps_plein * mix(0.15, 1.0, paquet) * (1.0 - 0.6 * v_haut);
	// Devant elle, au sol, la poussière déjà arrachée : des langues, pas un trait.
	float devant = max(v_recul, 0.0) * step(v_haut, 0.04);
	if (devant > 0.02) {
		float langue = texture(bruit, vec2(v_angle * 9.0, 0.2 - TIME * 0.2)).b;
		a = 0.85 * smoothstep(0.0, 0.25, langue * 1.5 - devant / 1.3 - 0.1);
		teinte = mix(corps, crete, 0.55 + 0.6 * (fin - 0.5));
	}
	a *= 1.0 - smoothstep(0.1, 0.7, v_age);
	// Contre la caméra, une fois passée, elle ne cache pas le héros.
	a *= smoothstep(1.5, 5.0, length(VERTEX));
	ALBEDO = teinte * a;
	ALPHA = a;
}
