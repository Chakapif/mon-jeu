shader_type spatial;
// lueurs_talos.gdshader — Ce qui luit sur le bronze de Talos, ajouté par-dessus sa matière (corps_talos.gd) :
// le métal qui rougit depuis les pieds, l'or au tibia d'une jambe, l'or au pied dont le talon est découvert.
// Chaque pièce du modèle porte son rang dans UV2.x, et sa hauteur au repos (0 au sol, 1 au sommet) dans UV2.y.
render_mode blend_add, unshaded, depth_draw_never, cull_back, shadows_disabled;

uniform float pieces = 16.0;
uniform float chaleur : hint_range(0.0, 1.0) = 0.0;
uniform vec3 couleur_chaude : source_color = vec3(1.0, 0.25, 0.05);
uniform vec3 couleur_or : source_color = vec3(1.0, 0.78, 0.3);
uniform vec2 or_jambes = vec2(0.0);
uniform vec2 or_pieds = vec2(0.0);
uniform vec2 rang_jambes = vec2(7.0, 14.0);
uniform vec2 rang_pieds = vec2(8.0, 15.0);

float est(float rang, float voulu) {
	return 1.0 - step(0.5, abs(rang - voulu));
}

void fragment() {
	float rang = floor(UV2.x * pieces);
	// Le rouge monte des pieds : à « chaleur » 1, il a gagné les deux tiers du corps.
	float rouge = chaleur * (1.0 - smoothstep(chaleur * 0.5, chaleur * 0.7 + 0.02, UV2.y));
	float dore = or_jambes.x * est(rang, rang_jambes.x) + or_jambes.y * est(rang, rang_jambes.y)
		+ or_pieds.x * est(rang, rang_pieds.x) + or_pieds.y * est(rang, rang_pieds.y);
	// Plus fort de face que sur les bords : le métal luit de l'intérieur.
	float face = 0.55 + 0.45 * clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	ALBEDO = (couleur_chaude * rouge * 1.2 + couleur_or * dore * 1.6) * face;
}
