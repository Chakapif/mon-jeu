// Un signe flottant : une planche de outils/signes_fer.py (R lumière du fer, G ce qui
// brille, B ordre de l'effritement, A distance au bord), tournée vers la caméra.
// Deux allures, « style » : 0, du fer forgé où la braise reste ; 1, de la fumée qui luit.
// Tout vient de « age » et de « fin » : un signe ne demande aucun calcul au processeur.

uniform sampler2D planche : filter_linear_mipmap, repeat_disable;
uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform vec3 couleur : source_color = vec3(1.0, 0.25, 0.08);
uniform float style = 0.0;
/// Côté de la lettre en mètres ; en part de l'écran si « fixe » (comme Label3D.fixed_size).
uniform float taille = 0.9;
uniform float fixe = 0.0;
/// Secondes depuis sa naissance, et part de sa disparition, de 0 à 1.
uniform float age = 10.0;
uniform float fin = 0.0;
/// Ce qui reste de chaleur dans le fer une fois refroidi, et la force de ce qui brille.
uniform float chaleur = 0.35;
uniform float eclat = 1.6;
/// Le halo coloré autour, et l'ombre qui le détache d'un ciel clair.
uniform float halo = 0.35;
uniform float ombre = 0.6;
uniform float etincelles = 0.0;
uniform float graine = 0.0;

const float MARGE = 1.9;    // le quad dépasse la lettre : halo, étincelles et fumée
const float PORTEE = 0.09;  // comme dans signes_fer.py

varying float grain;

void vertex() {
	vec3 ici = MODEL_MATRIX[3].xyz;
	grain = graine;
	float cote = taille * MARGE;
	mat4 vue = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], vec4(ici, 1.0));
	if (fixe > 0.5) {
		cote *= -vue[3].z;
	}
	// Né plus gros, il se pose en un dixième de seconde.
	cote *= 1.0 + 0.28 * exp(-age * 22.0);
	VERTEX *= cote;
	MODELVIEW_MATRIX = vue;
}

float hasard(float n) {
	return fract(sin(n * 127.1 + grain * 3.7) * 43758.5453);
}

float ecart(vec2 p) {
	vec2 q = clamp(p, 0.0, 1.0);
	return (texture(planche, q).a - 0.5) * 2.0 * PORTEE - length(p - q);
}

// Des grains arrachés au fer : à la naissance ils jaillissent, à la fin ils montent.
vec2 grains(vec2 p) {
	float feu = 0.0;
	float cendre = 0.0;
	for (int i = 0; i < int(etincelles); i++) {
		float n = float(i);
		vec2 depart = vec2(0.5 + (hasard(n) - 0.5) * 0.22, 0.12 + 0.7 * hasard(n + 40.0));
		float t = age - 0.12 * hasard(n + 9.0);
		if (t > 0.0 && t < 0.7) {
			vec2 elan = vec2(hasard(n + 80.0) - 0.5, hasard(n + 120.0) - 0.7) * 1.7;
			vec2 lieu = depart + elan * t + vec2(0.0, 1.3) * t * t;
			vec2 sens = normalize(elan + vec2(0.0, 2.6) * t);
			vec2 e = p - lieu;
			e = vec2(dot(e, sens) * 0.35, dot(e, vec2(-sens.y, sens.x)));
			feu += smoothstep(0.011, 0.002, length(e)) * (1.0 - t / 0.7);
		}
		float m = fin * 1.25 - 0.45 * hasard(n + 200.0);
		if (m > 0.0 && m < 1.0) {
			vec2 lieu = depart + vec2((hasard(n + 240.0) - 0.4) * 0.35, -0.38) * m
				+ vec2(sin(m * 9.0 + n) * 0.02, 0.0);
			float g = smoothstep(0.012, 0.004, length(p - lieu)) * (1.0 - m);
			feu += g * step(0.4, hasard(n + 300.0)) * (1.0 - m);
			cendre += g;
		}
	}
	return vec2(feu, cendre);
}

