shader_type spatial;
// Fissures lumineuses posées par-dessus un corps (material_overlay).
// « avance » : 0 = rien, 1 = le corps est couvert de fissures.
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled;

uniform float avance : hint_range(0.0, 1.0) = 0.0;
uniform float densite = 4.0;
uniform float force = 3.0;
uniform vec3 couleur : source_color = vec3(1.0, 0.82, 0.48);

varying vec3 place;

vec3 hasard(vec3 p) {
	p = vec3(dot(p, vec3(127.1, 311.7, 74.7)), dot(p, vec3(269.5, 183.3, 246.1)), dot(p, vec3(113.5, 271.9, 124.6)));
	return fract(sin(p) * 43758.5453);
}

void vertex() {
	place = VERTEX * densite;
}

void fragment() {
	// Distance au bord entre les deux cellules les plus proches : un trait brisé.
	vec3 cellule = floor(place);
	vec3 reste = fract(place);
	float premier = 8.0;
	float second = 8.0;
	float tirage = 0.0;
	for (int x = -1; x <= 1; x++) {
		for (int y = -1; y <= 1; y++) {
			for (int z = -1; z <= 1; z++) {
				vec3 voisine = vec3(float(x), float(y), float(z));
				vec3 graine = hasard(cellule + voisine);
				float d = length(voisine + graine - reste);
				if (d < premier) {
					second = premier;
					premier = d;
					tirage = graine.x;
				} else if (d < second) {
					second = d;
				}
			}
		}
	}
	// Les cellules se fendent l'une après l'autre, puis les traits s'élargissent.
	float ouverte = step(tirage, avance * 1.05 - 0.001);
	float trait = 1.0 - smoothstep(0.0, 0.03 + 0.09 * avance, second - premier);
	ALBEDO = couleur * force * trait * ouverte * (0.7 + 0.3 * sin(TIME * 6.0));
	ALPHA = trait * ouverte;
}
