shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
// Sol de la lande (sol_lande.gd). Deux sols se partagent la plaine, la terre et la roche prennent les
// pentes, le chemin vient du masque. Chaque limite suit le grain des images (mélange par hauteur).
// Il couvre la moitié de l'écran : cinq lectures d'image par pixel, pas plus, hors pentes et chemins.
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
uniform vec3 paille = vec3(1.0);    // les mêmes que l'herbe (sol_lande.gd les recopie)
uniform vec3 vert_gris = vec3(1.0);
uniform float herbe_fin = 28.0; // là où s'arrête le tapis d'herbe (m)
uniform float niveau_eau = -1000.0; // l'eau mouille le sol jusqu'à « berge » mètres au-dessus
uniform float berge = 0.38;
uniform float lueur = 0.0;     // part de la couleur gardée à l'ombre
varying vec3 monde;
varying vec3 nm;
void vertex() { monde = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; nm = MODEL_NORMAL_MATRIX * NORMAL; }
vec3 regler(vec3 c, vec4 r) { float g = dot(c, vec3(0.3, 0.59, 0.11)); return max(mix(vec3(g), c, r.w), 0.0) * r.rgb; }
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
	vec3 mx = dFdx(monde), my = dFdy(monde);
	float pente = 1.0 - n.y;
	float t = clamp(1.0 - smoothstep(0.02, 0.16, vert) + m.b * 0.75, 0.0, 1.0);
	float roc = smoothstep(0.10, 0.24, pente) * 0.9 + (1.0 - smoothstep(0.05, 0.16, brun)) * (1.0 - smoothstep(0.02, 0.12, vert)) + roche_dite;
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
		vec2 dx = mx.xz / tailles.w, dy = my.xz / tailles.w;
		vec3 ir, br;
		float grain;
		bool paroi = monde_de_donnees && n.y + (large - 0.5) * 0.2 < 0.7;
		if (monde_de_donnees) {
			// Sur une paroi, l'image se lit de côté : vue du dessus, elle s'étirerait.
			if (paroi) {
				bool cote_x = abs(n.x) > abs(n.z);
				pr = vec2(cote_x ? monde.z : monde.x, -monde.y) / tailles.w;
				dx = vec2(cote_x ? mx.z : mx.x, -mx.y) / tailles.w;
				dy = vec2(cote_x ? my.z : my.x, -my.y) / tailles.w;
			}
			// Au loin, le grain s'efface vers la couleur moyenne, et la même image, sept fois plus grande et
			// tournée, dessine la montagne : le motif ne se répète pas sur toute une paroi.
			float recul = smoothstep(25.0, 140.0, length(VERTEX));
			vec3 moyenne = textureLod(roche, pr, 12.0).rgb; // le dernier niveau de détail
			float clarte = max(dot(moyenne, vec3(0.3, 0.59, 0.11)), 0.001);
			float grande = dot(textureGrad(roche, pr.yx * 0.137 + 0.3, dx.yx * 0.137, dy.yx * 0.137).rgb, vec3(0.3, 0.59, 0.11)) / clarte;
			float fine = recul > 0.3 ? 1.0 : dot(textureGrad(roche, pr.yx * 4.7 + 0.6, dx.yx * 4.7, dy.yx * 4.7).rgb, vec3(0.3, 0.59, 0.11)) / clarte;
			ir = mix(textureGrad(roche, pr, dx, dy).rgb, moyenne, recul * 0.65) * clamp(0.3 + 0.7 * grande, 0.0, 3.0) * mix(0.4 + 0.6 * fine, 1.0, smoothstep(0.0, 0.3, recul));
			br = mix(textureGrad(relief_r, pr, dx, dy).xyz, vec3(0.5, 0.5, 1.0), recul * 0.7);
			grain = (dot(ir, vec3(0.3, 0.59, 0.11)) / clarte - 1.0) * 0.12;
		} else {
			ir = texture(roche, pr).rgb;
			br = texture(relief_r, pr).xyz;
			grain = (dot(ir, vec3(0.5)) - 0.5) * 0.5;
		}
		float kr = smoothstep(0.35, 0.65, roc + grain) * (1.0 - m.r);
		col = mix(col, regler(ir, reglage_r) * mix(0.7, 1.25, large), kr);
		rel = mix(rel, (br * 2.0 - 1.0) * 1.3, kr);
		if (paroi && kr > 0.5) {
			axe_u = abs(n.x) > abs(n.z) ? vec3(0.0, 0.0, 1.0) : vec3(1.0, 0.0, 0.0);
			axe_v = vec3(0.0, 1.0, 0.0);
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
	float au_loin = smoothstep(herbe_fin * 0.45, herbe_fin, length(VERTEX)) * m.g * (1.0 - m.r);
	if (monde_de_donnees) { au_loin *= 1.0 - smoothstep(0.15, 0.30, pente); } // pas sur une paroi
	if (au_loin > 0.01) { // mêmes taches de paille et de vert gris que l'herbe, et des touffes serrées
		float tache = 0.5 + 0.5 * sin(p.x * 0.19 + 2.1 * sin(p.y * 0.11)) * sin(p.y * 0.16 + 1.8 * sin(p.x * 0.09));
		vec2 touffes = texture(variation, tourne * p / 9.0).rg;
		vec3 loin = herbe_loin * region * mix(paille, vert_gris, smoothstep(0.2, 0.8, tache + touffes.g - 0.5));
		loin *= mix(0.45, 1.5, touffes.r) * mix(0.75, 1.25, large * 0.5 + large2 * 0.5) * mix(0.6, 1.5, smoothstep(0.03, 0.32, hb));
		col = mix(col, loin, au_loin * 0.92);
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
