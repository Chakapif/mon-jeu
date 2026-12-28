shader_type spatial;
// Le sol brûlé d'un cratère, avec ses fentes de lave qui refroidissent.
// UV : 0,5 au centre, 0 et 1 au bord. chaleur et presence : de 1 à 0.
render_mode cull_disabled, shadows_disabled;

uniform sampler2D roche : source_color, filter_linear_mipmap, repeat_enable;
uniform float chaleur : hint_range(0.0, 1.0) = 1.0;
uniform float presence : hint_range(0.0, 1.0) = 1.0;
uniform vec3 lave : source_color = vec3(1.0, 0.32, 0.04);

vec2 hasard(vec2 p) {
	return fract(sin(vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)))) * 43758.5453);
}

// Écart au bord entre les deux cellules les plus proches : 0 sur une fente.
float fente(vec2 p) {
	vec2 cellule = floor(p);
	vec2 reste = fract(p);
	float premier = 8.0;
	float second = 8.0;
	for (int x = -1; x <= 1; x++) {
		for (int y = -1; y <= 1; y++) {
			vec2 voisine = vec2(float(x), float(y));
			float d = length(voisine + hasard(cellule + voisine) - reste);
			if (d < premier) {
				second = premier;
				premier = d;
			} else if (d < second) {
				second = d;
			}
		}
	}
	return second - premier;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	vec3 pierre = texture(roche, UV * 3.0).rgb;
	float bord = length(p) + (pierre.g - 0.4) * 0.35;
	float brule = 1.0 - smoothstep(0.35, 0.9, bord);
	float trait = 1.0 - smoothstep(0.02, 0.05 + 0.14 * chaleur, fente(p * 4.5 + pierre.rg * 0.4));
	float coeur = 1.0 - smoothstep(0.0, 0.45, bord);
	ALBEDO = pierre * mix(0.5, 0.12, brule);
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
	EMISSION = lave * chaleur * (trait * (1.0 - smoothstep(0.35, 0.75, bord)) * 2.5 + coeur * coeur * 1.2);
	ALPHA = presence * (1.0 - smoothstep(0.72, 0.98, bord));
}
