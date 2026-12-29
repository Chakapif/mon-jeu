shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
// Sol de la lande (sol_lande.gd). Deux sols se partagent la plaine, la terre et la roche prennent les
// pentes, le chemin vient du masque. Chaque limite suit le grain des images (mélange par hauteur).
// Il couvre la moitié de l'écran : cinq lectures d'image par pixel, pas plus, hors pentes et chemins.
uniform sampler2D sol_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D sol_b : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D terre : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D roche : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D relief_a : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D relief_r : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D masque : filter_linear, repeat_disable;
uniform sampler2D variation : filter_linear_mipmap, repeat_enable; // larges taches : r moyennes, g grandes
uniform vec4 tailles = vec4(3.2, 4.2, 3.0, 5.0); // a, b, terre/chemin, roche (m)
uniform vec4 reglage_a = vec4(1.0);  // teinte, saturation
uniform vec4 reglage_b = vec4(1.0);
uniform vec4 reglage_t = vec4(1.0);
uniform vec4 reglage_c = vec4(1.0);  // chemin : la même image que la terre, plus claire
uniform vec4 reglage_r = vec4(1.0);
uniform float part_b = 0.5;
uniform float relief = 0.9;
uniform vec3 herbe_loin = vec3(0.17, 0.13, 0.08); // couleur moyenne de l'herbe
uniform float herbe_fin = 28.0; // là où s'arrête le tapis d'herbe (m)
uniform float lueur = 0.0;     // part de la couleur gardée à l'ombre
varying vec3 monde;
varying vec3 nm;
void vertex() { monde = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; nm = MODEL_NORMAL_MATRIX * NORMAL; }
vec3 regler(vec3 c, vec4 r) { float g = dot(c, vec3(0.3, 0.59, 0.11)); return max(mix(vec3(g), c, r.w), 0.0) * r.rgb; }
void fragment() {
	vec2 p = monde.xz;
	vec3 n = normalize(nm);
	vec4 m = texture(masque, (p + 250.0) / 500.0);
	vec3 c = COLOR.rgb; float s = max(c.r + c.g + c.b, 0.001);
	float vert = (c.g - c.r) / s, brun = (c.r - c.b) / s;
	mat2 tourne = mat2(vec2(0.82, 0.57), vec2(-0.57, 0.82));
	vec3 ia = texture(sol_a, p / tailles.x).rgb;
	vec3 ib = texture(sol_b, tourne * p / tailles.y).rgb;
	float ha = dot(ia, vec3(0.5)), hb = dot(ib, vec3(0.5));
	// Une seule petite image casse la répétition de près comme de loin.
	vec2 taches = texture(variation, p / 128.0).rg;
	float large = taches.r, large2 = taches.g;
	// herbe / feuilles
	float w = smoothstep(-0.18, 0.18, m.a - (1.0 - part_b) + (large - 0.5) * 0.35 + (hb - ha) * 0.4);
	vec3 col = mix(regler(ia, reglage_a), regler(ib, reglage_b), w);
	col *= mix(0.62, 1.38, large * 0.5 + large2 * 0.5);
	vec3 rel = (texture(relief_a, p / tailles.x).xyz * 2.0 - 1.0) * (1.0 - w * 0.6);
	// terre : pentes, bords usés, rives
	float pente = 1.0 - n.y;
	float t = clamp(1.0 - smoothstep(0.02, 0.16, vert) + m.b * 0.75, 0.0, 1.0);
	float roc = smoothstep(0.10, 0.24, pente) * 0.9 + (1.0 - smoothstep(0.05, 0.16, brun)) * (1.0 - smoothstep(0.02, 0.12, vert));
	vec3 it = vec3(0.0);
	float besoin_t = max(t, m.r);
	if (besoin_t > 0.02) {
		it = texture(terre, p / tailles.z).rgb;
		float ht = dot(it, vec3(0.5));
		float kt = smoothstep(0.32, 0.68, t + (ht - ha) * 0.8);
		float sable = smoothstep(0.75, 0.95, s) * smoothstep(0.02, 0.1, brun) * step(monde.y, 0.4);
		col = mix(col, regler(it, reglage_t) * mix(0.75, 1.3, large) * mix(1.0, 1.7, sable), kt);
		float kc = smoothstep(0.30, 0.62, m.r + (ht - ha) * 0.55);
		// deux ornières plus sombres, le milieu plus clair
		col = mix(col, regler(it, reglage_c) * mix(0.78, 1.18, large2), kc);
		rel *= 1.0 - max(kt, kc) * 0.5;
	}
	if (roc > 0.05) {
		vec2 pr = p / tailles.w;
		vec3 ir = texture(roche, pr).rgb;
		float kr = smoothstep(0.35, 0.65, roc + (dot(ir, vec3(0.5)) - 0.5) * 0.5) * (1.0 - m.r);
		col = mix(col, regler(ir, reglage_r) * mix(0.7, 1.25, large), kr);
		rel = mix(rel, (texture(relief_r, pr).xyz * 2.0 - 1.0) * 1.3, kr);
	}
	// au-delà du tapis d'herbe, le sol prend la couleur de l'herbe : la plaine ne change pas de teinte
	float au_loin = smoothstep(herbe_fin * 0.45, herbe_fin, length(VERTEX)) * m.g * (1.0 - m.r);
	col = mix(col, herbe_loin * mix(0.7, 1.3, large * 0.5 + large2 * 0.5), au_loin * 0.8);
	ALBEDO = col;
	EMISSION = col * lueur;
	ROUGHNESS = 1.0;
	vec3 nn = normalize(n + vec3(rel.x, 0.0, -rel.y) * relief);
	NORMAL = normalize((VIEW_MATRIX * vec4(nn, 0.0)).xyz);
}
