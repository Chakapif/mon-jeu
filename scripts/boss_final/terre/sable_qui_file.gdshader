shader_type spatial;
render_mode cull_disabled, shadows_disabled;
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

float bruit(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hasard(i), hasard(i + vec2(1.0, 0.0)), f.x),
			mix(hasard(i + vec2(0.0, 1.0)), hasard(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	ici = VERTEX;
}

void fragment() {
	// Le long du cercle (tourne vers l'arrière), et en travers.
	float loin = atan(ici.x, ici.z) * rayon + TIME * allure;
	float travers = length(ici.xz) + ici.y;
	float n = bruit(vec2(loin / (grain * 4.0), travers / grain)) * 0.65
			+ bruit(vec2(loin / (grain * 1.3), travers / (grain * 0.4))) * 0.35;
	ALBEDO = teinte.rgb * mix(0.6, 1.15, n);
	ROUGHNESS = 1.0;
	ALPHA = clamp(opacite * mix(0.5, 1.3, n), 0.0, 1.0);
}
