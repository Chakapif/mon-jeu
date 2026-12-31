// La pierre du gardien : mate et sombre, mouillée par endroits, un peu de mousse dessus.
// Les taches suivent les coordonnées de sa peau : elles ne glissent pas quand il bouge.
// Quand on peut le blesser (signe_vulnerable.gd) : la pierre se ternit, et ses fentes
// (l'image des fentes de lave du modèle) s'allument de la couleur du signe.
shader_type spatial;

uniform sampler2D couleur : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D relief : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform float relief_force = 1.0;
uniform vec3 teinte : source_color = vec3(0.86, 0.87, 0.88);
uniform float clarte = 1.7;  // l'image vient d'une pierre de lave, presque noire
uniform vec3 mousse : source_color = vec3(0.13, 0.16, 0.07);
uniform sampler2D fentes : source_color, hint_default_black, filter_linear_mipmap, repeat_enable;
uniform float vulnerable = 0.0;  // 0 : éteint ; la force des fentes allumées
uniform float terne = 0.0;       // 0 à 1 : la pierre s'assombrit et perd sa couleur
uniform vec3 vulnerable_couleur : source_color = vec3(1.0);
uniform float fendille = 0.0;    // la foudre est passée près : ses fentes brillent en bleu, un instant
uniform vec3 fendille_couleur : source_color = vec3(0.62, 0.78, 1.0);

void fragment() {
	vec3 roche = texture(couleur, UV).rgb;
	roche = mix(vec3(dot(roche, vec3(0.3, 0.59, 0.11))), roche, 0.5) * teinte * clarte;
	float gros = texture(bruit, UV * 2.1).r;
	float fin = texture(bruit, UV * 7.0).b;
	float mouille = smoothstep(0.58, 0.7, gros * 0.7 + fin * 0.3);
	NORMAL_MAP = texture(relief, UV).rgb;
	NORMAL_MAP_DEPTH = relief_force * mix(1.0, 0.6, mouille);
	float dessus = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y;
	float vert = smoothstep(0.35, 0.8, dessus + (fin - 0.5) * 0.9) * smoothstep(0.62, 0.45, gros) * 0.75;
	vec3 teint = mix(roche * mix(1.0, 0.6, mouille), mousse * (0.6 + 0.8 * fin), vert);
	ALBEDO = mix(teint, vec3(dot(teint, vec3(0.3, 0.59, 0.11)) * 0.45), terne);
	vec3 feu = texture(fentes, UV).rgb;
	EMISSION = (vulnerable_couleur * vulnerable + fendille_couleur * fendille) * smoothstep(0.12, 0.55, max(feu.r, feu.g));
	ROUGHNESS = mix(1.0, 0.5, mouille * (1.0 - vert));
	SPECULAR = mix(0.03, 0.28, mouille * (1.0 - vert));
}
