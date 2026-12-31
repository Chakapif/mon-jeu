shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
// Sol de la lande (sol_lande.gd). Deux sols se partagent la plaine, la terre et la roche prennent les
// pentes, le chemin vient du masque. Chaque limite suit le grain des images (mélange par hauteur).
// Il couvre la moitié de l'écran : une matière absente d'un point n'y est pas lue. Une pente toute en
// roche ne lit ni herbe ni terre.
#include "res://scripts/monde/chemins.gdshaderinc"
#include "res://scripts/monde/brume.gdshaderinc"
uniform sampler2D sol_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D sol_b : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D terre : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D roche : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D relief_a : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D relief_r : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D masque : filter_linear, repeat_disable;
uniform vec4 zone = vec4(-250.0, -250.0, 500.0, 500.0); // ce que couvre le masque : x, z, largeur, longueur (m)
// Une carte décrite par des données (scripts/monde) a une autre image à la place du masque :
// r terre et chemins, v roche, b bois et fourrés, a neige ou cendre.
uniform bool monde_de_donnees = false;
uniform sampler2D teintes : filter_linear, repeat_disable; // la couleur de chaque région, 0,5 = neutre
uniform float force_teintes = 0.0;
uniform sampler2D speciale : source_color, filter_linear_mipmap_anisotropic, repeat_enable; // sa neige ou sa cendre
uniform float speciale_taille = 4.0;
uniform vec4 speciale_teinte = vec4(1.0);
uniform sampler2D variation : filter_linear_mipmap_anisotropic, repeat_enable; // larges taches : r moyennes, g grandes
uniform vec4 tailles = vec4(3.2, 4.2, 3.0, 5.0); // a, b, terre/chemin, roche (m)
uniform vec4 reglage_a = vec4(1.0);  // teinte, saturation
uniform vec4 reglage_b = vec4(1.0);
uniform vec4 reglage_t = vec4(1.0);
uniform vec4 reglage_c = vec4(1.0);  // chemin : la même image que la terre, plus claire
uniform vec4 reglage_r = vec4(1.0);
uniform float part_b = 0.5;
uniform float relief = 0.9;
uniform vec3 herbe_loin = vec3(0.17, 0.13, 0.08); // couleur moyenne de l'herbe
uniform vec3 paille = vec3(1.0);    // les mêmes que l'herbe (sol_lande.gd les recopie)
uniform vec3 vert_gris = vec3(1.0);
// Deux allègements, sans changer l'aspect (sol_lande.json, « sol ») : « une_lecture », la terre et les
// touffes au loin lues une fois au lieu de deux au bord des plaques ; « simple_m », au-delà, les deux
// images de l'herbe rase lues à leur couleur moyenne, sans relief (là, la couleur de l'herbe en couvre
// déjà 85 %). Faux et 0 : comme avant (outils/rendu/photo_sol.gd compare les deux).
uniform bool une_lecture = true;
uniform float simple_m = 0.0;
uniform float herbe_fin = 28.0; // là où s'arrête le tapis d'herbe (m)
uniform float niveau_eau = -1000.0; // l'eau mouille le sol jusqu'à « berge » mètres au-dessus
uniform float berge = 0.38;
uniform float lueur = 0.0;     // part de la couleur gardée à l'ombre
uniform float plaques = 8.0;   // plus c'est grand, plus les plaques où chaque image est décalée sont petites
uniform float contraste_r = 0.0; // creuse les ombres de la roche
uniform vec3 neige_teinte = vec3(0.5, 0.53, 0.6);
uniform vec2 neige_pente = vec2(0.80, 0.98); // aucune sur une pente plus raide que la première, partout au-delà de la seconde (1 : à plat)
uniform vec2 neige_haut = vec2(100000.0, 100001.0); // hauteurs (m) entre lesquelles elle apparaît ; hors d'atteinte = aucune
varying vec3 monde;
varying vec3 nm;
void vertex() { monde = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; nm = MODEL_NORMAL_MATRIX * NORMAL; }
vec3 regler(vec3 c, vec4 r) { float g = dot(c, vec3(0.3, 0.59, 0.11)); return max(mix(vec3(g), c, r.w), 0.0) * r.rgb; }
// La même image, tournée et décalée autrement dans chaque plaque : aucun carreau ne revient en rangées, et
// rien ne s'étire. À la limite de deux plaques, les deux lectures se fondent en suivant le grain : pour
// l'herbe et la roche, une carte graphique ancienne paie les deux partout (2,3 ms par image, mesuré le 30/12).
vec3 lire(sampler2D image, vec2 uv, vec2 dx, vec2 dy, mat2 t1, mat2 t2, vec4 decale, float bord) {
	vec3 x = textureGrad(image, t1 * uv + decale.xy, t1 * dx, t1 * dy).rgb;
	if (bord < 0.01) { return x; }
	vec3 y = textureGrad(image, t2 * uv + decale.zw, t2 * dx, t2 * dy).rgb;
	return mix(x, y, smoothstep(0.25, 0.75, bord + dot(y - x, vec3(0.6)) * 4.0 * bord * (1.0 - bord)));
}
// La terre et les touffes au loin : une seule lecture. À la limite, chaque point prend l'une ou l'autre
// plaque, au grain. L'herbe garde son fondu : sans lui, de près, un bord net courait entre deux plaques.
vec3 une(sampler2D image, vec2 uv, vec2 dx, vec2 dy, mat2 t, vec2 decale) {
	return textureGrad(image, t * uv + decale, t * dx, t * dy).rgb;
}
// Les bosses de la plaque la plus présente, remises droites.
vec3 bosses(sampler2D image, vec2 uv, vec2 dx, vec2 dy, mat2 t, vec2 decale) {
	vec3 r = textureGrad(image, t * uv + decale, t * dx, t * dy).xyz * 2.0 - 1.0;
	vec2 b = vec2(r.x, -r.y) * t;
	return vec3(b.x, -b.y, r.z);
}
void fragment() {
	vec2 p = monde.xz;
	vec3 n = normalize(nm);
	vec4 m = texture(masque, (p - zone.xy) / zone.zw);
	vec3 c = COLOR.rgb; float s = max(c.r + c.g + c.b, 0.001);
	float vert = (c.g - c.r) / s, brun = (c.r - c.b) / s;
	float roche_dite = 0.0, neige = 0.0, voile = 0.0;
	Chemin chemin = Chemin(0.0, 0.0, 0.0, 0.0, vec2(0.0));
	if (monde_de_donnees) { // pas de couleur dans son maillage : tout vient de l'image
		chemin = lire_le_chemin(p, smoothstep(0.95, 0.99, n.y), length(VERTEX));
		voile = lire_la_brume(monde, length(VERTEX));
		m.r = max(m.r * (1.0 - chemin.ici), chemin.terre);
		roche_dite = m.g * (1.0 - chemin.terre);
		neige = m.a;
		m = vec4(m.r, (1.0 - m.r) * (1.0 - m.g) * (1.0 - m.a), 0.0, 1.0 - m.b);
		vert = 0.3;
		brun = 0.2;
		s = 0.5;
	}
	vec3 region = vec3(1.0), axe_u = vec3(1.0, 0.0, 0.0), axe_v = vec3(0.0, 0.0, -1.0); // sens des bosses
	mat2 tourne = mat2(vec2(0.82, 0.57), vec2(-0.57, 0.82));
	// Une seule petite image casse la répétition de près comme de loin : elle éclaircit, assombrit, et
	// découpe le sol en plaques.
	vec2 taches = texture(variation, p / 128.0).rg;
	float large = taches.r, large2 = taches.g;
	float plaque = large2 * plaques + large * 2.0;
	float ici = floor(plaque), bord = smoothstep(0.7, 1.0, plaque - ici);
	vec4 decale = fract(sin(vec4(ici, ici + 7.3, ici + 1.0, ici + 8.3) * vec4(12.99, 78.23, 12.99, 78.23)) * 437.58);
	vec2 co = cos(decale.xz * 6.283), si = sin(decale.xz * 6.283);
	mat2 t1 = mat2(vec2(co.x, si.x), vec2(-si.x, co.x)), t2 = mat2(vec2(co.y, si.y), vec2(-si.y, co.y));
	mat2 tr = bord > 0.5 ? t2 : t1;
	vec2 dr = bord > 0.5 ? decale.zw : decale.xy;
	// Pour la terre et les touffes. Loin d'un bord, toujours la plaque d'ici, comme lire() : ni lecture
	// de plus, ni coin d'une autre plaque au milieu de celle-ci.
	bool autre = une_lecture && bord > 0.01 && bord > 0.5 + (texture(variation, p / 2.3).r - 0.5) * 1.6;
	mat2 th = autre ? t2 : t1;
	vec2 dh = autre ? decale.zw : decale.xy;
	vec3 mx = dFdx(monde), my = dFdy(monde);
	float pente = 1.0 - n.y;
	float gris = (1.0 - smoothstep(0.05, 0.16, brun)) * (1.0 - smoothstep(0.02, 0.12, vert)); // le haut des montagnes
	float roc = smoothstep(0.10, 0.24, pente) * 0.9 + gris + roche_dite;
	roc = clamp(roc, 0.0, 1.0);
	bool que_roche = roc > 0.95 && m.r < 0.01;
	vec3 col = vec3(0.0), rel = vec3(0.0, 0.0, 1.0);
	float ha = 0.0, hb = 0.13;
	bool simple = simple_m > 0.0 && length(VERTEX) > simple_m;
	if (!que_roche) {
		vec2 px = mx.xz, py = my.xz;
		vec3 ia, ib;
		if (simple) { // un vrai saut : une carte graphique n'y lit pas les deux côtés
			ia = textureLod(sol_a, p / tailles.x, 12.0).rgb;
			ib = textureLod(sol_b, p / tailles.y, 12.0).rgb;
		} else {
			ia = lire(sol_a, p / tailles.x, px / tailles.x, py / tailles.x, t1, t2, decale, bord);
			ib = lire(sol_b, tourne * p / tailles.y, tourne * px / tailles.y, tourne * py / tailles.y, t1, t2, decale, bord);
		}
		ha = dot(ia, vec3(0.5));
		hb = dot(ib, vec3(0.5));
		// herbe / feuilles
		float w = smoothstep(-0.18, 0.18, m.a - (1.0 - part_b) + (large - 0.5) * 0.35 + (hb - ha) * 0.4);
		col = mix(regler(ia, reglage_a), regler(ib, reglage_b), w);
		col *= mix(0.62, 1.38, large * 0.5 + large2 * 0.5);
		rel = vec3(0.0, 0.0, 1.0);
		if (!simple) { rel = bosses(relief_a, p / tailles.x, px / tailles.x, py / tailles.x, tr, dr) * (1.0 - w * 0.6); }
		// terre : pentes, bords usés, rives
		float t = clamp(1.0 - smoothstep(0.02, 0.16, vert) + m.b * 0.75, 0.0, 1.0);
		vec3 it = vec3(0.0);
		float besoin_t = max(t, m.r);
		if (besoin_t > 0.02) {
			it = une_lecture ? une(terre, p / tailles.z, px / tailles.z, py / tailles.z, th, dh) : lire(terre, p / tailles.z, px / tailles.z, py / tailles.z, t1, t2, decale, bord);
			float ht = dot(it, vec3(0.5));
			float kt = smoothstep(0.32, 0.68, t + (ht - ha) * 0.8);
			float sable = smoothstep(0.75, 0.95, s) * smoothstep(0.02, 0.1, brun) * step(monde.y, 0.4);
			col = mix(col, regler(it, reglage_t) * mix(0.75, 1.3, large) * mix(1.0, 1.7, sable), kt);
			float kc = smoothstep(0.30, 0.62, m.r + (ht - ha) * 0.55);
			// deux ornières plus sombres, le milieu plus clair
			col = mix(col, regler(it, reglage_c) * mix(0.78, 1.18, large2), kc);
			rel *= 1.0 - max(kt, kc) * 0.5;
		}
	}
	if (roc > 0.05) {
		vec2 pr = p / tailles.w;
		vec2 dx = mx.xz / tailles.w, dy = my.xz / tailles.w;
		bool paroi = n.y + (large - 0.5) * 0.2 < 0.7;
		// Sur une paroi, l'image se lit de côté : vue du dessus, elle s'étirerait.
		if (paroi) {
			bool cote_x = abs(n.x) > abs(n.z);
			pr = vec2(cote_x ? monde.z : monde.x, -monde.y) / tailles.w;
			dx = vec2(cote_x ? mx.z : mx.x, -mx.y) / tailles.w;
			dy = vec2(cote_x ? my.z : my.x, -my.y) / tailles.w;
		}
		// Au loin, le grain s'efface vers la couleur moyenne, et la même image, sept fois plus grande et
		// tournée, dessine la montagne : le motif ne se répète pas sur toute une paroi.
		// Pareil quand on regarde au ras de la pente : écrasé par la perspective, le grain ferait des traînées.
		float recul = max(smoothstep(25.0, 140.0, length(VERTEX)), 1.0 - smoothstep(0.08, 0.5, abs(dot(normalize(NORMAL), VIEW))));
		vec3 moyenne = textureLod(roche, pr, 12.0).rgb; // le dernier niveau de détail
		float clarte = max(dot(moyenne, vec3(0.3, 0.59, 0.11)), 0.001);
		float grande = dot(textureGrad(roche, pr.yx * 0.137 + 0.3, dx.yx * 0.137, dy.yx * 0.137).rgb, vec3(0.3, 0.59, 0.11)) / clarte;
		vec3 ir = mix(lire(roche, pr, dx, dy, t1, t2, decale, bord), moyenne, recul * 0.65) * clamp(0.3 + 0.7 * grande, 0.0, 3.0);
		vec3 br = mix(bosses(relief_r, pr, dx, dy, tr, dr), vec3(0.0, 0.0, 1.0), recul * 0.7);
		float force = dot(ir, vec3(0.3, 0.59, 0.11)) / clarte; // 1 : clarté moyenne ; moins : un creux
		float grain = (force - 1.0) * 0.12;
		ir *= mix(1.0, clamp(force, 0.35, 1.8), contraste_r);
		// le pied de la montagne : un bord irrégulier, jamais la ligne droite du maillage
		float kr = smoothstep(0.35, 0.65, roc + grain + (large - 0.5) * 4.0 * roc * (1.0 - roc)) * (1.0 - m.r);
		col = mix(col, regler(ir, reglage_r) * mix(0.7, 1.25, large), kr);
		rel = mix(rel, br * 1.3, kr);
		if (paroi && kr > 0.5) {
			axe_u = abs(n.x) > abs(n.z) ? vec3(0.0, 0.0, 1.0) : vec3(1.0, 0.0, 0.0);
			axe_v = vec3(0.0, 1.0, 0.0);
		}
		if (!monde_de_donnees) { // la neige tient sur les replats et dans les creux, jamais en nappe sur une pente
			float tient = smoothstep(neige_pente.x, neige_pente.y, n.y) + (0.5 - large2) * 0.9 + (0.5 - large) * 1.3 - grain * 5.0; // la roche perce la neige par endroits
			float k = smoothstep(0.46, 0.62, tient * gris * smoothstep(neige_haut.x, neige_haut.y, monde.y + (large - 0.5) * 8.0)) * kr;
			col = mix(col, neige_teinte * mix(0.88, 1.08, large) * (1.0 + grain * 0.8), k);
			rel *= 1.0 - k * 0.65;
		}
	}
	if (monde_de_donnees) {
		region = mix(vec3(1.0), texture(teintes, (p - zone.xy) / zone.zw).rgb * 2.0, force_teintes);
		col *= region;
		if (neige > 0.02) { // elle se pose sur ce qui regarde le ciel : une paroi reste nue et sombre
			float k = neige_par_plaques(p, neige) * (1.0 - m.r * 0.7);
			k *= smoothstep(0.62, 0.80, n.y + (hb - 0.13) * 0.3);
			col = mix(col, regler(texture(speciale, p / speciale_taille).rgb, speciale_teinte) * mix(0.9, 1.08, large2), k);
			rel *= 1.0 - k * 0.6;
		}
	}
	// au-delà du tapis d'herbe, le sol prend la couleur de l'herbe : la plaine ne change pas de teinte
	// (m.g - 0.15) / 0.6 : la part de touffes présentes, comme dans herbe_lande.gdshader
	float au_loin = smoothstep(herbe_fin * 0.45, herbe_fin, length(VERTEX)) * clamp((m.g - 0.15) / 0.6, 0.0, 1.0) * (1.0 - m.r) * float(!que_roche);
	if (monde_de_donnees) { au_loin *= 1.0 - smoothstep(0.15, 0.30, pente); } // pas sur une paroi
	if (au_loin > 0.01) { // mêmes taches de paille et de vert gris que l'herbe, et des touffes serrées
		float tache = 0.5 + 0.5 * sin(p.x * 0.19 + 2.1 * sin(p.y * 0.11)) * sin(p.y * 0.16 + 1.8 * sin(p.x * 0.09));
		vec2 touffes = (une_lecture ? une(variation, tourne * p / 9.0, tourne * mx.xz / 9.0, tourne * my.xz / 9.0, th, dh)
			: lire(variation, tourne * p / 9.0, tourne * mx.xz / 9.0, tourne * my.xz / 9.0, t1, t2, decale, bord)).rg;
		vec3 loin = herbe_loin * region * mix(paille, vert_gris, smoothstep(0.2, 0.8, tache + touffes.g - 0.5));
		loin *= mix(0.45, 1.5, touffes.r) * mix(0.75, 1.25, large * 0.5 + large2 * 0.5) * mix(0.6, 1.5, smoothstep(0.03, 0.32, hb));
		col = mix(col, loin, au_loin * 0.85);
	}
	// la berge : terre gorgée d'eau, bord irrégulier
	float sec = smoothstep(0.03, berge, monde.y - niveau_eau - (large - 0.5) * 0.10);
	col *= mix(0.65, 1.0, sec);
	col = mix(salir_le_chemin(col, p, chemin), flaque_fond, chemin.flaque);
	float rasant = 1.0 - clamp(dot(VIEW, normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz)), 0.0, 1.0);
	ALBEDO = col * (1.0 - voile);
	EMISSION = (col * lueur + reflet_de_flaque(rasant) * chemin.flaque) * (1.0 - voile) + brume.rgb * voile;
	ROUGHNESS = 1.0;
	vec3 nn = normalize(n + (axe_u * rel.x + axe_v * rel.y) * relief - vec3(chemin.pente.x, 0.0, chemin.pente.y));
	nn = mix(nn, vec3(0.0, 1.0, 0.0), chemin.flaque);
	NORMAL = normalize((VIEW_MATRIX * vec4(nn, 0.0)).xyz);
}
