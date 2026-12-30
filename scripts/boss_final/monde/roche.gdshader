shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
// La roche des mondes du combat final : une image posée depuis le monde sur trois
// faces (aucune coordonnée dans les modèles), ses creux noircis, et de quoi la
// changer d'un lieu à l'autre : dessus couvert (cendre, mousse, sable), chaleur.
// Couleur des sommets : rouge = ombre des creux (1 : en plein air) ; bleu à 0 = gravé.

uniform sampler2D roche : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D roche_relief : hint_normal, repeat_enable, filter_linear_mipmap;
uniform sampler2D dessus : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D bruit : repeat_enable, filter_linear_mipmap;
uniform float taille_m = 5.0;
uniform float dessus_m = 4.0;
uniform vec3 teinte = vec3(1.0);
// De combien la roche se perd dans le gris, avant la teinte.
uniform float gris : hint_range(0.0, 1.0) = 0.0;
uniform vec3 teinte_dessus = vec3(1.0);
// De combien la couleur de ce couvert se perd dans le gris : un lichen, pas une pelouse.
uniform float gris_dessus : hint_range(0.0, 1.0) = 0.0;
// Part de couvert sur ce qui regarde vers le haut (0 : roche nue).
uniform float couvert : hint_range(0.0, 1.0) = 0.0;
uniform float relief = 1.0;
// De combien les fentes de l'image s'assombrissent (0 : comme sur l'image).
uniform float creux : hint_range(0.0, 1.0) = 0.0;

// La lueur d'un sol brûlant : pleine à « lueur_y » au-dessus du centre du modèle, éteinte
// « lueur_m » plus haut.
uniform vec3 lueur : source_color = vec3(0.0);
uniform float lueur_y = 0.0;
uniform float lueur_m = 1.0;
// La roche elle-même rougit, par ses fentes d'abord. Par exemplaire : le vert de la couleur.
uniform float chaleur : hint_range(0.0, 1.0) = 0.0;
uniform bool par_exemplaire = false;
// Ce qui est gravé (bleu des sommets à 0) luit de cette couleur : les autels éveillés.
uniform vec3 gravure = vec3(0.0);
// Sous l'eau : le filet de lumière que la surface fait danser sur le fond.
uniform float reflets = 0.0;

varying vec3 monde;
varying vec3 normale;
varying float chaud;
varying float haut;

void vertex() {
	monde = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	haut = monde.y - MODEL_MATRIX[3].y;
	normale = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	chaud = par_exemplaire ? COLOR.g : chaleur;
}

void fragment() {
	vec3 n = normalize(normale);
	vec3 part = pow(abs(n), vec3(5.0));
	part /= part.x + part.y + part.z;
	vec3 p = monde / taille_m;
	vec4 c = vec4(0.0);
	vec3 b = vec3(0.0);
	if (part.x > 0.02) {
		c += texture(roche, vec2(p.z, -p.y)) * part.x;
		vec2 r = texture(roche_relief, vec2(p.z, -p.y)).xy * 2.0 - 1.0;
		b += vec3(0.0, r.y, r.x) * part.x;
	}
	if (part.y > 0.02) {
		c += texture(roche, p.xz) * part.y;
		vec2 r = texture(roche_relief, p.xz).xy * 2.0 - 1.0;
		b += vec3(r.x, 0.0, -r.y) * part.y;
	}
	if (part.z > 0.02) {
		c += texture(roche, vec2(p.x, -p.y)) * part.z;
		vec2 r = texture(roche_relief, vec2(p.x, -p.y)).xy * 2.0 - 1.0;
		b += vec3(r.x, r.y, 0.0) * part.z;
	}
	// La même image, trois fois plus grande et tournée : le motif ne se répète pas à l'œil.
	vec3 q = monde / (taille_m * 3.1);
	float loin = texture(roche, mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * (q.xz + q.y * vec2(0.7, -0.7))).a;
	c.rgb *= mix(0.6, 1.35, loin);
	float grand = texture(bruit, monde.xz * 0.021 + monde.y * 0.013).r;
	c.rgb = mix(c.rgb, vec3(dot(c.rgb, vec3(0.3, 0.59, 0.11))), gris);
	vec3 couleur = c.rgb * teinte * mix(0.62, 1.25, grand) * (1.0 - creux * (1.0 - smoothstep(0.2, 0.62, c.a)));
	if (couvert > 0.0) {
		float pose = smoothstep(0.55, 0.85, n.y + (c.a - 0.5) * 0.5 + (grand - 0.5) * 0.9 - (1.0 - couvert));
		vec3 pousse = texture(dessus, monde.xz / dessus_m).rgb;
		pousse = mix(pousse, vec3(dot(pousse, vec3(0.3, 0.59, 0.11))), gris_dessus) * teinte_dessus;
		couleur = mix(couleur, pousse * mix(0.55, 1.1, c.a), pose);
		b *= 1.0 - pose * 0.6;
	}
	float fente = 1.0 - smoothstep(0.18, 0.55, c.a);
	float rouge = clamp(chaud * (0.45 + fente * 1.2), 0.0, 1.0);
	float bas = 1.0 - smoothstep(lueur_y, lueur_y + lueur_m, haut + (c.a - 0.5) * lueur_m * 0.6);
	ALBEDO = couleur * COLOR.r * (1.0 - rouge * 0.7);
	EMISSION = vec3(1.5 * smoothstep(0.0, 0.7, rouge), 0.55 * rouge * rouge * rouge, 0.08 * rouge * rouge * rouge * rouge) * smoothstep(0.0, 0.1, chaud)
		+ lueur * bas * bas * COLOR.r * (0.35 + 0.65 * (1.0 - max(n.y, 0.0)));
	EMISSION += gravure * (1.0 - COLOR.b) * (0.8 + 0.2 * sin(TIME * 1.7 + monde.y * 3.0));
	if (reflets > 0.0) {
		float f = abs(texture(bruit, monde.xz * 0.017 + TIME * 0.008).r + texture(bruit, monde.zx * 0.021 - TIME * 0.007).r - 1.0);
		EMISSION += couleur * COLOR.r * reflets * pow(1.0 - clamp(f * 7.0, 0.0, 1.0), 3.0) * max(n.y, 0.0);
	}
	NORMAL = normalize((VIEW_MATRIX * vec4(n + b * relief, 0.0)).xyz);
	ROUGHNESS = 1.0;
}
