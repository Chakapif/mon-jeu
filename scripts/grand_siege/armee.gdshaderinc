// Où se tient chaque soldat de l'armée. Partagé par les corps (foule.gdshader) et leurs feux
// (feux.gdshader) : un feu suit toujours celui qui le porte.
//
// INSTANCE_CUSTOM : x = place dans la largeur de la gorge (0 à 1), y = mètres derrière le premier
// rang / 256, z = colonne qu'il peut rejoindre (0 : aucune ; 1, 2, 3 : une échelle), w = hasard.

uniform sampler2D relief : filter_linear, repeat_disable;  // hauteurs, en mètres
uniform float cote = 320.0;       // m, le côté du terrain
uniform float front = 160.0;      // m, du mur au premier rang
uniform float marche = 0.0;       // 0 : immobile, 1 : au pas
uniform float allee = 0.0;        // 0 : fermée, 1 : la foule s'écarte devant la porte
uniform float porte_x = 12.0;
uniform float horloge = 0.0;      // s, celle du siège : elle s'arrête avec le jeu
uniform float coup = 0.0;         // 0 à 1 : les armes levées avant de frapper le sol
uniform vec3 colonnes = vec3(0.0);    // 0 : dans la foule, 1 : en file jusqu'à l'échelle
uniform vec3 colonnes_x = vec3(-36.0, 0.0, 36.0);
uniform float recul = 0.0;        // m, l'armée se retire
uniform vec3 trou = vec3(0.0);        // x, z, rayon : la foule s'ouvre autour du héros
uniform vec3 cercle = vec3(0.0);      // x, z, rayon : et autour de ceux qui tiennent encerclés
// Là où un cheval ou un coup du héros est passé (armee.gd, bousculer) : x, z, l'instant, le rayon.
const int SILLONS = 64;
uniform vec4 sillon[SILLONS];
uniform int sillons = 0;
// La charge des cavaliers (charge.gd) : elle part de choc.xy vers choc.zw et a déjà parcouru choc_m.
uniform vec4 choc = vec4(0.0, 0.0, -1.0, 0.0);
uniform float choc_m = -1000.0;
uniform float choc_vitesse = 14.0;
uniform float fuite_m = 0.0;      // m : au loin, la débandade gagne en rond autour du choc (choc.xy)

// Le milieu et la demi-largeur de la gorge : les mêmes courbes que outils/grand_siege/relief.py.
float axe(float z) {
	return -46.0 * smoothstep(88.0, 165.0, -z) + 3.0 * sin(z / 27.0) * smoothstep(20.0, 50.0, -z);
}

float demi_largeur(float z) {
	// Dans la cour basse, la foule reste loin des escaliers et du second mur.
	return 43.0 + 7.0 * smoothstep(8.0, 45.0, -z) - 17.0 * smoothstep(95.0, 160.0, -z) - 7.0 * smoothstep(20.0, 46.0, z);
}

float hauteur(vec2 p) {
	return textureLod(relief, (p / cote) + 0.5, 0.0).r;
}

// Depuis combien de secondes un cheval a bousculé celui qui se tient en [p] ; négatif : debout.
float bouscule(vec2 p, float hasard) {
	float depuis = -1.0;
	for (int i = 0; i < sillons; i++) {
		vec2 d = p - sillon[i].xy;
		float r = sillon[i].w * (0.8 + 0.2 * fract(hasard * 61.0));
		if (dot(d, d) < r * r) {
			depuis = max(depuis, horloge - sillon[i].z - fract(hasard * 47.0) * 0.18);
		}
	}
	return depuis;
}

// Il s'écarte du rond [t] (x, z, rayon), jusqu'à son bord.
vec2 ecarte(vec2 p, vec3 t) {
	vec2 de = p - t.xy;
	float loin = length(de) + 0.001;
	return p + de / loin * max(t.z - loin, 0.0);
}

