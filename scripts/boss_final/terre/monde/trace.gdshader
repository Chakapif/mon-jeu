// Un pas dans le sable : la semelle et le talon s'enfoncent, puis le vent comble tout. Il ne
// fait qu'assombrir le sol, davantage du côté qui tourne le dos au soleil. Une instance par
// pas. INSTANCE_CUSTOM.x : quand il a été fait.
shader_type spatial;
render_mode unshaded, blend_mul, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec3 vers_astre = vec3(0.0, 0.2, 1.0);
uniform float maintenant = 0.0;
uniform float reste_s = 9.0;

varying float frais;
varying vec2 lumiere;

void vertex() {
	float age = maintenant - INSTANCE_CUSTOM.x;
	frais = age < 0.0 ? 0.0 : 1.0 - smoothstep(reste_s * 0.35, reste_s, age);
	VERTEX *= step(0.001, frais);
	// D'où vient la lumière, dans le repère de ce pas.
	lumiere = normalize(vec2(dot(normalize(MODEL_MATRIX[0].xyz), vers_astre), dot(normalize(MODEL_MATRIX[2].xyz), vers_astre)) + vec2(0.0001));
}

float ovale(vec2 p, vec2 centre, vec2 taille) {
	return (length((p - centre) / taille) - 1.0) * min(taille.x, taille.y);
}

float fond(vec2 p) {
	float d = min(ovale(p, vec2(0.0, -0.17), vec2(0.21, 0.33)), ovale(p, vec2(0.02, 0.38), vec2(0.17, 0.19)));
	return -smoothstep(0.10, -0.10, d);
}

void fragment() {
	vec2 p = (UV - 0.5) * vec2(1.05, 1.45);
	float h = fond(p);
	vec2 g = vec2(fond(p + vec2(0.03, 0.0)) - h, fond(p + vec2(0.0, 0.03)) - h) / 0.03;
	float ombre = clamp(dot(g, lumiere) * 0.10, 0.0, 0.3);  // la paroi du côté du soleil ne le voit pas
	ALBEDO = vec3(1.0 - (0.16 * -h + ombre) * frais * smoothstep(0.75, 0.5, max(abs(p.x), abs(p.y))));
}
