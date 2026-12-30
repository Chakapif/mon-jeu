shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
// Le sol du siège sous la pluie : boue, dalles, falaises, et surtout les flaques. Elles sont un
// instrument : elles sautent quand l'armée frappe le sol, et tremblent sans cadence quand on creuse.

uniform sampler2D matieres : filter_linear, repeat_disable;  // rouge : dalles, vert : roche, alpha : boue
uniform sampler2D terre : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D terre_relief : hint_normal, filter_linear_mipmap;
uniform sampler2D roche : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D roche_relief : hint_normal, filter_linear_mipmap;
uniform sampler2D dalles : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D dalles_relief : hint_normal, filter_linear_mipmap;
uniform sampler2D bruit : filter_linear_mipmap;
uniform float cote = 320.0;
uniform float horloge = 0.0;
uniform float pluie = 1.0;      // le sol est mouillé
uniform float tombe = 1.0;      // elle tombe encore : des ronds sur les flaques
uniform float coup_age = 99.0;    // s depuis que l'armée a frappé le sol
uniform float coup_force = 0.0;
uniform float mine = 0.0;         // 0 à 1 : on creuse
uniform vec2 mine_ou = vec2(-12.0, 4.0);
uniform float front = 160.0;      // m, du mur à l'armée : ses feux éclairent le sol
uniform float feux = 1.0;
uniform vec3 reflet : source_color = vec3(0.34, 0.42, 0.52);  // le ciel, dans les flaques

varying vec3 monde;
varying vec3 normale;

void vertex() {
	monde = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	normale = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	// Le terrain n'a pas de tangentes : ses images sont posées à plat, x vers la droite, z vers le bas.
	TANGENT = normalize(vec3(NORMAL.y, -NORMAL.x, 0.0));
	BINORMAL = normalize(cross(NORMAL, TANGENT));
}

vec2 hasard2(vec2 p) {
	return fract(sin(vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)))) * 43758.5453);
}

// Un rond par case, né et mort à son heure : la pente de l'eau.
vec2 ronds(vec2 p, float t) {
	vec2 c = floor(p);
	vec2 somme = vec2(0.0);
	for (int i = 0; i < 2; i++) {
		vec2 q = p + vec2(float(i) * 0.5);
		vec2 k = floor(q);
		vec2 h = hasard2(k + float(i) * 17.0);
		float age = fract(t * 1.4 + h.x * 7.0);
		vec2 d = fract(q) - 0.3 - 0.4 * hasard2(k + floor(t * 1.4 + h.x * 7.0));
		float r = length(d);
		float onde = sin((r - age * 0.42) * 62.0) * (1.0 - smoothstep(0.0, 0.07, abs(r - age * 0.42)));
		somme += d / max(r, 0.02) * onde * (1.0 - age);
	}
	return somme;
}

// La roche, posée selon trois côtés ; un côté qui ne compte presque pas n'est pas lu. Deux
// fonctions : Godot refuse qu'une seule lise deux images réglées différemment.
vec3 couleur_de_roche(vec3 p, vec3 dx, vec3 dy, vec3 poids) {
	vec3 somme = vec3(0.0);
	if (poids.x > 0.03) {
		somme += textureGrad(roche, p.zy, dx.zy, dy.zy).rgb * poids.x;
	}
	if (poids.y > 0.03) {
		somme += textureGrad(roche, p.xz, dx.xz, dy.xz).rgb * poids.y;
	}
	if (poids.z > 0.03) {
		somme += textureGrad(roche, p.xy, dx.xy, dy.xy).rgb * poids.z;
	}
	return somme;
}

vec3 relief_de_roche(vec3 p, vec3 dx, vec3 dy, vec3 poids) {
	vec3 somme = vec3(0.0);
	if (poids.x > 0.03) {
		somme += textureGrad(roche_relief, p.zy, dx.zy, dy.zy).rgb * poids.x;
	}
	if (poids.y > 0.03) {
		somme += textureGrad(roche_relief, p.xz, dx.xz, dy.xz).rgb * poids.y;
	}
	if (poids.z > 0.03) {
		somme += textureGrad(roche_relief, p.xy, dx.xy, dy.xy).rgb * poids.z;
	}
	return somme;
}

