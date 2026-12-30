// Ce que partagent les trois dessins du marqueur : où est la couronne, et la hauteur du
// sol sous elle. Tout est vu des pieds de l'ennemi.

uniform float hauteurs[16];      // du sol sous la couronne
uniform float rayon = 0.68;
uniform float taille = 1.0;      // plus que 1 sous un géant
uniform float ne = 1.0;          // de 0, sous terre, à 1
uniform float parcouru = 0.0;    // mètres depuis le début
uniform float bouge = 0.0;       // de 0, immobile, à 1
uniform float tourne = 0.0;      // tours par seconde
uniform float en_l_air = 0.0;    // 1 : au-dessus de sa tête, plus rien ne touche le sol
const float VIDE = -500.0;       // plus bas : pas de sol à cet endroit

float sol_a(float place) {
	float ici = fract(place) * 16.0;
	int i = int(ici) % 16;
	float ici_bas = hauteurs[i];
	float voisin = hauteurs[(i + 1) % 16];
	return min(ici_bas, voisin) < VIDE ? VIDE * 2.0 : mix(ici_bas, voisin, fract(ici));
}
