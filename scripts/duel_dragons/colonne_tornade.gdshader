// La colonne d'une tornade (tornade.gd) : un seul tube, du sol jusqu'en haut, déformé ici.
// Étroite au pied, de la largeur où l'on est pris jusqu'à « porte_m », puis évasée en
// entonnoir jusqu'à « hauteur_m ». Pleine et sombre, des bandes de poussière qui montent en
// spirale, un bord déchiré que la lune accroche la nuit ; un éclair l'éclaire du dedans.
// Vue de dehors, on ne peint que sa face avant ; de dedans, sa paroi, plus claire.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform float rayon_m = 5.0;
uniform float porte_m = 150.0;
uniform float hauteur_m = 220.0;
uniform float pied = 0.75;       // le pied, en part du rayon
uniform float elargi = 1.12;     // en haut de ce qui porte, en part du rayon
uniform float evase = 4.0;       // tout en haut, en part du rayon
uniform float tours_par_s = 0.45;
uniform float opacite = 0.95;
uniform vec3 teinte : source_color = vec3(0.25, 0.235, 0.22);
uniform vec3 bord_couleur : source_color = vec3(0.68, 0.71, 0.76);
uniform vec3 eclair_couleur : source_color = vec3(0.72, 0.78, 1.0);
uniform float jour = 1.0;        // nuees.gd : 1 en plein jour, 0,28 la nuit noire
uniform vec3 soleil = vec3(0.3, 0.8, 0.3);   // vers où est la lumière
uniform float eclair = 0.0;
uniform float eclair_h = 80.0;
uniform float montee = 1.0;      // 0 : rien encore, 1 : du sol jusqu'en haut (en naissant, en s'éteignant)

varying float h;
varying float tour;
varying vec3 normale;
varying float dedans;

float profil(float y) {
	float bas = mix(pied, 1.0, smoothstep(0.0, 22.0, y));
	float monte = mix(1.0, elargi, clamp(y / porte_m, 0.0, 1.0));
	float haut = smoothstep(porte_m * 0.92, hauteur_m, y);
	return rayon_m * bas * monte * mix(1.0, evase, haut * (0.35 + 0.65 * haut));
}

// L'axe ondule un peu, moins de 1 m là où elle porte.
vec2 axe(float y) {
	float part = smoothstep(0.0, porte_m, y) * 0.8 + smoothstep(porte_m, hauteur_m, y) * 6.0;
	return vec2(sin(y * 0.021 + TIME * 0.31), cos(y * 0.017 + TIME * 0.23)) * part;
}

void vertex() {
	// Le tube de base : rayon 1, de y = -0,5 à 0,5.
	h = (VERTEX.y + 0.5) * hauteur_m;
	vec2 dir = normalize(VERTEX.xz + vec2(1e-5));
	tour = UV.x;
	float r = profil(h);
	float pente = (profil(h + 1.0) - profil(h - 1.0)) * 0.5;
	VERTEX = vec3(dir.x * r, h, dir.y * r);
	VERTEX.xz += axe(h);
	NORMAL = normalize(vec3(dir.x, -pente, dir.y));
	normale = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	// La caméra est-elle dans la colonne ? Alors on en voit la paroi, de dedans.
	vec3 cam = CAMERA_POSITION_WORLD - NODE_POSITION_WORLD;
	float yc = clamp(cam.y, 0.0, hauteur_m);
	dedans = (cam.y > -2.0 && cam.y < hauteur_m && length(cam.xz - axe(yc)) < profil(yc)) ? 1.0 : 0.0;
}

void fragment() {
	if (!FRONT_FACING && dedans < 0.5) {
		discard;
	}
	float v = h / hauteur_m;
	float tourne = TIME * tours_par_s;
	// Des bandes qui montent en spirale : on la voit tourner, même de loin.
	vec2 p = vec2(tour * 3.0 - tourne + v * 1.6, v * 5.0 - TIME * 0.16);
	float n1 = texture(bruit, p * vec2(1.0, 0.6)).r;
	float n2 = texture(bruit, vec2(tour * 6.0 - tourne * 1.7 + v * 3.1, v * 14.0 - TIME * 0.45) + 0.37).r;
	float n = n1 * 0.62 + n2 * 0.38;
	float face = abs(dot(normalize(NORMAL), VIEW));
	// Le bord déchiré : la silhouette s'effiloche au bruit, jamais un trait net.
	float bord = smoothstep(0.0, 0.42, face + (n - 0.42) * 0.55);
	float a = opacite * bord;
	// Le haut se défait en nuage.
	a *= 1.0 - smoothstep(0.86, 1.0, v + (n2 - 0.4) * 0.12);
	// Elle monte du sol en naissant.
	a *= (1.0 - smoothstep(montee * 1.1 - 0.1, montee * 1.1, v + (n1 - 0.5) * 0.05)) * smoothstep(0.0, 0.3, montee);
	// Éclairée de côté par le soleil, plus sombre dans les bandes de poussière.
	vec3 nl = normalize(normale + vec3(0.0, 0.35, 0.0));
	float lumiere = 0.5 + 0.5 * dot(nl, normalize(soleil));
	float grain = smoothstep(0.2, 0.75, n);
	vec3 c = teinte * mix(0.55, 1.25, lumiere) * mix(0.62, 1.18, grain);
	// Plus sombre en bas, sous le poids de la poussière ; plus claire en haut, sous le ciel.
	c *= mix(0.78, 1.08, smoothstep(0.0, 0.7, v));
	// La nuit : sombre, mais moins que le ciel ; la lune accroche le bord.
	float nuit = 1.0 - clamp((jour - 0.28) / 0.72, 0.0, 1.0);
	c *= jour;
	c += bord_couleur * nuit * (0.06 + 0.05 * grain);
	float lisere = pow(1.0 - face, 2.5) * (0.35 + 0.65 * grain);
	c += bord_couleur * lisere * mix(0.18, 0.5, nuit);
	// L'éclair, au-dedans : une lueur qui court le long de la colonne.
	float lueur = eclair * exp(-abs(h - eclair_h) / 22.0) * (0.35 + n2);
	c += eclair_couleur * lueur * mix(1.1, 1.8, nuit);
	if (!FRONT_FACING) {
		// La paroi vue de dedans : plus claire, et qu'on voie au travers.
		c *= 1.25;
		a *= 0.55;
	}
	ALBEDO = c;
	ALPHA = clamp(a, 0.0, 1.0);
}
