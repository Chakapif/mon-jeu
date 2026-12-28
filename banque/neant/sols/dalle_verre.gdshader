shader_type spatial;
// 6. La pierre vitrifiée : fondue par une explosion partie du milieu, puis refroidie. Ses
// veines sont éteintes ; seules celles qui touchent un trou gardent une braise froide.
#include "res://scripts/boss_final/decor/dalle_neant.gdshaderinc"

uniform sampler2D verre : filter_linear_mipmap_anisotropic, repeat_disable;          // fondu, veines, cendre, hasard
uniform sampler2D verre_relief : filter_linear_mipmap_anisotropic, repeat_disable;   // pentes, coulées, nuage
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D roche : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D fissures : filter_linear_mipmap_anisotropic, repeat_enable;        // R, V : distance aux grandes et aux petites
uniform float cote = 52.0;
uniform float carreau_craquelures = 6.5;
uniform float carreau_roche = 4.5;
uniform vec3 teinte : source_color = vec3(0.86, 0.87, 0.92);
uniform vec3 obsidienne : source_color = vec3(0.135, 0.135, 0.155);
uniform vec3 couleur_cendre : source_color = vec3(0.44, 0.42, 0.41);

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
	float clair = pow(dot(pierre, vec3(0.35, 0.45, 0.2)), 0.7);
	float casse = smoothstep(0.08, 0.32, clair);
	ROUGHNESS = 0.8;
	SPECULAR = 0.4;
	if (!dessus) {
		ALBEDO = teinte * clair * 0.6;
		EMISSION = abs(n.y) > 0.5 ? vec3(0.0) : lueur_de_la_tranche(casse);
	} else {
		vec2 uv = m / cote + 0.5;
		vec4 v = texture(verre, uv);
		vec4 q = texture(verre_relief, uv);
		vec3 grain = texture(relief, m / carreau_roche).rgb * 2.0 - 1.0;
		vec3 regard = normalize(ici - oeil_ici);
		float d = distance_au_vide(m);
		float mat_ = max(1.0 - v.r, v.b * 0.8);           // la cendre et la roche brute ne brillent pas
		vec2 pente = (q.rg - 0.5) * 2.0;
		// Chaque éclat a sa facette, comme une obsidienne taillée : l'un brille, son voisin est noir.
		vec2 facette = vec2(sin(v.a * 97.0), cos(v.a * 61.0)) * 0.26 * v.r;
		vec3 face = normalize(vec3(pente.x * 1.2 + facette.x + grain.x * mix(0.35, 1.3, mat_), 1.0, pente.y * 1.2 + facette.y - grain.y * mix(0.35, 1.3, mat_)));
		NORMAL = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(face, 0.0)).xyz);
		vec3 brute = teinte * clair * (0.55 + 0.5 * v.a);
		vec3 fondue = obsidienne * (0.35 + 0.9 * q.b) * (0.6 + 0.8 * v.a) * (0.6 + 1.1 * clair);
		vec3 c = mix(brute, fondue, v.r);
		c = mix(c, couleur_cendre * (0.35 + 0.9 * clair), v.b * 0.55);
		c = mix(c, couleur_cendre * vec3(0.62, 0.55, 0.50) * (0.3 + 1.2 * clair), v.g * 0.8);              // les veines : de la scorie grise
		// Le verre a craquelé en refroidissant.
		vec4 f = texture(fissures, m / carreau_craquelures);
		float craquele = (1.0 - smoothstep(0.0, 0.05 + fwidth(f.r), f.r)) + 0.7 * (1.0 - smoothstep(0.0, 0.06 + fwidth(f.g), f.g));
		c *= 1.0 - 0.75 * clamp(craquele, 0.0, 1.0);
		c *= 0.75 + 0.5 * f.b;
		ALBEDO = c;
		ROUGHNESS = mix(0.30, 0.88, max(mat_, v.g * 0.9));
		SPECULAR = mix(0.8, 0.3, mat_);
		// Le verre renvoie un ciel flou : jamais d'étoiles nettes, qu'on prendrait pour un trou.
		vec3 r = reflect(regard, face);
		float rase = pow(1.0 - clamp(dot(-regard, face), 0.0, 1.0), 4.0);
		vec3 reflet = mix(vec3(0.030, 0.034, 0.055), vec3(0.17, 0.19, 0.27), smoothstep(-0.2, 0.9, r.y * 0.4 + r.z * -0.5 + r.x * -0.4));
		vec3 froid = mix(couleur_vide, element * 1.3, step(0.02, dot(element, vec3(1.0))));
		EMISSION = reflet * (0.07 + 0.75 * rase) * (1.0 - mat_) * (1.0 - v.g) + froid * v.g * 0.7 * exp(-d * 1.5) + lueur_du_bord(d, casse);
	}
}
