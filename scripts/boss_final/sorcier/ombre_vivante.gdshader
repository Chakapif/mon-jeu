// Notre ombre qui se détache : un corps de noir, dont les bords s'effilochent et rougeoient de
// violet. C'est cette lueur qui la montre sur la dalle sombre et sur le vide.
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;

uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform vec3 noir : source_color = vec3(0.01, 0.006, 0.02);
uniform vec3 lueur : source_color = vec3(0.6, 0.38, 1.0);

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
	float rasant = 1.0 - abs(dot(normalize(NORMAL), normalize(VIEW)));
	// Au bord, le bruit mange la matière : jamais un contour net.
	if (rasant > 0.62 + 0.55 * n) {
		discard;
	}
	float bord = smoothstep(0.35, 0.95, rasant + (fin - 0.5) * 0.35);
	float veines = 1.0 - smoothstep(0.0, 0.05, abs(n - 0.5));
	ALBEDO = noir + lueur * (bord * bord * 1.1 + veines * 0.28 * (0.4 + fin));
}
