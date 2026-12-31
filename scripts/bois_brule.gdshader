shader_type spatial;
render_mode cull_disabled;
// Un étal qui a brûlé : du bois calciné, en relief, craquelé en petits blocs, de la cendre grise
// sur ce qui regarde le ciel et sur le haut des blocs, un reflet satiné qui prend le feu voisin,
// des trous dans ce qui était en haut (la toile, l'auvent), et des braises dans les fentes tant
// que « braise » n'est pas retombée à 0. Rien de noir plat : on doit lire le bois.

uniform float braise : hint_range(0.0, 1.0) = 0.0;
uniform float troue_des_m = 1.7;  // au-dessus du sol de l'étal
uniform float troue_part : hint_range(0.0, 1.0) = 0.42;
uniform vec3 pied = vec3(0.0);    // le sol sous l'étal
uniform float blocs_par_m = 9.0;  // les craquelures du bois brûlé, en « peau de crocodile »
uniform float relief = 0.9;
uniform vec3 charbon_sombre : source_color = vec3(0.045, 0.040, 0.036);
uniform vec3 charbon_clair : source_color = vec3(0.13, 0.115, 0.10);
uniform vec3 cendre : source_color = vec3(0.46, 0.44, 0.41);
varying vec3 ici;
varying vec3 normale_monde;

float alea(vec3 p) { return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453); }
float bruit(vec3 p) {
	vec3 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(alea(i), alea(i + vec3(1, 0, 0)), f.x), mix(alea(i + vec3(0, 1, 0)), alea(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(alea(i + vec3(0, 0, 1)), alea(i + vec3(1, 0, 1)), f.x), mix(alea(i + vec3(0, 1, 1)), alea(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

// Distance au bord de la cellule la plus proche (Voronoï) : 0 dans la fente, plus au milieu d'un bloc.
float fentes(vec3 p) {
	vec3 i = floor(p), f = fract(p);
	float d1 = 8.0, d2 = 8.0;
	for (int x = -1; x <= 1; x++) {
		for (int y = -1; y <= 1; y++) {
			for (int z = -1; z <= 1; z++) {
				vec3 c = vec3(float(x), float(y), float(z));
				vec3 o = c + vec3(alea(i + c), alea(i + c + vec3(17.0)), alea(i + c + vec3(41.0))) - f;
				float d = dot(o, o);
				if (d < d1) {
					d2 = d1;
					d1 = d;
				} else if (d < d2) {
					d2 = d;
				}
			}
		}
	}
	return sqrt(d2) - sqrt(d1);
}

void vertex() {
	ici = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz - pied;
	normale_monde = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	float gros = bruit(ici * 2.1) * 0.7 + bruit(ici * 6.3) * 0.3;
	float haut = smoothstep(troue_des_m - 0.3, troue_des_m + 0.2, ici.y);
	float bord = gros - (1.0 - troue_part * haut);
	if (bord > 0.0) { discard; }
	// Les blocs : un peu étirés le long du fil du bois (à plat sur la table, debout sur les montants).
	vec3 q = ici * blocs_par_m * vec3(1.0, 0.55, 1.0);
	float fente = 1.0 - smoothstep(0.0, 0.09, fentes(q));
	float bombe = smoothstep(0.0, 0.35, fentes(q));       // le dos arrondi d'un bloc
	float fil = bruit(ici * vec3(3.0, 40.0, 3.0));         // le grain du bois, encore visible
	float grain = bruit(ici * 23.0);
	float hauteur = bombe * 0.8 + fil * 0.2 - fente * 0.6;
	// Le relief, sans image : la pente de « hauteur » à l'écran penche la normale.
	vec3 dx = dFdx(VERTEX), dy = dFdy(VERTEX);
	vec3 r1 = cross(dy, NORMAL), r2 = cross(NORMAL, dx);
	float det = dot(dx, r1);
	vec3 pente = sign(det) * (dFdx(hauteur) * r1 + dFdy(hauteur) * r2);
	NORMAL = normalize(abs(det) * NORMAL - pente * relief);
	// La cendre : sur ce qui regarde le ciel, sur le dos des blocs, par plaques.
	float vers_le_ciel = smoothstep(0.2, 0.9, normale_monde.y);
	float plaques = smoothstep(0.45, 0.75, bruit(ici * 3.3) * 0.6 + bruit(ici * 11.0) * 0.4);
	float part_cendre = clamp(vers_le_ciel * 0.55 + plaques * 0.45, 0.0, 1.0) * bombe;
	vec3 bois = mix(charbon_sombre, charbon_clair, grain * 0.6 + fil * 0.4);
	ALBEDO = mix(bois, cendre, part_cendre * 0.8) * (1.0 - 0.85 * fente);
	// Le charbon est satiné : il renvoie la lumière du feu voisin ; la cendre est mate.
	ROUGHNESS = mix(0.55, 1.0, part_cendre);
	SPECULAR = mix(0.45, 0.1, part_cendre) * (1.0 - fente);
	float lisere = smoothstep(-0.05, 0.0, bord) * haut;
	EMISSION = vec3(1.0, 0.27, 0.05) * (fente * 0.9 + lisere * 1.6) * braise * (0.7 + 0.3 * sin(TIME * 2.3 + gros * 20.0));
}
