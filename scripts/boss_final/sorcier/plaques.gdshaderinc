// Comment un morceau de l'armure s'envole. CUSTOM0 : son milieu, puis son tirage ; CUSTOM1 :
// par où il part, puis l'esprit qui l'arrache.
uniform float depuis[5];       // secondes depuis que chaque esprit est sorti ; moins de 0 : pas encore
uniform float vol_m = 1.0;     // jusqu'où, à la taille du modèle

mat3 tourner(vec3 axe, float a) {
	float c = cos(a);
	float s = sin(a);
	vec3 t = axe * (1.0 - c);
	return mat3(vec3(t.x * axe.x + c, t.x * axe.y + s * axe.z, t.x * axe.z - s * axe.y),
			vec3(t.y * axe.x - s * axe.z, t.y * axe.y + c, t.y * axe.z + s * axe.x),
			vec3(t.z * axe.x + s * axe.y, t.z * axe.y - s * axe.x, t.z * axe.z + c));
}

void envoler(inout vec3 sommet, inout vec3 normale, inout vec3 tangente, vec4 milieu, vec4 sort, out float loin) {
	float h = milieu.w;
	float t = max(depuis[int(sort.w + 0.5)], 0.0);
	// Arraché d'un coup, puis il ralentit et reste pendu dans le vide.
	loin = 1.0 - exp(-t * mix(2.6, 4.2, fract(h * 7.3)));
	vec3 ici = milieu.xyz + sort.xyz * vol_m * mix(0.45, 1.35, h) * loin;
	ici.y += 0.05 * sin(TIME * 0.8 + h * 40.0) * loin;
	vec3 axe = normalize(vec3(sin(h * 61.0), cos(h * 37.0), sin(h * 23.0 + 1.0)) + 0.001);
	mat3 tour = tourner(axe, loin * mix(1.5, 5.0, fract(h * 3.7)) + t * 0.35);
	// Puis la sphère le prend, chacun à son tour.
	float pris = smoothstep(0.0, 1.0, (avale - fract(h * 11.1) * 0.6) / 0.4);
	ici = vers_le_foyer(ici, pris);
	float taille = 1.0 - smoothstep(0.75, 1.0, pris);
	sommet = ici + tour * (sommet - milieu.xyz) * taille;
	normale = tour * normale;
	tangente = tour * tangente;
}
