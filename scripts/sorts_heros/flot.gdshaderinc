// Le flot de flèches qui part de l'arc (flot_de_fleches.gd). Partagé par les flèches et par leur trait.
//   Repère : l'origine est l'arc, +Y le sens du vol
//   INSTANCE_CUSTOM : x : instant du départ ; y : tirage ; z : mètres jusqu'à ce qu'elle touche
uniform float age = 0.0;
uniform float vitesse = 55.0;  // m/s

// Mètres parcourus, [param t] secondes après le départ : elle s'arrête où elle touche.
float parcouru(float t, float loin) {
	return clamp(t * vitesse, 0.0, loin);
}
