shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
// Le sable et la tempête qui filent autour du Ver : c'est ce qui donne la vitesse.
// Le Ver, lui, reste en place sous nos pieds (voir phase_dos.gd).

uniform vec4 teinte : source_color = vec4(0.72, 0.54, 0.29, 1.0);
uniform float allure = 14.0;  // mètres par seconde, vers l'arrière
uniform float rayon = 42.0;
uniform float grain = 3.0;    // taille des traînées, en mètres
uniform float opacite = 1.0;
varying vec3 ici;

float hasard(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

// Il se répète tous les « tour » pas : aucune coupure là où le cercle se referme.
float bruit(vec2 p, float tour) {
	vec2 i = vec2(mod(floor(p.x), tour), floor(p.y));
	float suivant = mod(i.x + 1.0, tour);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hasard(i), hasard(vec2(suivant, i.y)), f.x),
			mix(hasard(vec2(i.x, i.y + 1.0)), hasard(vec2(suivant, i.y + 1.0)), f.x), f.y);
}

void vertex() {
	ici = VERTEX;
}

void fragment() {
	// Le long du cercle (tourne vers l'arrière), et en travers.
	float part = atan(ici.x, ici.z) / TAU + TIME * allure / (TAU * rayon);
	float travers = length(ici.xz) + ici.y;
	float gros = round(TAU * rayon / (grain * 4.0));
	float fins = round(TAU * rayon / (grain * 1.3));
	float n = bruit(vec2(part * gros, travers / grain), gros) * 0.65
			+ bruit(vec2(part * fins, travers / (grain * 0.4)), fins) * 0.35;
	// Sa propre lumière, la même tout autour : le soleil faisait une couture d'un côté.
	ALBEDO = teinte.rgb * mix(0.65, 1.45, n);
	ALPHA = clamp(opacite * mix(0.5, 1.3, n), 0.0, 1.0);
}
