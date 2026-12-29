// Ce que partagent les remous du Kraken (remous.gd) : où va une bulle ou un paquet d'écume.
uniform float part = 0.0;     // de 0 au début de l'annonce à 1 au coup
uniform float cours = 0.0;    // de combien l'eau a déjà tourné
uniform float age = -1.0;     // secondes depuis le coup ; négatif : pas encore
uniform float reste = 1.0;    // il se défait sans avoir frappé
uniform float rayon = 5.0;
uniform int geste = 1;        // 0 : rien à faire ; 1 : esquiver ; 2 : parer
uniform vec3 couleur : source_color = vec3(0.85, 0.34, 0.11);

vec3 tourner(vec3 v, float angle) {
	float c = cos(angle);
	float s = sin(angle);
	return vec3(v.x * c + v.z * s, v.y, v.z * c - v.x * s);
}

// [u] : de 0 à 1, où elle en est de son trajet. Rend sa place autour du milieu, en mètres.
vec3 trajet(vec3 sens, vec4 h, out float u) {
	if (age >= 0.0) {
		// Le choc la chasse, l'eau la freine, puis elle monte.
		u = clamp(age / mix(0.6, 1.6, h.x), 0.0, 1.0);
		float chasse = rayon * mix(0.35, 1.25, h.y) * (1.0 - exp(-age * mix(5.0, 9.0, h.z)));
		return sens * chasse + vec3(0.0, age * age * 1.6 * h.x, 0.0);
	}
	u = fract(h.w * 7.13 + cours * mix(0.6, 1.1, h.x));
	if (geste == 2) {
		// Elle glisse sur la sphère qui se referme.
		return tourner(sens, cours * mix(1.5, 3.0, h.y)) * rayon * mix(0.93, 1.04, h.z);
	}
	// Aspirée du bord vers le milieu, en tournant de plus en plus vite.
	return tourner(sens, u * u * 3.4 + cours * 0.6) * rayon * mix(1.0, 0.12, u * u);
}
