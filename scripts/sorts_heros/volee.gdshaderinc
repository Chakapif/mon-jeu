// Une volée de flèches (effets_sorts_heros.gd, pleuvoir) : où en est chacune. Partagé par les
// flèches et par le trait d'air qu'elles laissent.
//   Repère : +Y vers la pointe ; posée là où elle se plantera, ou là d'où elle part.
//   INSTANCE_CUSTOM : x : instant où elle se plante, ou part ; y : tirage ; z : 1 si elle monte
uniform float age = 0.0;
uniform float vitesse = 42.0;  // m/s
uniform float vol_s = 0.35;    // le temps qu'on la voit voler

// De combien l'avancer le long de sa pointe, en mètres. [param t] : secondes depuis cet instant.
float avance(float t, float monte) {
	return monte > 0.5 ? t * vitesse : min(t, 0.0) * vitesse;
}

float en_vol(float t, float monte) {
	return monte > 0.5 ? step(0.0, t) * step(t, vol_s) : step(-vol_s, t) * step(t, 0.0);
}
