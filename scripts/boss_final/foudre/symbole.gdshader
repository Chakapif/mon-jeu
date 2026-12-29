shader_type spatial;
// Une charge, faite de foudre : boule pleine pour 1, anneau vide pour 0. La forme suffit,
// la couleur la répète.
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec3 teinte : source_color = vec3(0.2, 0.6, 1.0);
uniform float creux = 0.0;
// Vrai : toujours tournée vers la caméra (en l'air) ; faux : posée à plat.
uniform bool de_face = false;
// Tout près de la caméra, elle s'efface. [invisible, entière], en mètres. La caméra peut venir à
// 2 m du héros : la charge qu'il porte doit rester visible.
uniform vec2 efface_m = vec2(1.2, 2.4);

void vertex() {
	if (de_face) {
		float taille = length(MODEL_MATRIX[0].xyz);
		MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * taille,
			INV_VIEW_MATRIX[1] * taille, INV_VIEW_MATRIX[2] * taille, MODEL_MATRIX[3]);
	}
}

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

float filet(vec2 p, float grosseur) {
	return 1.0 - smoothstep(0.0, grosseur, abs(bruit(p) - 0.5));
}

void fragment() {
	vec2 p = UV - 0.5;
	float rayon = length(p) * 2.0;
	// Le bord ondule un peu, sans jamais changer la forme.
	vec2 vers = p / max(length(p), 0.0001);
	float onde = bruit(vers * 2.6 + vec2(7.0, TIME * 0.7)) + 0.5 * bruit(vers * 6.0 + vec2(-TIME * 0.9, 3.0)) - 0.75;
	float r = rayon + onde * 0.09;
	float net = fwidth(rayon) + 0.02;
	float plein = 1.0 - smoothstep(0.66 - net, 0.66 + net, r);
	float vide = 1.0 - smoothstep(0.42 - net, 0.42 + net, r);
	float signe = plein * (1.0 - vide * creux);
	// Un halo autour du signe seulement : le milieu de l'anneau reste vraiment vide.
	float halo = pow(clamp(1.0 - rayon, 0.0, 1.0), 1.6) * (1.0 - vide * creux) * 0.6;
	// Des filets de foudre courent dedans, sur un fond plus sombre.
	vec2 q = p * 7.0;
	q += 1.6 * vec2(bruit(q * 0.7 + vec2(TIME * 0.4, 0.0)), bruit(q * 0.7 + vec2(9.0, -TIME * 0.5)));
	float filets = max(filet(q, 0.15), filet(q * 1.9 + vec2(4.0, 0.0), 0.10) * 0.5);
	float coeur = mix(pow(1.0 - smoothstep(0.0, 0.6, r), 1.3) * 0.9,
		(1.0 - smoothstep(0.0, 0.13, abs(r - 0.54))) * 0.25, creux);
	float bord = (1.0 - smoothstep(0.0, 0.07, abs(r - 0.62))) * 0.25;
	float blanc = clamp(coeur + filets * 0.55 + bord, 0.0, 1.0);
	float fond = mix(0.75, 0.85, creux);
	ALBEDO = mix(teinte * mix(fond, 1.0, clamp(coeur + filets + bord, 0.0, 1.0)), vec3(1.0), blanc);
	ALPHA = clamp(signe + halo, 0.0, 1.0) * smoothstep(efface_m.x, efface_m.y, length(VERTEX));
}
