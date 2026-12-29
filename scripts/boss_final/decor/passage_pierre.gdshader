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
// Les gravures s'embrasent une à une, des deux pieds jusqu'à la clef ; 1 : toutes.
uniform float allumage : hint_range(0.0, 1.0) = 1.0;
// Ce qu'un esprit a laissé sur la pierre : sa poussière, ses brûlures, son signe sur la clef.
uniform vec3 depot : source_color = vec3(0.0);
uniform float part_depot = 0.0;
uniform float brule = 0.0;
uniform sampler2D emblemes : filter_linear_mipmap, repeat_disable;
// Prise dans le sol depuis toujours : sa cendre est montée sur le pied. La hauteur du sol, dans
// le repère de la pierre ; sous -1 : posée dessus.
uniform float enfouie = -2.0;
uniform vec3 cendre : source_color = vec3(0.40, 0.39, 0.375);
uniform float signe = -1.0;      // sa place dans emblemes.png ; -1 : aucun

// Une lueur à elle, froide, et son contour : éteinte et à contre-jour, on la voit encore.
uniform vec3 veille : source_color = vec3(0.0);

const float CLEF = 6.67;         // la place de la clef sur la bande, en mètres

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
	// Sur la clef, le signe de l'esprit remplace la bande ; il se lit des deux côtés.
	vec2 e = vec2((CLEF - UV.x) * sign(n.z), (UV.y - 0.40) * 0.82) / 0.84 + 0.5;
	if (signe >= 0.0 && abs(UV.x - CLEF) < 0.42 && UV.y < 2.0) {
		vec2 dedans = step(abs(e - 0.5), vec2(0.49));
		trace = texture(emblemes, vec2((signe + e.x) / 5.0, e.y)).rg * smoothstep(0.75, 0.92, abs(n.z)) * dedans.x * dedans.y;
	}
	float creux = trace.r;
	vec2 pas = vec2(0.012 / longueur_gravure, 0.014);
	vec2 pente = vec2(texture(gravure, g + vec2(pas.x, 0.0)).r - texture(gravure, g - vec2(pas.x, 0.0)).r,
		texture(gravure, g + vec2(0.0, pas.y)).r - texture(gravure, g - vec2(0.0, pas.y)).r) * face;
	// La mousse, dans les creux et sur le dessus des pierres.
	float vert = texture(bruit, p.xz * 0.35 + p.y * 0.2).b + n.y * 0.35 - clair * 0.35;
	vert = smoothstep(0.62 - part_mousse * 0.25, 0.85 - part_mousse * 0.25, vert) * step(0.01, part_mousse);
	couleur = mix(couleur, mousse * (0.25 + 3.2 * clair), vert * 0.8);
	if (part_depot > 0.0 || brule > 0.0) {
		vec4 b = texture(bruit, p.xy * 0.22 + p.z * 0.17);
		couleur *= mix(1.0, 0.16 + 0.5 * smoothstep(0.45, 0.75, b.b), brule);
		// Sur le dessus et dans les creux d'abord.
		float pose = smoothstep(1.02 - part_depot, 1.32 - part_depot, n.y * 0.62 + b.a * 0.75 + (0.5 - clair) * 0.5);
		couleur = mix(couleur, depot * (0.55 + 0.75 * clair), pose * 0.92);
	}
	if (enfouie > -1.0) {
		float tas = texture(bruit, p.xz * 0.5 + p.y * 0.3).r;
		float monte = smoothstep(0.55, 0.02, ici.y - enfouie + 0.7 * (0.5 - tas) - 0.12 * n.y);
		couleur = mix(couleur, cendre * clair * (0.35 + 0.5 * tas), 0.9 * monte);
		couleur *= mix(0.45, 1.0, smoothstep(0.0, 0.16, ici.y - enfouie));      // l'ombre au ras du sol
	}
	couleur *= 1.0 - 0.72 * creux;
	vec3 norme = normalize(n + grain * 1.5 + vec3(pente.x * 0.9, pente.y * 0.6, 0.0));
	ALBEDO = couleur;
	NORMAL = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(norme, 0.0)).xyz) * (FRONT_FACING ? 1.0 : -1.0);
	ROUGHNESS = 0.86;
	SPECULAR = 0.3;
	float vie = texture(bruit, vec2(UV.x * 0.05 - TIME * 0.012, 0.4)).b;
	float force = 0.02 + 0.55 * smoothstep(0.45, 0.8, vie);
	if (signe >= 0.0) {
		force = max(force, 0.5 * step(abs(UV.x - CLEF), 0.42));
	}
	if (allumage < 1.0) {
		float tour = allumage * 1.15 - (1.0 - ceil(abs(UV.x - CLEF) / CLEF * 12.0) / 12.0);
		force = smoothstep(0.0, 0.04, tour) * (max(force, 0.25) + 1.6 * exp(-max(tour, 0.0) * 9.0));
	}
	EMISSION = teinte * trace.g * eveil * force;
	// À contre-jour, son contour surtout : de face, elle doublerait la lumière du soleil.
	EMISSION += veille * (0.22 * couleur + 0.12 * pow(1.0 - max(dot(NORMAL, VIEW), 0.0), 3.0));
}
