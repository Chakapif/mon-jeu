// La pierre du gardien : mate et sombre, mouillée par endroits, un peu de mousse dessus.
// Les taches suivent les coordonnées de sa peau : elles ne glissent pas quand il bouge.
shader_type spatial;

uniform sampler2D couleur : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D relief : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform float relief_force = 1.0;
uniform vec3 teinte : source_color = vec3(0.86, 0.87, 0.88);
uniform float clarte = 1.7;  // l'image vient d'une pierre de lave, presque noire
uniform vec3 mousse : source_color = vec3(0.13, 0.16, 0.07);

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
	ALBEDO = mix(roche * mix(1.0, 0.6, mouille), mousse * (0.6 + 0.8 * fin), vert);
	ROUGHNESS = mix(1.0, 0.5, mouille * (1.0 - vert));
	SPECULAR = mix(0.03, 0.28, mouille * (1.0 - vert));
}
