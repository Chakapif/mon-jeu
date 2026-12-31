// sol.gdshader — Le sol gris du grand monde (scenes/grand_monde/grand_monde.tscn), posé par sol.gd
// Un gris uni, une bande plus sombre au bord, et un quadrillage éteint au départ que
// grand_monde.gd allume (« quadrillage »). Tout se calcule en mètres du monde : une ligne
// tous les « pas » mètres, nette de près, fondue au loin pour ne pas scintiller.
shader_type spatial;
render_mode cull_back, specular_disabled;

uniform vec3 couleur : source_color = vec3(0.46, 0.47, 0.48);
uniform vec3 couleur_ligne : source_color = vec3(0.34, 0.35, 0.36);
uniform vec3 couleur_bord : source_color = vec3(0.22, 0.22, 0.24);
uniform bool quadrillage = false;
uniform float pas = 100.0;
uniform float largeur = 0.3;
uniform float demi_cote = 4096.0;
uniform float bande_bord = 4.0;

varying vec3 lieu;

void vertex() {
	lieu = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 c = couleur;
	if (quadrillage) {
		vec2 d = abs(fract(lieu.xz / pas + 0.5) - 0.5) * pas;  // mètres jusqu'à la ligne la plus proche
		vec2 flou = max(fwidth(lieu.xz), vec2(0.0001));
		vec2 l = 1.0 - smoothstep(vec2(largeur * 0.5), vec2(largeur * 0.5) + flou * 1.5, d);
		// Au loin, une ligne fait moins qu'un pixel : elle s'efface au lieu de scintiller.
		float loin = clamp(1.0 - max(flou.x, flou.y) / (pas * 0.08), 0.0, 1.0);
		c = mix(c, couleur_ligne, max(l.x, l.y) * loin);
	}
	if (demi_cote - max(abs(lieu.x), abs(lieu.z)) < bande_bord) {
		c = couleur_bord;
	}
	ALBEDO = c;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
