// Notre ombre qui se détache : un corps de noir, dont les bords s'effilochent dans une
// lueur. De loin, elle est pâle et pleine : on repère le danger d'un coup d'œil, sans le confondre
// avec le violet de Sauron. De près, elle s'assombrit et se brise, sinon ce serait un trait.
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;

uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform vec3 noir : source_color = vec3(0.01, 0.006, 0.02);
uniform vec3 lueur : source_color = vec3(0.45, 0.3, 0.85);
uniform vec3 lueur_de_loin : source_color = vec3(0.8, 0.74, 1.0);
// Elle paraît et se défait en lambeaux quand « presence » va de 0 à 1 et retour.
uniform float presence : hint_range(0.0, 1.0) = 1.0;
uniform sampler2D trous : hint_default_white, filter_linear_mipmap;  // blanc : aucun (cheveux, cape)

varying vec3 dans_le_corps;

void vertex() {
	dans_le_corps = VERTEX;
	// Elle est un peu plus grosse que nous, et sa surface remue.
	float onde = sin(VERTEX.y * 9.0 + TIME * 3.1) * sin(VERTEX.x * 11.0 - TIME * 2.3);
	VERTEX += NORMAL * (0.012 + 0.012 * onde);
}

void fragment() {
	float n = texture(bruit, dans_le_corps.xy * 0.9 + vec2(dans_le_corps.z * 0.6, -TIME * 0.22)).r;
	float fin = texture(bruit, dans_le_corps.zy * 2.6 + vec2(0.0, -TIME * 0.4)).r;
	if (texture(trous, UV).a < 0.4 || presence * 1.2 - fin < 0.1) {
		discard;
	}
	float rasant = 1.0 - abs(dot(normalize(NORMAL), normalize(VIEW)));
	float de_loin = smoothstep(4.0, 10.0, length(VERTEX));
	// Au bord, le bruit mange la matière : jamais un contour net.
	if (rasant > mix(0.42 + 0.85 * n, 0.72 + 0.5 * n, de_loin)) {
		discard;
	}
	float bord = smoothstep(0.3, 0.85, rasant + (fin - 0.5) * 0.5);
	float brise = mix(smoothstep(0.38, 0.68, fin), 1.0, de_loin);  // de près, des braises, pas une ligne
	float veines = 1.0 - smoothstep(0.0, 0.05, abs(n - 0.5));
	vec3 teinte = mix(lueur, lueur_de_loin, de_loin);
	ALBEDO = noir + teinte * (bord * bord * brise * mix(0.9, 1.4, de_loin) + veines * 0.28 * (0.4 + fin));
}
