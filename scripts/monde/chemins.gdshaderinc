// Les chemins d'un monde : terre nue aux bords rongés, ornières, flaques. chemins.png
// (outils/mondes/fabriquer.py) ne donne que la distance à l'axe, en demi-largeurs : 0 sur l'axe,
// 4 loin de tout chemin. Le reste se calcule ici, au centimètre près. Sans l'image : aucun chemin.
#include "res://scripts/monde/mottes.gdshaderinc"
uniform sampler2D chemins : filter_linear_mipmap, repeat_disable, hint_default_white;
uniform vec4 chemins_zone = vec4(0.0, 0.0, 1.0, 1.0); // ce que couvre l'image : x, z, largeur, longueur (m)
uniform vec3 flaque_ciel = vec3(0.12, 0.13, 0.15);     // le ciel dans les flaques
uniform vec3 flaque_fond = vec3(0.05, 0.044, 0.036);   // l'eau boueuse, vue d'en haut

const float CHEMIN_LOIN = 3.9;
const float CHEMIN_ORNIERE = 0.62;  // place d'une ornière, en demi-largeurs

struct Chemin {
	float ici;      // 1 : l'image des matières n'a plus rien à dire du chemin, on est dessus
	float terre;    // part de terre nue
	float orniere;
	float flaque;
	vec2 pente;     // vers x et z
};

// Moins de 1 : la terre est nue. Plus de 1 : l'herbe a repris. Elle mange les bords, par
// mottes, et tient par endroits au milieu, entre les ornières.
float chemin_use(vec2 p, float d) {
	float u = d + (mottes(p * 0.16) - 0.5) * 0.5 + (mottes(p * 0.9) - 0.5) * 0.8
		+ (mottes(p * 3.1) - 0.5) * 0.4;
	float milieu = 1.0 - smoothstep(0.26, 0.42, d + (mottes(p * 2.3 + 8.0) - 0.5) * 0.2);
	return max(u, 1.3 * milieu * smoothstep(0.45, 0.6, mottes(p * 0.3 + 40.0)));
}

// [plat] : 1 sur un sol plat, 0 en pente ; l'eau ne tient que sur le plat. [loin_m] : la distance
// à l'oeil ; au loin, les ornières s'effacent : leur creux ferait un trait noir.
Chemin lire_le_chemin(vec2 p, float plat, float loin_m) {
	vec2 uv = (p - chemins_zone.xy) / chemins_zone.zw;
	float d = texture(chemins, uv).r * 4.0;
	if (d > CHEMIN_LOIN) {
		return Chemin(0.0, 0.0, 0.0, 0.0, vec2(0.0));
	}
	vec2 e = vec2(0.5, 0.0) / chemins_zone.zw;
	vec2 vers = vec2(textureLod(chemins, uv + e.xy, 0.0).r - textureLod(chemins, uv - e.xy, 0.0).r,
		textureLod(chemins, uv + e.yx, 0.0).r - textureLod(chemins, uv - e.yx, 0.0).r) * 4.0;
	float ecart = (d - CHEMIN_ORNIERE + (mottes(p * 0.8 + 5.0) - 0.5) * 0.16) / 0.17;
	float terre = 1.0 - smoothstep(0.72, 1.12, chemin_use(p, d));
	float creux = exp(-ecart * ecart) * smoothstep(0.2, 0.5, mottes(p * 0.23 + 9.0)) * terre
		* (1.0 - 0.8 * smoothstep(20.0, 60.0, loin_m));
	float eau = mottes(p * 0.45 + 21.0) * 0.8 + mottes(p * 1.9 + 3.0) * 0.12 + creux * 0.2;
	return Chemin(1.0 - smoothstep(2.4, CHEMIN_LOIN, d), terre, creux,
		smoothstep(0.75, 0.83, eau) * plat * terre, vers * ecart * creux * 0.4);
}

// La terre battue : plus brune que ses cailloux, tachée de boue, plus sombre et mouillée près de l'eau.
vec3 salir_le_chemin(vec3 col, vec2 p, Chemin c) {
	vec3 boue = mix(vec3(0.62, 0.53, 0.43), vec3(0.95, 0.88, 0.78), smoothstep(0.3, 0.7, mottes(p * 0.7 + 13.0) * 0.6 + mottes(p * 2.9) * 0.4));
	return mix(col, col * boue, c.terre) * (1.0 - 0.22 * c.orniere);
}

// Ce que l'eau d'une flaque renvoie du ciel : un peu d'en haut, beaucoup en rasant.
vec3 reflet_de_flaque(float rasant) {
	return flaque_ciel * mix(0.3, 1.0, rasant * rasant * rasant);
}
