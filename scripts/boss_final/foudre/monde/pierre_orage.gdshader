// La vieille pierre du sanctuaire, sous l'orage : la roche et les gravures des portails
// (decor/passage_pierre.gdshader), et ce que le temps lui a fait. Grandes taches, coulures
// sous les bords, dessus mouillé, flaques. Deux échelles mêlées : le motif ne se répète pas.
// UV.x : mètres le long de la bande gravée ; UV.y : 0 dedans, 1 dehors, -9 : sans gravure.
shader_type spatial;

uniform sampler2D roche : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D gravure : filter_linear_mipmap, repeat_enable;
uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform float carreau = 2.2;
uniform float longueur_gravure = 8.0;
uniform vec3 pierre : source_color = vec3(0.98, 0.95, 0.90);
uniform vec3 lichen : source_color = vec3(0.30, 0.31, 0.27);
uniform float part_lichen = 0.5;
uniform float mouille = 1.0;
uniform vec3 teinte : source_color = vec3(0.7, 0.85, 1.0);
uniform float eveil = 1.0;       // 0 : gravures éteintes

varying vec3 ici;
varying vec3 dehors;
varying vec3 monde;              // les taches, elles, ne s'arrêtent pas au bord d'une pierre
varying vec3 dehors_monde;

void vertex() {
	ici = VERTEX;
	dehors = NORMAL;
	monde = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	dehors_monde = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
}

void fragment() {
	vec3 n = normalize(dehors);
	vec3 nm = normalize(dehors_monde);
	vec3 taille = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	vec3 p = ici * taille / carreau + COLOR.r * vec3(3.1, 7.7, 5.3);
	vec3 poids = pow(abs(n), vec3(6.0));
	poids /= poids.x + poids.y + poids.z;
	vec3 tache = texture(bruit, monde.xz * 0.031 + monde.y * vec2(0.021, 0.013)).rgb;
	// La même image, deux fois plus grande et décalée : par plaques.
	float autre = smoothstep(0.44, 0.58, tache.g);
	vec3 q = mix(p, p.zxy * 0.47 + 0.31, step(0.5, autre + (tache.b - 0.5) * 0.4));
	vec3 c = texture(roche, q.zy).rgb * poids.x + texture(roche, q.xz).rgb * poids.y + texture(roche, q.xy).rgb * poids.z;
	vec3 rx = texture(relief, q.zy).rgb * 2.0 - 1.0;
	vec3 ry = texture(relief, q.xz).rgb * 2.0 - 1.0;
	vec3 rz = texture(relief, q.xy).rgb * 2.0 - 1.0;
	vec3 grain = vec3(0.0, rx.y, rx.x) * poids.x + vec3(ry.x, 0.0, -ry.y) * poids.y + vec3(rz.x, rz.y, 0.0) * poids.z;
	float clair = pow(dot(c, vec3(0.35, 0.45, 0.2)), 0.6);
	vec3 couleur = pierre * clair * (0.62 + 0.55 * COLOR.r) * (0.62 + 0.85 * tache.r);

	// Sur les faces debout, l'eau a laissé de longues coulures sombres et pâles.
	float debout = 1.0 - smoothstep(0.35, 0.75, abs(nm.y));
	float long_ = (abs(nm.x) > abs(nm.z) ? monde.z : monde.x);
	float coule = texture(bruit, vec2(long_ * 0.23, monde.y * 0.018)).r;
	couleur *= mix(1.0, 0.55 + 0.85 * smoothstep(0.30, 0.68, coule), debout * 0.75);
	// Le lichen, sec et gris, sur les dessus et les arêtes.
	vec3 petit = texture(bruit, monde.xz * 0.19 + monde.y * 0.11).rgb;
	float gris = smoothstep(0.52, 0.66, petit.g * 0.6 + tache.g * 0.4 + nm.y * 0.06) * part_lichen;
	couleur = mix(couleur, lichen * (0.35 + 1.5 * clair), gris * 0.7);

	// La gravure, seulement devant et derrière.
	float face = smoothstep(0.75, 0.92, abs(n.z)) * step(0.0, UV.y) * step(UV.y, 1.0);
	vec2 trace = vec2(0.0);
	vec2 pente = vec2(0.0);
	if (face > 0.0) {
		vec2 g = vec2(UV.x / longueur_gravure, 1.0 - UV.y);
		vec2 pas = vec2(0.012 / longueur_gravure, 0.014);
		trace = textureLod(gravure, g, 0.0).rg * face;
		pente = vec2(textureLod(gravure, g + vec2(pas.x, 0.0), 0.0).r - textureLod(gravure, g - vec2(pas.x, 0.0), 0.0).r,
			textureLod(gravure, g + vec2(0.0, pas.y), 0.0).r - textureLod(gravure, g - vec2(0.0, pas.y), 0.0).r) * face;
	}
	couleur *= 1.0 - 0.72 * trace.r;

	// La pluie : tout ce qui regarde le ciel est trempé, et l'eau dort dans les creux.
	float dessus = smoothstep(0.55, 0.95, nm.y);
	float flaque = dessus * smoothstep(0.54, 0.66, tache.r * 0.45 + petit.r * 0.60 - clair * 0.22) * mouille;
	couleur *= 1.0 - (0.22 * dessus + 0.38 * flaque) * mouille;
	vec3 norme = normalize(n + grain * mix(1.5, 0.12, flaque) + vec3(pente.x * 0.9, pente.y * 0.6, 0.0));
	ALBEDO = couleur;
	NORMAL = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(norme / taille, 0.0)).xyz) * (FRONT_FACING ? 1.0 : -1.0);
	ROUGHNESS = mix(mix(0.92, 0.62, dessus * mouille), 0.16, flaque);
	SPECULAR = mix(0.25, 0.5, flaque);
	float vie = texture(bruit, vec2(UV.x * 0.05 - TIME * 0.012, 0.4)).b;
	EMISSION = teinte * trace.g * eveil * (0.02 + 0.55 * smoothstep(0.45, 0.8, vie));
}
