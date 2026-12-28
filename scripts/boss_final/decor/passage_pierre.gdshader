shader_type spatial;
// La pierre taillée d'un passage : roche posée sur les trois côtés (sans UV), et une bande
// gravée qui suit l'ouverture. UV.x : mètres le long de la bande ; UV.y : 0 dedans, 1 dehors.

uniform sampler2D roche : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D gravure : filter_linear_mipmap, repeat_enable;
uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform float carreau = 2.2;
uniform float longueur_gravure = 8.0;
uniform vec3 pierre : source_color = vec3(0.98, 0.95, 0.90);
uniform vec3 mousse : source_color = vec3(0.21, 0.225, 0.15);
uniform float part_mousse = 0.3;
uniform vec3 teinte : source_color = vec3(0.7, 0.85, 1.0);
uniform float eveil = 1.0;       // 0 : gravures éteintes
uniform float montage : hint_range(0.0, 1.0) = 1.0;    // 0 : les pierres sont encore sous le sol

varying vec3 ici;
varying vec3 dehors;

void vertex() {
	ici = VERTEX;
	dehors = NORMAL;
	// Chaque pierre (COLOR.r) part à son heure et ralentit en arrivant.
	float reste = 1.0 - clamp(montage * 1.6 - COLOR.r * 0.6, 0.0, 1.0);
	VERTEX.y -= reste * reste * 9.0;
}

void fragment() {
	vec3 n = normalize(dehors);
	vec3 p = ici / carreau + COLOR.r * vec3(3.1, 7.7, 5.3);
	vec3 poids = pow(abs(n), vec3(6.0));
	poids /= poids.x + poids.y + poids.z;
	vec3 c = texture(roche, p.zy).rgb * poids.x + texture(roche, p.xz).rgb * poids.y + texture(roche, p.xy).rgb * poids.z;
	vec3 rx = texture(relief, p.zy).rgb * 2.0 - 1.0;
	vec3 ry = texture(relief, p.xz).rgb * 2.0 - 1.0;
	vec3 rz = texture(relief, p.xy).rgb * 2.0 - 1.0;
	vec3 grain = vec3(0.0, rx.y, rx.x) * poids.x + vec3(ry.x, 0.0, -ry.y) * poids.y + vec3(rz.x, rz.y, 0.0) * poids.z;
	float clair = pow(dot(c, vec3(0.35, 0.45, 0.2)), 0.6);
	vec3 couleur = pierre * clair * (0.70 + 0.75 * COLOR.r);
	// La gravure, seulement devant et derrière.
	float face = smoothstep(0.75, 0.92, abs(n.z)) * step(0.0, UV.y) * step(UV.y, 1.0);
	vec2 g = vec2(UV.x / longueur_gravure, 1.0 - UV.y);
	vec2 trace = texture(gravure, g).rg * face;
	float creux = trace.r;
	vec2 pas = vec2(0.012 / longueur_gravure, 0.014);
	vec2 pente = vec2(texture(gravure, g + vec2(pas.x, 0.0)).r - texture(gravure, g - vec2(pas.x, 0.0)).r,
		texture(gravure, g + vec2(0.0, pas.y)).r - texture(gravure, g - vec2(0.0, pas.y)).r) * face;
	// La mousse, dans les creux et sur le dessus des pierres.
	float vert = texture(bruit, p.xz * 0.35 + p.y * 0.2).b + n.y * 0.35 - clair * 0.35;
	vert = smoothstep(0.62 - part_mousse * 0.25, 0.85 - part_mousse * 0.25, vert) * step(0.01, part_mousse);
	couleur = mix(couleur, mousse * (0.25 + 3.2 * clair), vert * 0.8);
	couleur *= 1.0 - 0.72 * creux;
	vec3 norme = normalize(n + grain * 1.5 + vec3(pente.x * 0.9, pente.y * 0.6, 0.0));
	ALBEDO = couleur;
	NORMAL = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(norme, 0.0)).xyz) * (FRONT_FACING ? 1.0 : -1.0);
	ROUGHNESS = 0.86;
	SPECULAR = 0.3;
	float vie = texture(bruit, vec2(UV.x * 0.05 - TIME * 0.012, 0.4)).b;
	EMISSION = teinte * trace.g * eveil * (0.02 + 0.55 * smoothstep(0.45, 0.8, vie));
}
