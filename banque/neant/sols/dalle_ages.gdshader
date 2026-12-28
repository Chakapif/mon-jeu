shader_type spatial;
// 5. Les âges soudés : des morceaux de ruines de plusieurs époques, pris dans une coulée noire.
#include "res://scripts/boss_final/decor/dalle_neant.gdshaderinc"

uniform sampler2D ages : source_color, filter_linear_mipmap_anisotropic, repeat_disable;     // couleur, et A : la soudure
uniform sampler2D ages_relief : filter_linear_mipmap_anisotropic, repeat_disable;            // pentes, ce qui luit, hauteur
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D roche : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float cote = 52.0;
uniform float carreau_roche = 2.4;
uniform vec3 teinte : source_color = vec3(0.50, 0.51, 0.53);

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
	ROUGHNESS = 0.88;
	SPECULAR = 0.3;
	if (!dessus) {
		ALBEDO = teinte * clair * 0.6;
		EMISSION = abs(n.y) > 0.5 ? vec3(0.0) : lueur_de_la_tranche(casse);
	} else {
		vec2 uv = m / cote + 0.5;
		vec4 c = texture(ages, uv);
		vec4 q = texture(ages_relief, uv);
		vec3 grain = texture(relief, m / carreau_roche).rgb * 2.0 - 1.0;
		float d = distance_au_vide(m);
		float soude = c.a;
		vec2 pente = (q.rg - 0.5) * 2.0;
		vec3 face = normalize(vec3(pente.x * 1.5 + grain.x * mix(0.8, 0.15, soude), 1.0, pente.y * 1.5 - grain.y * mix(0.8, 0.15, soude)));
		NORMAL = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(face, 0.0)).xyz);
		ALBEDO = teinte * c.rgb * (0.70 + 0.9 * clair);
		// La coulée est lisse : elle accroche la lumière. Au fond, un fil froid qui respire.
		ROUGHNESS = mix(0.88, 0.28, soude);
		SPECULAR = mix(0.3, 0.75, soude);
		vec3 froid = mix(couleur_vide, element * 1.3, step(0.02, dot(element, vec3(1.0))));
		float souffle = 0.6 + 0.4 * sin(TIME * 0.45 + (m.x + m.y) * 0.22);
		EMISSION = froid * q.b * (0.16 + 0.5 * exp(-d * 1.0)) * souffle + lueur_du_bord(d, casse);
	}
}
