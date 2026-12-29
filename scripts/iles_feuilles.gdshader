shader_type spatial;
// Les feuilles que le souffle du tremplin emporte (tremplin_decor.gd). La carte graphique les fait
// monter seule. Les quatre coins d'une feuille sont au même point. r des points : départ ; g :
// place autour du centre ; b : vitesse et rayon. UV2 : taille (m), teinte (rang dans « teintes »).
render_mode cull_disabled, diffuse_lambert_wrap, specular_disabled, shadows_disabled;
uniform vec3 teintes[4];
uniform float lueur = 0.0;
uniform float hauteur = 13.0;
varying vec3 couleur;
void vertex() {
	float age = fract(TIME * mix(0.24, 0.42, COLOR.b) + COLOR.r);
	float tour = COLOR.g * 6.283 + age * mix(3.0, 7.0, fract(COLOR.b * 5.3)) + TIME * 0.2;
	float rayon = mix(0.3, 1.25, fract(COLOR.b * 3.7)) * (0.7 + 1.5 * age);
	float a = TIME * mix(3.0, 8.0, COLOR.g) + COLOR.r * 40.0;
	vec3 u = vec3(cos(a), sin(a * 0.7) * 0.6, sin(a));
	vec3 v = normalize(cross(u, vec3(sin(a * 0.6), 1.0, cos(a * 0.9))));
	float taille = UV2.x * smoothstep(0.0, 0.06, age) * smoothstep(1.0, 0.8, age);
	VERTEX = vec3(cos(tour) * rayon, 0.15 + age * hauteur * mix(0.55, 1.0, COLOR.b), sin(tour) * rayon)
			+ (normalize(u) * (UV.x - 0.5) + v * (UV.y - 0.5) * 0.6) * taille;
	NORMAL = normalize(cross(u, v));
	couleur = teintes[int(UV2.y + 0.5)];
}
void fragment() {
	// une feuille, pas un carré
	vec2 p = UV * 2.0 - 1.0;
	if (abs(p.y) > 1.0 - p.x * p.x) { discard; }
	ALBEDO = couleur;
	EMISSION = couleur * lueur;
	ROUGHNESS = 1.0;
}