vec4 fer(vec2 p, float d, float net) {
	vec4 s = texture(planche, clamp(p, 0.0, 1.0));
	float rongee = texture(bruit, p * 0.7 + grain).r;
	float ordre = 0.45 * s.b + 0.2 * rongee + 0.35 * p.y;
	float seuil = mix(-0.15, 1.1, fin);
	float reste = smoothstep(seuil - 0.015, seuil + 0.015, ordre);
	float dedans = smoothstep(-net, net, d) * reste;
	// Blanc de chaleur en naissant, il refroidit ; la braise reste dans les fentes et là où il s'effrite.
	float neuf = exp(-age * 5.0);
	float chaud = mix(chaleur, 1.0, neuf);
	float souffle = 0.8 + 0.2 * sin(TIME * 2.3 + rongee * 9.0 + grain);
	float ronge = exp(-max(ordre - seuil, 0.0) * 22.0) * step(0.001, fin);
	vec3 metal = vec3(0.62, 0.68, 0.76) * pow(s.r, 2.0) * 1.25;
	vec3 lumiere = couleur * (pow(s.g, 1.5) * eclat * souffle + chaud * (0.25 + 0.75 * s.r) * (0.55 + 0.5 * rongee));
	lumiere += mix(couleur, vec3(1.0, 0.86, 0.62), 0.6) * neuf * 0.8;
	lumiere += mix(couleur, vec3(1.0, 0.7, 0.35), 0.35) * ronge * 1.8;
	vec3 matiere = metal * (1.0 - 0.6 * chaud) + lumiere;
	// Autour : une ombre contre le ciel, et la lueur de la braise.
	float pres = pow(clamp(1.0 + d / PORTEE, 0.0, 1.0), 2.0) * (1.0 - fin) * min(age * 12.0, 1.0);
	float lueur = pres * halo * (0.6 + 0.8 * neuf) * souffle;
	vec3 autour = couleur * lueur * 1.3;
	float voile = clamp(max(pres * ombre, lueur), 0.0, 1.0);
	return vec4(mix(autour / max(voile, 0.001), matiere, dedans), max(dedans, voile * 0.85));
}

vec4 fumee(vec2 p, float d, float net) {
	float t = TIME + grain * 7.0;
	vec2 large = vec2(texture(bruit, p * 0.45 + vec2(grain, t * 0.09)).r, texture(bruit, p * 0.45 + vec2(t * 0.05, grain + t * 0.07)).b) - 0.5;
	vec2 fin2 = vec2(texture(bruit, p * 1.3 + vec2(0.3, t * 0.21)).r, texture(bruit, p * 1.3 + vec2(t * 0.1, 0.7 + t * 0.17)).b) - 0.5;
	// Elle se rassemble en un instant, puis se défait en montant.
	float defait = exp(-age * 9.0) + fin * fin;
	vec2 derive = large * (0.035 + 0.5 * defait) + fin2 * (0.022 + 0.12 * defait);
	float corps = 0.0;
	float traine = 0.0;
	for (int k = 0; k < 6; k++) {
		float h = float(k);
		vec2 q = p + derive * (1.0 + h * 0.9) + vec2(large.x * 0.1 * h, h * (0.030 + 0.03 * fin));
		float e = ecart(q);
		float plein = smoothstep(-0.012 - 0.008 * h, 0.022, e);
		if (k == 0) {
			corps = plein;
		} else {
			traine += plein * (1.0 - h / 6.0) * 0.36;
		}
	}
	float troue = texture(bruit, p * 0.9 + vec2(grain * 0.5, t * 0.16)).r;
	traine *= smoothstep(0.25, 0.7, troue);
	float coeur = smoothstep(0.004, 0.034, ecart(p + derive));
	float force = (1.0 - smoothstep(0.35, 1.0, fin)) * min(age * 9.0, 1.0);
	float densite = clamp(corps * (0.75 + 0.35 * troue) + traine * 0.8, 0.0, 1.0) * force;
	float pres = pow(clamp(1.0 + d / PORTEE, 0.0, 1.0), 1.5) * force;
	vec3 clair = mix(couleur, vec3(1.0), 0.45);
	vec3 teinte = couleur * (0.35 + 0.8 * corps + 0.35 * traine) + clair * coeur * eclat * 0.6 * (0.7 + 0.5 * troue);
	teinte += couleur * exp(-age * 6.0) * 1.5;
	float voile = max(pres * ombre * 0.75, pres * halo * 0.6);
	vec3 autour = couleur * pres * halo * 0.8 / max(voile, 0.001);
	return vec4(mix(autour, teinte, densite / max(densite + voile * (1.0 - densite), 0.001)), max(densite, voile * 0.8));
}

void fragment() {
	vec2 p = (UV - 0.5) * MARGE + 0.5;
	float d = ecart(p);
	float net = max(fwidth(d), 0.0015);
	vec4 vu = style < 0.5 ? fer(p, d, net) : fumee(p, d, net);
	if (etincelles > 0.0) {
		vec2 g = min(grains(p), vec2(1.0));
		vec3 feu = mix(couleur, vec3(1.0, 0.8, 0.5), 0.5) * 2.2;
		vu = mix(vu, vec4(vec3(0.03), 1.0), g.y * 0.8 * (1.0 - g.x));
		vu = mix(vu, vec4(feu, 1.0), g.x);
	}
	ALBEDO = vu.rgb;
	ALPHA = clamp(vu.a, 0.0, 1.0);
}
