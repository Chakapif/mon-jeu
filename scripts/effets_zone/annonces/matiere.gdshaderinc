// La matière d'un boss, dans le sol qui travaille. Deux couches, réglées par sa ligne dans
// effets_zone.json (« matieres ») : un dépôt posé sur le sol, et des filets de lumière.
// Chaque couche prend un de ces motifs ; un nouveau motif se range à la suite, ici et dans
// MOTIFS (effet_zone.gd).

const int RIEN = 0;
const int POUSSIERE = 1;
const int CROUTE = 2;
const int FENTES = 3;
const int GIVRE = 4;
const int VAGUES = 5;
const int RIDES = 6;
const int VENT = 7;
const int ARCS = 8;
const int ETOILES = 9;

uniform vec3 fond : source_color = vec3(0.02);  // le noir des fentes, et la suie
uniform int depot_motif = 0;
uniform vec3 depot : source_color = vec3(0.3);
uniform float depot_force = 0.0;
uniform int fil_motif = 0;
uniform vec3 fil : source_color = vec3(1.0);
uniform float fil_force = 0.0;

vec4 grain(vec2 p, float echelle, float pixel) {
	return textureLod(bruit, p * echelle, max(log2(pixel * echelle * 512.0), 0.0));
}

float aiguilles(vec2 p, float angle, float pixel) {
	vec2 q = vec2(cos(angle) * p.x + sin(angle) * p.y, cos(angle) * p.y - sin(angle) * p.x);
	return textureLod(bruit, q * vec2(0.18, 1.5) + angle, max(log2(pixel * 1.5 * 512.0), 0.0)).b;
}

// De 0 à 1. [pres] : 1 contre une fente ou le bord, 0 loin de tout.
float motif(int quel, vec2 p, float le_long, float dedans, float pres, float pixel) {
	if (quel == POUSSIERE) {
		return smoothstep(0.35, 0.75, grain(p, 0.24, pixel).r + 0.3 * (grain(p, 1.3, pixel).r - 0.5) + 0.25 * pres);
	}
	if (quel == CROUTE || quel == FENTES) {
		// Des plaques refroidies ; entre elles, ça couve encore.
		float cote = grain(p, 0.27, pixel).g + (grain(p, 0.9, pixel).r - 0.5) * 0.22;
		float couve = grain(p + vec2(0.0, TIME * 0.12), 0.12, pixel).r;
		return quel == CROUTE ? smoothstep(0.02, 0.2, cote) * (0.45 + 0.55 * grain(p, 1.1, pixel).r)
			: exp(-max(cote, 0.0) * 15.0) * smoothstep(0.35, 0.7, couve);
	}
	if (quel == GIVRE) {
		// Des aiguilles à 60 degrés, plus serrées contre les fentes.
		float n = max(aiguilles(p, 0.3, pixel), max(aiguilles(p, 1.347, pixel), aiguilles(p, 2.394, pixel)));
		return smoothstep(0.86 - 0.3 * pres, 1.0 - 0.18 * pres, n + 0.16 * grain(p, 0.3, pixel).r);
	}
	if (quel == VAGUES) {
		float n = min(grain(p + vec2(TIME * 0.22, 0.0), 0.16, pixel).b, grain(p - vec2(0.0, TIME * 0.27), 0.19, pixel).b);
		return smoothstep(0.62, 0.95, n);
	}
	if (quel == RIDES) {
		// Des rides de dune, qui rampent.
		float onde = dot(p, vec2(0.78, 0.62)) * 15.0 + grain(p, 0.1, pixel).r * 16.0 + TIME * 0.5;
		float net = 1.0 - smoothstep(0.06, 0.2, pixel);
		return (0.55 + 0.45 * sin(onde) * net) * (0.75 + 0.5 * grain(p, 2.2, pixel).r);
	}
	if (quel == VENT) {
		// Il tourne le long du contour ; un nombre entier de tours, donc sans couture.
		float u = le_long * max(floor(tour_m * 0.05 + 0.5), 1.0) / tour_m;
		float n = textureLod(bruit, vec2(u - TIME * 0.09, dedans * 0.34 + 0.05 * sin(u * 25.1)), 1.0).b;
		return smoothstep(0.6, 0.98, n);
	}
	if (quel == ARCS) {
		float n = grain(p, 0.3, pixel).r + (grain(p, 1.2, pixel).b - 0.5) * 0.12 - 0.5;
		float ici = 0.5 + 0.5 * sin(TIME * 2.6 + grain(p, 0.05, pixel).r * 40.0);
		return (1.0 - smoothstep(0.004, 0.012 + pixel * 0.7, abs(n))) * ici * ici * ici;
	}
	if (quel == ETOILES) {
		vec2 q = p * 6.0;
		vec2 h = fract(sin(vec2(dot(floor(q), vec2(127.1, 311.7)), dot(floor(q), vec2(269.5, 183.3)))) * 43758.5453);
		float r = length(fract(q) - 0.25 - 0.5 * h);
		float point = step(0.72, fract(h.x * 57.0)) * (1.0 - smoothstep(0.03, 0.08 + pixel * 6.0, r)) * (0.4 + 0.6 * h.y);
		return point + 0.12 * pow(grain(p + vec2(TIME * 0.05, 0.0), 0.11, pixel).b, 4.0);
	}
	return 0.0;
}