void fragment() {
	vec4 m = texture(matieres, monde.xz / cote + 0.5);
	vec3 poids = pow(abs(normale), vec3(4.0));
	poids /= poids.x + poids.y + poids.z;
	float gros = texture(bruit, monde.xz * 0.021).r;
	float fin = texture(bruit, monde.xz * 0.13).r;

	float k_dalles = m.r * smoothstep(0.25, 0.55, m.r + (fin - 0.5) * 0.7);
	float k_roche = m.g;
	// Chaque matière n'est lue que là où elle se voit : c'est le plus gros du prix de ce sol.
	vec3 dx = dFdx(monde), dy = dFdy(monde);
	vec3 couleur = vec3(0.0), pente = vec3(0.0);
	if (k_roche < 0.98) {
		float terreux = (1.0 - k_dalles) * (1.0 - k_roche), dalle = k_dalles * (1.0 - k_roche);
		if (terreux > 0.02) {
			couleur += textureGrad(terre, monde.xz * 0.30, dx.xz * 0.30, dy.xz * 0.30).rgb * mix(0.5, 0.95, gros) * terreux;
			pente += textureGrad(terre_relief, monde.xz * 0.30, dx.xz * 0.30, dy.xz * 0.30).rgb * terreux;
		}
		if (dalle > 0.02) {
			couleur += textureGrad(dalles, monde.xz * 0.33, dx.xz * 0.33, dy.xz * 0.33).rgb * mix(0.55, 0.9, fin) * dalle;
			pente += textureGrad(dalles_relief, monde.xz * 0.33, dx.xz * 0.33, dy.xz * 0.33).rgb * dalle;
		}
	}
	if (k_roche > 0.02) {
		couleur += couleur_de_roche(monde * 0.11, dx * 0.11, dy * 0.11, poids) * mix(0.6, 1.1, gros) * k_roche;
		pente += relief_de_roche(monde * 0.11, dx * 0.11, dy * 0.11, poids) * k_roche;
	}
	pente = pente * 2.0 - 1.0;

	// Les flaques : dans les creux du bruit, moins sur les dalles, jamais sur la roche.
	float creux = 1.0 - smoothstep(0.30, 0.46, gros * 0.72 + fin * 0.28 + k_dalles * 0.055);
	float flaque = creux * (1.0 - smoothstep(0.02, 0.3, k_roche)) * smoothstep(0.93, 0.985, normale.y) * pluie;
	float mouille = max(flaque, 0.55 * pluie);

	float loin = smoothstep(26.0, 60.0, length(VERTEX));
	vec2 eau = vec2(0.0);
	if (flaque > 0.01 && loin < 0.99) {
		eau = ronds(monde.xz * 2.3, horloge) * 0.34 * pluie * tombe;
	}
	// L'armée frappe : une onde brève, partout à la fois, plus forte près du front.
	float saut = coup_force * exp(-coup_age * 5.0) * sin(coup_age * 46.0);
	eau += vec2(sin(monde.x * 9.0 + fin * 20.0), cos(monde.z * 9.0 + fin * 17.0)) * saut * 0.9;
	// La mine : un frisson serré et sans rythme autour du pan qu'on creuse.
	float pres = mine * (1.0 - smoothstep(5.0, 17.0, distance(monde.xz, mine_ou)));
	eau += vec2(sin(monde.x * 23.0 + horloge * 31.0), sin(monde.z * 21.0 + horloge * 37.0)) * pres * 0.55;

	eau *= 1.0 - loin;
	pente = mix(pente, vec3(eau, 1.0), flaque);
	couleur *= mix(1.0, 0.42, mouille);
	couleur = mix(couleur, couleur * vec3(0.5, 0.52, 0.5), flaque);

	ALBEDO = couleur;
	// La roche luit moins : sinon ses pointes, sous la lune, font de la neige.
	ROUGHNESS = mix(mix(0.92, mix(0.5, 0.95, k_roche), mouille), 0.12, flaque);
	SPECULAR = mix(mix(0.3, 0.02, k_roche), 0.6, flaque);
	// La pente des cavaliers, face au soleil levant : chaque grain y luirait comme un point blanc.
	float en_pente = smoothstep(2.0, 5.0, monde.y) * (1.0 - smoothstep(0.90, 0.97, normale.y)) * (1.0 - k_dalles);
	ROUGHNESS = mix(ROUGHNESS, 0.98, en_pente);
	SPECULAR = mix(SPECULAR, 0.02, en_pente);
	NORMAL_MAP = pente * 0.5 + 0.5;
	NORMAL_MAP_DEPTH = mix(mix(mix(0.9, 0.6, k_roche), 1.0, flaque), 0.35, en_pente);
	// Le froid que jettent leurs torches, sans une seule lampe de plus.
	float sous = smoothstep(front - 26.0, front + 4.0, -monde.z) * feux;
	float rasant = pow(1.0 - clamp(dot(normalize(NORMAL), VIEW), 0.0, 1.0), 2.0);
	EMISSION = reflet * flaque * (0.35 + 0.65 * rasant) * max(1.0 + 2.0 * (eau.x + eau.y), 0.0);
	EMISSION += vec3(0.10, 0.32, 0.5) * (couleur * 2.2 + flaque * 0.035) * sous * (0.6 + 0.4 * gros);
}
