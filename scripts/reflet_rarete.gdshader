shader_type spatial;
// Ce qui est tombé par terre se repère : un liseré de la couleur de sa rareté, et de temps
// en temps un éclat qui le traverse. Posé par-dessus sa matière (objets_realistes.gd).
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled;

uniform vec3 couleur : source_color = vec3(1.0);
uniform float force = 0.5;
uniform float periode_s = 4.0;

varying vec3 depuis_le_centre;

void vertex() {
	depuis_le_centre = mat3(MODEL_MATRIX) * VERTEX;
}

void fragment() {
	float bord = pow(1.0 - clamp(dot(normalize(NORMAL), VIEW), 0.0, 1.0), 3.0);
	float ou = depuis_le_centre.y + 0.6 * depuis_le_centre.x + 0.4 * depuis_le_centre.z;
	float passe = fract(TIME / periode_s) * 5.0 - 1.0;  // hors de l'objet les trois quarts du temps
	float eclat = exp(-pow((ou - passe) / 0.07, 2.0));
	ALBEDO = couleur;
	ALPHA = force * clamp(bord * 0.7 + eclat * 0.6, 0.0, 1.0);
}
