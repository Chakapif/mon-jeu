shader_type spatial;
// 4. Le parvis : un très ancien dallage rond, usé et gravé, qui flotte en morceaux.
#include "res://scripts/boss_final/decor/dalle_neant.gdshaderinc"

uniform sampler2D roche : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D parvis : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D parvis_relief : filter_linear_mipmap_anisotropic, repeat_disable;
uniform float cote = 52.0;
uniform float carreau_roche = 4.5;
uniform vec3 teinte : source_color = vec3(0.80, 0.81, 0.86);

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
	float clair = pow(dot(pierre, vec3(0.35, 0.45, 0.2)), 0.8);
	float casse = smoothstep(0.06, 0.26, clair);
	ROUGHNESS = 0.85;
	SPECULAR = 0.3;
	if (!dessus) {
		ALBEDO = teinte * clair * 0.6;
		EMISSION = abs(n.y) > 0.5 ? vec3(0.0) : lueur_de_la_tranche(casse);
	} else {
		vec2 uv = m / cote + 0.5;
		vec4 p = texture(parvis, uv);
		vec4 q = texture(parvis_relief, uv);
		vec3 regard = normalize(ici - oeil_ici);
		float d = distance_au_vide(m);
		float pres = exp(-d * 1.2);
		float joint = p.r * 0.4;
		float cassure = p.g * 0.8;
		float ouvert = 0.02 + 0.10 * pres;
		float net = max(fwidth(cassure), 0.01);
		float dans = 1.0 - smoothstep(ouvert - net, ouvert + net, cassure);
		dans = max(dans, (1.0 - smoothstep(0.03, 0.06, joint)) * smoothstep(0.25, 0.7, pres));
		vec3 grain = texture(relief, m / carreau_roche).rgb * 2.0 - 1.0;
		vec2 pente = (q.rg - 0.5) * 2.0;
		// Aucune pierre n'est restée tout à fait d'aplomb.
		vec2 penche = vec2(sin(q.a * 83.0), cos(q.a * 131.0)) * 0.10;
		vec3 face = normalize(vec3(penche.x + pente.x * 1.6 + grain.x * 1.4, 1.0, penche.y + pente.y * 1.6 - grain.y * 1.4));
		NORMAL = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(face, 0.0)).xyz);
		vec3 sol = teinte * clair * (0.55 + 0.75 * q.a) * mix(0.25, 1.0, q.b);
		sol *= mix(0.3, 1.0, smoothstep(0.015, 0.07, joint));
		ALBEDO = sol * (1.0 - dans) * (1.0 - 0.75 * p.b);
		vec3 froid = mix(couleur_vide, element * 1.3, step(0.02, dot(element, vec3(1.0))));
		float souffle = 0.7 + 0.3 * sin(TIME * 0.5 + p.a * 16.0);
		vec3 au_fond = dans > 0.002 ? etoiles_au_fond(regard) + froid * (0.02 + 0.20 * pres) * souffle : vec3(0.0);
		EMISSION = dans * au_fond
				+ froid * p.b * 0.42 * souffle * smoothstep(0.35, 0.65, p.a + 0.15 * sin(TIME * 0.21))
				+ lueur_du_bord(d, casse);
		SPECULAR *= 1.0 - dans;
	}
}
