// La charge en vol, vue de partout : le couloir que le dragon va traverser, en éclats qui filent sur
// son bord (rayon exact, ou 30 cm plus loin, jamais en dedans). Des traits de braise vont de lui vers le
// bout ; tous les quelques mètres, des dents de roche se tournent vers le milieu. Quand il passe,
// tout est soufflé dehors. Opaque : la carte graphique ne peint rien deux fois.
// INSTANCE_CUSTOM : place autour, place le long, tirage, 1 pour une dent. +Z du nœud : où il va.
shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled, fog_disabled;

uniform float longueur = 30.0;
uniform float rayon = 3.0;
uniform float vitesse = 28.0;   // la sienne, en m/s
uniform float file = 14.0;      // celle des traits
uniform float temps = 0.0;
uniform float part = 0.0;       // l'annonce, de 0 à 1
uniform float passe = -1.0;     // mètres qu'il a parcourus ; négatif : pas parti
uniform float reste = 1.0;      // de 1 à 0 quand tout s'arrête
uniform vec3 lisere : source_color = vec3(0.85, 0.34, 0.11);
uniform vec3 vif : source_color = vec3(1.0, 0.54, 0.24);
uniform vec3 roche : source_color = vec3(0.2, 0.19, 0.17);
uniform vec3 feu : source_color = vec3(0.58, 0.84, 0.71);  // le sien, dans son sillage

const float SOUFFLE_S = 0.7;    // un éclat soufflé disparaît en ce temps
const float ARRIVE = 0.6;       // part de l'annonce où le couloir est entier

varying float pointe;
varying float clarte;
varying float souffle;
varying float dent;

void vertex() {
	dent = INSTANCE_CUSTOM.w;
	float h = INSTANCE_CUSTOM.z;
	float a = INSTANCE_CUSTOM.x * TAU;
	float s = INSTANCE_CUSTOM.y * longueur;
	if (dent < 0.5) {
		s = mod(s + temps * file, longueur);
		a += s * 0.09;
	}
	float grand = smoothstep(0.0, 2.0, min(part / ARRIVE, 1.0) * (longueur + 2.0) - s) * reste;
	if (dent < 0.5) {
		grand *= smoothstep(0.0, 1.5, s) * smoothstep(0.0, 1.5, longueur - s);
	}
	souffle = passe < 0.0 ? 0.0 : clamp((passe - s) / (vitesse * SOUFFLE_S), 0.0, 1.0);
	vec3 dehors = vec3(cos(a), sin(a), 0.0);
	vec3 autour = vec3(-sin(a), cos(a), 0.0);
	float long_m = mix(1.0 + 0.8 * h, 0.75 + 0.45 * h, dent) * mix(0.75, 1.2, part);
	float large_m = mix(0.09 + 0.05 * h, 0.24 + 0.08 * h, dent);
	vec3 axe = normalize(mix(vec3(0.0, 0.0, 1.0) + autour * 0.27, vec3(0.0, 0.0, 0.35) - dehors, dent));
	// La pointe d'une dent touche le bord, le reste est dehors.
	float r = rayon + 0.12 + 0.18 * h + dent * long_m * 0.5;
	r += souffle * (2.0 - souffle) * 3.0;
	vec3 ici = dehors * r + vec3(0.0, -2.5 * souffle * souffle, s);
	float loin = length((MODELVIEW_MATRIX * vec4(ici, 1.0)).xyz);
	large_m *= max(1.0, loin / 16.0);  // de loin, encore un trait
	grand *= (1.0 - souffle) * smoothstep(0.8, 2.2, loin);
	vec3 cote = normalize(cross(dehors + autour * 0.01, axe + vec3(0.0, 0.0, 0.01)));
	vec3 haut = cross(axe, cote);
	mat3 tour = mat3(cote, haut, axe);
	pointe = VERTEX.z + 0.5;
	clarte = 0.62 + 0.38 * dot(normalize(tour * NORMAL), vec3(0.3, 0.9, -0.3));
	VERTEX = ici + tour * (VERTEX * vec3(large_m, large_m, long_m)) * grand;
	NORMAL = tour * NORMAL;
}

void fragment() {
	// De plus en plus vif, et par à-coups sur la fin.
	float presse = 0.75 + 0.45 * part + 0.25 * part * part * sin(temps * 22.0);
	vec3 trait = mix(lisere, vif, smoothstep(0.2, 0.9, pointe)) * presse;
	vec3 pierre = mix(roche, trait * 1.1, smoothstep(0.62, 0.95, pointe));
	vec3 couleur = mix(trait, pierre, dent);
	ALBEDO = mix(couleur, feu, smoothstep(0.0, 0.25, souffle) * 0.8) * clarte;
}
