// La robe en lambeaux du Tisseombre (robe_tisseombre.gd) : la cape de laine du héros, avec
// ses propres images, coupée en lanières qui montent depuis l'ourlet. Le tissu manque
// vraiment : l'ombre au sol est déchirée aussi.
// COLOR.r : hauteur sur la cape, de l'ourlet (0) au col (1) ; COLOR.g : place en largeur.
shader_type spatial;
render_mode cull_disabled;

uniform sampler2D image_couleur : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D image_relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D image_matiere : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 teinte : source_color = vec3(1.0);
uniform vec3 coeur : source_color = vec3(0.11, 0.04, 0.09);
uniform float dechire = 0.7;                  // 0 : entière ; 1 : tout ce que ce modèle permet
uniform float lanieres = 16.0;                // en largeur
uniform vec2 longueur = vec2(0.25, 0.7);      // la plus courte, la plus longue
uniform float trous = 0.2;
uniform float noircie = 0.45;                 // la laine tire vers l'ombre, surtout en bas

float hasard(vec2 p) {
	return fract(sin(dot(p, vec2(41.3, 289.1))) * 43758.5453);
}

float bruit(vec2 p) {
	vec2 i = floor(p);
	vec2 f = smoothstep(0.0, 1.0, fract(p));
	return mix(mix(hasard(i), hasard(i + vec2(1.0, 0.0)), f.x),
			mix(hasard(i + vec2(0.0, 1.0)), hasard(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	float h = COLOR.r;
	float ou = COLOR.g * lanieres + (bruit(vec2(COLOR.g * 9.0, h * 7.0)) - 0.5) * 0.9;
	float numero = floor(ou);
	float travers = abs(fract(ou) - 0.5);
	float effiloche = bruit(vec2(COLOR.g * lanieres * 9.0, h * 60.0));
	// Chaque lanière commence plus ou moins haut, s'amincit en descendant et finit où elle peut.
	float haut = mix(longueur.x, longueur.y, hasard(vec2(numero, 3.0))) * dechire;
	float descendu = clamp((haut - h) / max(haut, 0.001), 0.0, 1.0);
	float demi = mix(0.52, 0.16, sqrt(descendu)) + (effiloche - 0.5) * 0.16 * descendu;
	float bas = hasard(vec2(numero, 11.0)) * 0.3 * dechire + (effiloche - 0.5) * 0.05;
	float tache = bruit(vec2(COLOR.g * 26.0, h * 15.0)) * 0.7 + effiloche * 0.3;
	float seuil = 1.0 - trous * dechire * smoothstep(0.95, 0.2, h);
	if (h < haut && travers > demi || h < bas || tache > seuil) {
		discard;
	}
	float bord = max(smoothstep(demi - 0.1, demi, travers) * step(h, haut), smoothstep(seuil - 0.12, seuil, tache));
	vec3 laine = texture(image_couleur, UV).rgb * teinte;
	vec3 matiere = texture(image_matiere, UV).rgb;
	// Au col, la laine garde sa couleur : elle y rejoint la capuche, qui ne change pas.
	float ombre = clamp(noircie * mix(1.25, 0.6, h) * smoothstep(1.0, 0.82, h) + bord * 0.5, 0.0, 0.95);
	ALBEDO = mix(laine, coeur * (0.6 + dot(laine, vec3(0.33)) * 1.6), ombre);
	NORMAL_MAP = texture(image_relief, UV).rgb;
	AO = matiere.r;
	ROUGHNESS = max(matiere.g, 0.75);
	METALLIC = 0.0;
	SPECULAR = 0.25;
}
