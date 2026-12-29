shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
// Le sol d'un monde (terrain_monde.gd). matieres.png dit quelle matière va où : rouge = terre et
// chemins, vert = roche, bleu = végétation, alpha = matière spéciale ; la base est partout ailleurs.
// Les pentes prennent la roche toutes seules. Il couvre la moitié de l'écran : une matière absente
// d'un point n'y est pas lue.
#include "res://scripts/monde/chemins.gdshaderinc"
#include "res://scripts/monde/brume.gdshaderinc"
uniform sampler2D masque : filter_linear_mipmap, repeat_disable, hint_default_black;
uniform sampler2D base : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D terre : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D roche : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D vegetation : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D speciale : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D base_relief : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D roche_relief : hint_normal, filter_linear_mipmap, repeat_enable;
uniform float base_taille = 4.0;       // m couverts par une image
uniform float terre_taille = 4.0;
uniform float roche_taille = 8.0;
uniform float vegetation_taille = 4.0;
uniform float speciale_taille = 4.0;
uniform vec4 base_teinte = vec4(1.0);  // rouge, vert, bleu, part de couleur gardée
uniform vec4 terre_teinte = vec4(1.0);
uniform vec4 roche_teinte = vec4(1.0);
uniform vec4 vegetation_teinte = vec4(1.0);
uniform vec4 speciale_teinte = vec4(1.0);
uniform vec2 coin;                     // x, z du bord nord-ouest
uniform float largeur = 64.0;          // m
uniform sampler2D teintes : filter_linear, repeat_disable;  // teinte de chaque région, 0,5 = neutre
uniform float force_teintes = 0.0;
uniform float pente_roche = 32.0;      // degrés : la roche nue commence là
uniform float pente_fondu = 10.0;
uniform float force_relief = 0.8;
uniform float nuances = 0.3;           // grandes taches claires et sombres
uniform float lueur = 0.12;            // part de la couleur gardée à l'ombre
varying vec3 local;
varying vec3 n_local;

void vertex() {
	local = VERTEX;
	n_local = NORMAL;
}

vec3 teinter(vec3 c, vec4 t) {
	return mix(vec3(dot(c, vec3(0.3, 0.59, 0.11))), c, t.w) * t.rgb;
}

// Le grain de l'image décide du bord entre deux matières : pas de fondu gris.
float bord(float poids, vec3 c) {
	return smoothstep(0.35, 0.65, poids + (dot(c, vec3(0.333)) - 0.4) * 0.5);
}

// De loin, une image répétée ferait un papier peint : son grain s'efface vers sa couleur moyenne
// (le dernier niveau de détail), et la même image, bien plus grande et tournée, dessine la montagne.
// De tout près, elle revient cinq fois plus petite : 1 cm par point serait flou sous les pieds.
vec3 lire_roche(vec2 q, float loin) {
	const vec3 GRIS = vec3(0.3, 0.59, 0.11);
	vec3 moyenne = textureLod(roche, q, 12.0).rgb;
	float grande = dot(texture(roche, q.yx * 0.137 + 0.3).rgb, GRIS) / max(dot(moyenne, GRIS), 0.001);
	float fine = loin > 0.3 ? 1.0 : dot(texture(roche, q.yx * 4.7 + 0.6).rgb, GRIS) / max(dot(moyenne, GRIS), 0.001);
	return mix(texture(roche, q).rgb, moyenne, loin * 0.65) * clamp(0.3 + 0.7 * grande, 0.0, 3.0)
		* mix(0.4 + 0.6 * fine, 1.0, smoothstep(0.0, 0.3, loin));
}

void fragment() {
	vec2 p = local.xz;
	vec3 n = normalize(n_local);
	vec4 m = texture(masque, (p - coin) / largeur);
	float raide = smoothstep(pente_roche - pente_fondu, pente_roche + pente_fondu, degrees(acos(clamp(n.y, 0.0, 1.0))));
	Chemin chemin = lire_le_chemin(p, smoothstep(0.95, 0.99, n.y));
	m.r = max(m.r * (1.0 - chemin.ici), chemin.terre);
	float r = max(m.g, raide) * (1.0 - chemin.terre);
	vec3 col = teinter(texture(base, p / base_taille).rgb, base_teinte);
	vec3 rel = texture(base_relief, p / base_taille).xyz * 2.0 - 1.0;
	if (m.b > 0.02) {
		vec3 c = texture(vegetation, p / vegetation_taille).rgb;
		col = mix(col, teinter(c, vegetation_teinte), bord(m.b, c));
	}
	if (m.r > 0.02) {
		vec3 c = texture(terre, p / terre_taille).rgb;
		float k = bord(m.r, c);
		col = mix(col, teinter(c, terre_teinte), k);
		rel *= 1.0 - k * 0.5;
	}
	if (r > 0.02) {
		// Sur une paroi, l'image se lit de côté : vue du dessus, elle s'étirerait.
		vec3 cotes = max(pow(abs(n), vec3(4.0)) - 0.03, 0.0);
		cotes /= cotes.x + cotes.y + cotes.z;
		float loin = smoothstep(25.0, 140.0, -VERTEX.z);
		vec3 c = vec3(0.0);
		vec3 rr = vec3(0.0);
		for (int i = 0; i < 3; i++) {
			if (cotes[i] <= 0.0) {
				continue;
			}
			vec2 q = (i == 1 ? p : vec2(i == 0 ? local.z : local.x, -local.y)) / roche_taille;
			c += cotes[i] * lire_roche(q, loin);
			rr += cotes[i] * (texture(roche_relief, q).xyz * 2.0 - 1.0);
		}
		float k = bord(r, c) * (1.0 - m.r);
		col = mix(col, teinter(c, roche_teinte), k);
		rel = mix(rel, rr * (1.0 - loin * 0.85), k);
	}
	if (m.a > 0.02) {
		vec3 c = texture(speciale, p / speciale_taille).rgb;
		// Elle ne tient pas sur une paroi.
		col = mix(col, teinter(c, speciale_teinte), neige_par_plaques(p, m.a) * (1.0 - raide * 0.85));
	}
	col *= mix(vec3(1.0), texture(teintes, (p - coin) / largeur).rgb * 2.0, force_teintes * (1.0 - m.a));
	float tache = sin(p.x * 0.031 + sin(p.y * 0.023) * 2.0) * sin(p.y * 0.027 + sin(p.x * 0.019) * 2.0);
	col *= 1.0 + tache * nuances;
	col *= 1.0 - 0.35 * chemin.orniere;
	col = mix(col, vec3(0.018, 0.02, 0.02), chemin.flaque);
	vec3 relief_n = normalize(n + vec3(rel.x, 0.0, -rel.y) * force_relief - vec3(chemin.pente.x, 0.0, chemin.pente.y));
	relief_n = mix(relief_n, vec3(0.0, 1.0, 0.0), chemin.flaque);
	float rasant = 1.0 - clamp(dot(VIEW, normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz)), 0.0, 1.0);
	float voile = lire_la_brume((MODEL_MATRIX * vec4(local, 1.0)).xyz, length(VERTEX));
	ALBEDO = col * (1.0 - voile);
	EMISSION = (col * lueur + flaque_ciel * chemin.flaque * mix(0.12, 1.0, rasant * rasant * rasant)) * (1.0 - voile) + brume.rgb * voile;
	ROUGHNESS = 1.0;
	NORMAL = normalize((VIEW_MATRIX * vec4(mat3(MODEL_MATRIX) * relief_n, 0.0)).xyz);
}