// Rend sa place dans le monde ; [vers] : la direction où il regarde.
vec3 place(vec4 soi, out vec2 vers) {
	float z = -(front + recul + soi.y * 256.0);
	float x = axe(z) + (soi.x * 2.0 - 1.0) * (demi_largeur(z) - 2.5);
	float ecart = x - porte_x;
	float pousse = allee * (1.0 - smoothstep(3.5, 14.0, abs(ecart)));
	x += (ecart < 0.0 ? -1.0 : 1.0) * pousse * 6.0;
	vec2 p = vec2(x, z);
	vers = normalize(vec2(axe(z + 6.0) - axe(z), 6.0));
	if (soi.z > 0.5) {
		int k = int(soi.z + 0.5) - 1;
		float a = smoothstep(0.0, 1.0, clamp(colonnes[k] * 1.5 - fract(soi.w * 7.3) * 0.5, 0.0, 1.0));
		float rang = fract(soi.w * 31.7);
		vec2 file = vec2(colonnes_x[k] + (fract(soi.w * 113.0) - 0.5) * 2.4, mix(-8.5, -front, rang));
		vers = normalize(mix(vers, normalize(file - p + vec2(0.0, 0.01)), a * (1.0 - a) * 4.0));
		p = mix(p, file, a);
	}
	if (trou.z + cercle.z > 0.0 && bouscule(p, soi.w) < 0.0) {  // à terre, il reste où il est tombé
		p = ecarte(ecarte(p, cercle), trou);
	}
	return vec3(p.x, hauteur(p), p.y);
}

// Depuis combien de secondes la charge l'a renversé ; négatif : pas encore.
float la_charge(vec2 p, float hasard) {
	if (p.y > -75.0) {  // devant le mur et dans la cour : la vague des chevaux
		return (choc_m - dot(p - choc.xy, choc.zw) - fract(hasard * 91.0) * 3.0) / choc_vitesse;
	}
	return (fuite_m - length(p - choc.xy) - fract(hasard * 91.0) * 6.0) / choc_vitesse;
}

// Depuis combien de secondes il est renversé, par la charge ou par un cheval ; négatif : debout.
float a_terre(vec2 p, float hasard) {
	return sillons > 0 ? max(la_charge(p, hasard), bouscule(p, hasard)) : la_charge(p, hasard);
}

// Vers où il tombe (xy), et de combien il a basculé (z, en radians). Bousculé avant la charge, n'importe où.
vec3 chute(float depuis, vec2 p, float hasard) {
	vec2 sens = normalize(choc.zw + (vec2(fract(hasard * 37.0), fract(hasard * 71.0)) - 0.5) * 1.1);
	if (sillons > 0 && depuis > la_charge(p, hasard) + 0.001) {
		sens = vec2(cos(hasard * 628.0), sin(hasard * 628.0));
	}
	return vec3(sens, min(max(depuis, 0.0) * (3.0 + 3.0 * fract(hasard * 19.0)), 1.52));
}

// Une direction du corps, la normale par exemple, basculée comme lui.
vec3 bascule(vec3 v, vec3 c) {
	float avant = dot(v.xz, c.xy);
	return vec3(v.x + c.x * (avant * cos(c.z) + v.y * sin(c.z) - avant), v.y * cos(c.z) - avant * sin(c.z),
			v.z + c.y * (avant * cos(c.z) + v.y * sin(c.z) - avant));
}

// Le corps [v], pris au sol, est soulevé, jeté dans le sens de la charge, et y reste.
vec3 renverse(vec3 v, float depuis, vec2 p, float hasard) {
	if (depuis <= 0.0) {
		return v;
	}
	float elan = p.y > -1.0 ? 1.0 : 0.25;
	vec3 c = chute(depuis, p, hasard);
	v = bascule(v, c);
	v.y = max(v.y + 0.16 * sin(c.z), 0.04);  // couché sur le sol, pas à moitié dedans
	v.xz += c.xy * (3.0 + 5.0 * fract(hasard * 23.0)) * (1.0 - exp(-2.2 * depuis)) * elan;
	v.y += max((3.5 + 3.5 * fract(hasard * 29.0)) * depuis - 4.9 * depuis * depuis, 0.0) * elan;
	return v;
}
