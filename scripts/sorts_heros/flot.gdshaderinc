// Le flot de flèches qui part de l'arc (flot_de_fleches.gd). Partagé par les flèches et par leur trait.
//   Repère : l'origine est l'arc, +Y vers ce qu'elle touchera, +X à droite, +Z en haut
//   INSTANCE_CUSTOM : x : instant du départ ; y : tirage ; z : mètres jusqu'à ce qu'elle touche ;
//   w : de quel côté elle s'écarte, en radians
// Droite, elle serait cachée par le dos du héros : elle part un peu de côté et revient sur son but.
uniform float age = 0.0;
uniform float vitesse = 55.0;  // m/s
uniform float ecarte = 0.12;   // au plus loin de la droite, en part du trajet
uniform float ecarte_max_m = 1.7;

// Mètres parcourus, [param t] secondes après le départ : elle s'arrête où elle touche.
float parcouru(float t, float loin) {
	return clamp(t * vitesse, 0.0, loin);
}

float ampleur(vec4 tirages) {
	return min(ecarte * tirages.z, ecarte_max_m) * mix(0.45, 1.0, tirages.y);
}

// Sa place après [param d] mètres.
vec3 place(float d, vec4 tirages) {
	float s = d / max(tirages.z, 0.01);
	float cote = 4.0 * s * (1.0 - s) * (1.0 - 0.35 * s) * ampleur(tirages);
	return vec3(cos(tirages.w) * cote, d, sin(tirages.w) * cote);
}
