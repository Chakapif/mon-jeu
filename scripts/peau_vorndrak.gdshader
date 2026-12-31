shader_type spatial;
render_mode cull_disabled;
// La peau de Vorndrak, quand une autre que « charbon » est choisie (scripts/peau_vorndrak.gd).
// La même image et le même relief que assets/dragons/vorndrak/peau.tres ; en plus, un rouge
// sombre entre les plaques, sous le ventre, sur les flancs et au bord des ailes, et de quoi le
// lire de nuit : la tranche des écailles accroche la lumière, ses ailes la laissent passer,
// sa silhouette la retient. Toutes les valeurs : data/peau_vorndrak.json.

uniform sampler2D couleur : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 rouge : source_color = vec3(0.35, 0.08, 0.06);
uniform float clarte = 1.0;
uniform float entre_plaques = 0.0;
uniform float ventre = 0.0;
uniform float flancs = 0.0;
uniform float ailes = 0.0;
uniform float bord_des_ailes = 0.0;
uniform float transparence = 0.0;
uniform float tranche = 0.0;
uniform float contour = 0.0;
uniform float lueur_contour = 0.0;
// La nuit : un liseré de lune (0 : la couleur de la lune, 1 : celle de la peau) et des braises
// à peine visibles au fond des creux, même sans lumière.
uniform float teinte_contour = 0.45;
uniform float braises = 0.0;
uniform vec3 braise : source_color = vec3(0.55, 0.09, 0.02);
uniform float rugosite = 0.9;
uniform float reflet = 0.15;
// Par os de sa peau (numéro de « Skin ») : ce qu'il porte d'aile, et de bord d'aile.
uniform float os_aile[64];
uniform float os_bord[64];

varying vec3 normale_corps;  // dans le modèle : le ventre regarde vers -Y, les flancs vers ±X
varying float aile;
varying float bord;

void vertex() {
	normale_corps = NORMAL;
	aile = 0.0;
	bord = 0.0;
	for (int i = 0; i < 4; i++) {
		int os = clamp(int(BONE_INDICES[i]), 0, 63);
		aile += os_aile[os] * BONE_WEIGHTS[i];
		bord += os_bord[os] * BONE_WEIGHTS[i];
	}
}

float luminance(vec3 c) {
	return dot(c, vec3(0.2126, 0.7152, 0.0722));
}

void fragment() {
	vec3 base = texture(couleur, UV).rgb;
	float ici = luminance(base);
	// Entre les plaques : plus sombre que ce qui l'entoure (l'image vue de loin).
	float autour = luminance(textureLod(couleur, UV, 5.0).rgb);
	float creux = smoothstep(0.05, 0.45, (autour - ici) / max(autour, 0.004));
	vec3 n = normalize(normale_corps);
	float dessous = smoothstep(-0.15, -0.75, n.y);
	float cote = smoothstep(0.45, 0.9, abs(n.x)) * (1.0 - smoothstep(0.35, 0.8, abs(n.y)));
	float rougi = clamp(creux * entre_plaques + dessous * ventre + cote * flancs
			+ clamp(aile, 0.0, 1.0) * ailes + clamp(bord, 0.0, 1.0) * bord_des_ailes, 0.0, 1.0);
	// Le rouge garde le grain de la peau : il suit sa clarté, il ne la remplace pas.
	vec3 teinte = rouge * clamp(ici / 0.03, 0.3, 2.2);
	ALBEDO = mix(base * clarte, teinte, rougi);

	vec3 grain = texture(relief, UV).rgb;
	NORMAL_MAP = grain;
	// La tranche d'une écaille : là où le relief penche, hors des creux.
	float penche = clamp(length(grain.xy * 2.0 - 1.0) * 4.0, 0.0, 1.0);
	float bosse = (1.0 - creux) * (0.4 + 0.6 * penche);
	ROUGHNESS = clamp(rugosite - tranche * 0.3 * bosse, 0.3, 1.0);
	SPECULAR = clamp(reflet + tranche * 0.25 * bosse, 0.0, 1.0);
	RIM = contour;
	RIM_TINT = teinte_contour;
	BACKLIGHT = rouge * transparence * clamp(aile, 0.0, 1.0);
	float bord_de_vue = pow(1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 4.0);
	EMISSION = rouge * lueur_contour * bord_de_vue * (0.4 + 0.6 * rougi) + braise * braises * creux * creux;
}
