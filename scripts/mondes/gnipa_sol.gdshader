shader_type spatial;
// Le sol de Gnipa : les réglages de sol_monde.gdshader portent ici le même nom, et
// terrain_monde.gd les remplit. La base est la glace vive, la matière spéciale la neige,
// la roche prend les pentes. Ce que ce fichier ajoute : une glace épaisse qui reflète le
// ciel, des veines dans les parois, le bleu des creux.
// Les images du monde sont lues par sommet, et non par point : une par mètre suffit, et
// la carte graphique visée est ancienne.
uniform sampler2D masque : filter_linear, repeat_disable, hint_default_black;
uniform sampler2D creux : filter_linear, repeat_disable, hint_default_black;
uniform vec2 coin;
uniform float largeur = 320.0;
uniform sampler2D speciale : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D speciale_relief : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D roche : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D roche_relief : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D base : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D base_relief : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D bruit : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform vec3 neige_teinte : source_color = vec3(0.74, 0.82, 0.94);
uniform vec3 roche_teinte : source_color = vec3(0.55, 0.60, 0.68);
uniform vec3 glace_fond : source_color = vec3(0.10, 0.17, 0.20);     // l'eau noire dessous
uniform vec3 glace_teinte : source_color = vec3(0.56, 0.63, 0.66);   // les fêlures
uniform float speciale_taille = 3.5;
uniform float roche_taille = 6.0;
uniform float base_taille = 6.0;
varying vec3 p;
varying vec3 n_monde;
varying vec3 sol;  // roche, glace, creux

void vertex() {
	p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	n_monde = NORMAL;
	vec2 ici = ((VERTEX.xz - coin) + 0.5) / (largeur + 1.0);  // au milieu du pixel
	vec4 m = textureLod(masque, ici, 0.0);
	sol = vec3(m.g, clamp(1.0 - m.r - m.g - m.b - m.a, 0.0, 1.0), textureLod(creux, ici, 0.0).r);
}

void fragment() {
	vec3 n = normalize(n_monde);
	float b = texture(bruit, p.xz / 19.0).r * 0.6 + texture(bruit, p.xz / 4.3).r * 0.4;
	float r = smoothstep(0.30, 0.62, sol.r + (b - 0.5) * 0.9 + (0.72 - n.y) * 1.4);
	float g = smoothstep(0.38, 0.62, sol.g + (b - 0.5) * 0.45);
	vec3 couleur = texture(speciale, p.xz / speciale_taille).rgb * neige_teinte * (0.84 + 0.32 * b);
	vec3 rn = texture(speciale_relief, p.xz / speciale_taille).rgb * 2.0 - 1.0;
	vec3 releve = vec3(rn.x, 0.0, rn.y) * 0.8;
	float rugueux = 0.86;
	float eclat = 0.25;
	if (r > 0.01) {
		vec2 t = vec2(abs(n.x), abs(n.z)); t = pow(t, vec2(3.0)); t /= (t.x + t.y + 0.001);
		vec3 c = texture(roche, p.zy / roche_taille).rgb * t.x + texture(roche, p.xy / roche_taille).rgb * t.y;
		vec3 a = (texture(roche_relief, p.zy / roche_taille).rgb * 2.0 - 1.0) * t.x;
		vec3 d = (texture(roche_relief, p.xy / roche_taille).rgb * 2.0 - 1.0) * t.y;
		// De grandes veines couchées : sans elles, une paroi haute paraît lisse.
		float veines = texture(bruit, vec2(p.x + p.z, p.y * 2.6) / 37.0).r;
		couleur = mix(couleur, c * roche_teinte * (0.45 + 1.1 * veines), r);
		releve = mix(releve, vec3(d.x, a.y + d.y, a.x) * 1.8, r);
	}
	if (g > 0.01) {
		// Deux couches à deux profondeurs : la glace paraît épaisse.
		vec3 vue = (INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz;
		vec2 dessous = vue.xz / max(vue.y, 0.25) * 0.55;
		vec3 c = texture(base, p.xz / base_taille).rgb;
		float fond = texture(base, (p.xz - dessous) / (base_taille * 1.7) + 0.37).r;
		// L'eau noire dessous, les seules fêlures claires, et de la poudreuse par plaques.
		float clair = smoothstep(0.50, 1.0, c.r) * 0.55 + smoothstep(0.55, 1.0, fond) * 0.10;
		float poudre = smoothstep(0.52, 0.74, b) * 0.7;
		vec3 k = mix(mix(glace_fond, glace_teinte, clair), couleur, poudre);
		vec3 gn = texture(base_relief, p.xz / base_taille).rgb * 2.0 - 1.0;
		couleur = mix(couleur, k, g);
		releve = mix(releve, vec3(gn.x, 0.0, gn.y) * 0.35, g);
		rugueux = mix(rugueux, mix(0.30, 0.8, poudre), g);
		eclat = mix(eclat, 0.4, g);
	}
	// La lumière bleuit dans les creux.
	couleur *= mix(vec3(1.0), vec3(0.30, 0.42, 0.62), sol.b * 0.85);
	ALBEDO = couleur;
	NORMAL = normalize((VIEW_MATRIX * vec4(n + releve, 0.0)).xyz);
	ROUGHNESS = rugueux;
	SPECULAR = eclat;
}
