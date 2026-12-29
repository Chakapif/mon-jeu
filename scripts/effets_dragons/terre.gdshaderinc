// Ce que partagent le sol et les mottes d'une attaque de dragon : où est le bord exact, la
// hauteur du terrain, et où en est chaque endroit. Tout est en mètres, depuis le nœud.

uniform float retombe_s = 0.35;  // le liseré s'éteint ce temps après le coup

uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform sampler2D releve : filter_linear, repeat_disable;  // r : hauteur du terrain ; g : mètres jusqu'au bord, négatif dehors
uniform vec4 cadre = vec4(0.0, 0.0, 1.0, 1.0);  // coin du relevé, puis 1 / sa taille
uniform float eau = -1000.0;      // hauteur de l'eau : là, ni terre ni mottes, seulement le bord
uniform vec2 origine;            // d'où part le coup
uniform float depart_m = 0.0;    // de là au premier point de la zone
uniform float portee = 10.0;     // et au plus loin
uniform float part = 0.0;        // l'annonce, de 0 à 1
uniform float age = -1.0;        // secondes depuis le coup ; négatif : pas encore
uniform float onde_s = 0.3;      // le coup met ce temps à aller au bout
uniform float refroidit_s = 3.0;
uniform float reste_s = 7.0;     // puis le sol redevient comme avant
uniform float chauffe_du_coup = 1.0;

vec2 relever(vec2 p) {
	return textureLod(releve, (p - cadre.xy) * cadre.zw, 0.0).rg;
}

float au_sec(float hauteur) {
	return smoothstep(0.01, 0.12, hauteur - eau);
}

float loin_de_lui(vec2 p) {
	return clamp((length(p - origine) - depart_m) / max(portee - depart_m, 0.01), 0.0, 1.0);
}

// Toute la zone réagit dès le début, puis de plus en plus, d'abord près de lui. De 0 à 1.
float travail_a(float loin) {
	float gagne = clamp(part * 1.45 - loin * 0.4, 0.0, 1.0);
	return 0.3 * smoothstep(0.0, 0.06, part) + 0.7 * gagne * gagne;
}

float tient() {
	return 1.0 - smoothstep(retombe_s * 0.6, retombe_s, age);
}

// Secondes depuis que le coup est passé ici ; négatif : pas encore.
float passe_a(float loin) {
	return age < 0.0 ? -1.0 : age - loin * onde_s;
}

// 1 juste derrière le coup, puis ça refroidit.
float chaud_a(float loin) {
	float t = passe_a(loin);
	return t < 0.0 ? 0.0 : exp(-t * 3.0 / refroidit_s) * chauffe_du_coup;
}

// Quand un morceau lâche, selon son tirage : l'un après l'autre, d'un coup sec.
float lache(float loin, float tirage) {
	float seuil = 0.16 + 0.76 * fract(tirage * 7.31);
	return smoothstep(seuil, seuil + 0.14, travail_a(loin));
}
