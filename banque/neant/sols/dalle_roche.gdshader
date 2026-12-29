shader_type spatial;
// 1. La roche fendue : un basalte noir, et l'espace au fond des fissures.
#include "res://scripts/boss_final/decor/dalle_neant.gdshaderinc"

uniform sampler2D roche : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D fissures : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D fissures_relief : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float carreau = 14.0;       // mètres
uniform float carreau_roche = 5.0;
uniform float profondeur = 0.45;    // d'une fissure
uniform vec3 teinte : source_color = vec3(0.93, 0.93, 0.96);

void vertex() {
	ici = VERTEX;
	normale_ici = NORMAL;
	oeil_ici = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
}

void fragment() {
	vec3 n = normalize(normale_ici);
	bool dessus = n.y > 0.5;
	vec2 m = abs(n.y) > 0.5 ? ici.xz : vec2(ici.x + ici.z, ici.y);
	vec3 pierre = texture(roche, m / carreau_roche).rgb;
	float clair = pow(dot(pierre, vec3(0.35, 0.45, 0.2)), 0.62);
	vec4 f = texture(fissures, m / carreau);
	vec3 basalte = teinte * clair * (0.42 + 0.85 * f.b);
	float casse = smoothstep(0.10, 0.36, clair);
	ROUGHNESS = 0.82;
	SPECULAR = 0.35;
	if (!dessus) {
		ALBEDO = basalte * 0.6;
		EMISSION = abs(n.y) > 0.5 ? vec3(0.0) : lueur_de_la_tranche(casse);
	} else {
		vec3 regard = normalize(ici - oeil_ici);
		float d = distance_au_vide(m);
		float pres = exp(-d * 1.3);
		// Les grandes s'ouvrent près des trous ; les petites restent des traits.
		float ouverte = 0.035 + 0.12 * smoothstep(0.35, 0.8, f.a) + 0.12 * pres;
		float bord = f.r * 0.8;
		float net = max(fwidth(bord), 0.008);
		float dans = 1.0 - smoothstep(ouverte - net, ouverte + net, bord);
		vec2 plus_bas = regard.xz / max(-regard.y, 0.25) * profondeur;
		float au_fond = texture(fissures, (m + plus_bas) / carreau).r * 0.8;
		float perce = dans * (1.0 - smoothstep(ouverte - 0.02, ouverte + 0.03, au_fond));
		float fine = 1.0 - smoothstep(0.012, 0.012 + max(fwidth(f.g) * 0.4, 0.02), f.g * 0.4);

		float creux = smoothstep(0.0, 0.3, bord - ouverte) * 0.6 + 0.4;
		ALBEDO = basalte * creux * (1.0 - 0.55 * fine) * (1.0 - dans);
		vec2 pente = (texture(fissures_relief, m / carreau).rg - 0.5) * 2.0;
		vec3 grain = texture(relief, m / carreau_roche).rgb * 2.0 - 1.0;
		// Chaque plaque penche à sa façon et prend la lumière autrement que sa voisine.
		vec2 penche = vec2(sin(f.a * 41.0), cos(f.a * 57.0)) * 0.16;
		vec3 face = normalize(vec3(penche.x + pente.x * 1.7 + grain.x * 1.5, 1.0, penche.y + pente.y * 1.7 - grain.y * 1.5));
		NORMAL = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(face, 0.0)).xyz);
		float souffle = 0.75 + 0.25 * sin(TIME * 0.5 + f.a * 14.0);
		vec3 froid = mix(couleur_vide, element * 1.3, step(0.02, dot(element, vec3(1.0))));
		vec3 paroi = froid * (0.045 + 0.22 * pres) * (0.4 + 1.6 * clair) * souffle;
		vec3 lueur = dans * (perce > 0.002 ? mix(paroi, etoiles_au_fond(regard) + froid * 0.02, perce) : paroi);
		lueur += froid * 0.13 * clair * exp(-(bord - ouverte) * 16.0) * (1.0 - dans) * souffle;
		EMISSION = lueur + lueur_du_bord(d, casse);
		SPECULAR *= 1.0 - dans;
	}
}
