// Le trajet d'un grain (fumée, feu, étincelle, pierre), calculé par la carte graphique : des
// centaines en un seul dessin, sans rien déplacer en GDScript. Rempli par nuees.gd :
//   place : son départ ; colonne x : vitesse (m/s) ; y : naissance (s), durée (s), taille (m)
//   z : chute (m/s²), frein, tour (rad/s) ; INSTANCE_CUSTOM : tirage, gonfle, retard d'image, étire

uniform float temps = 0.0;
uniform float boucle_s = 0.0;  // au-dessus de 0 : chaque grain renaît, tant que dure l'annonce
uniform float force = 1.0;     // part des grains présents
uniform vec3 but = vec3(0.0);
uniform float aspire = 0.0;    // 1 : ils vont vers « but » au lieu de voler

const vec3 FEU_ORANGE = vec3(1.0, 0.36, 0.09);

// Secondes depuis sa naissance ; négatif : absent.
float vecu(float naissance, float duree, float tirage) {
	float t = temps - naissance;
	if (boucle_s > 0.0 && t > 0.0) {
		t = mod(t, max(boucle_s, duree));
	}
	return t > duree || fract(tirage * 17.31) > force ? -1.0 : t;
}

vec3 voler(vec3 depart, vec3 vitesse, vec3 z, float t, float duree) {
	float u = z.y > 0.01 ? (1.0 - exp(-z.y * t)) / z.y : t;
	vec3 libre = depart + vitesse * u - vec3(0.0, 0.5 * z.x * t * t, 0.0);
	float k = clamp(t / duree, 0.0, 1.0);
	vec3 attire = mix(depart + vitesse * u * (1.0 - k), but, k * k * (3.0 - 2.0 * k) * k);
	return mix(libre, attire, aspire);
}
