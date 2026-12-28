shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// Un pan du dôme (scripts/dome_magique.gd). Il ajoute de la lumière et ne cache
// rien. UV.x : de -1 à 1 d'un bord du pan à l'autre, la tour au milieu ;
// UV.y : 0 au pied, 1 au sommet. UV2 : la même chose en mètres.

uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform vec3 couleur : source_color = vec3(0.6, 0.3, 1.0);
uniform float force = 1.0;
uniform float vitesse = 1.0;
uniform float attache = 0.3;  // hauteur (UV.y) où le rayon de la tour touche le pan
// 1 : allumé, 0 : éteint. Entre les deux, le pan se défait depuis le sommet.
uniform float allume = 1.0;

void fragment() {
	float t = TIME * vitesse;
	float a = texture(bruit, UV2 * 0.011 + vec2(t * 0.012, -t * 0.02)).r;
	float b = texture(bruit, UV2 * 0.017 + vec2(-t * 0.016, -t * 0.009)).r;
	// Là où les deux bruits se croisent : des veines fines qui ondulent.
	float veines = pow(clamp(1.0 - abs(a - b) * 5.0, 0.0, 1.0), 5.0);

	// Des anneaux d'énergie partent de la tour et montent vers le sommet.
	vec2 e = vec2(UV.x * 1.5 * (1.0 - UV.y * 0.6), UV.y - attache);
	float d = length(e);
	float eclat = exp(-d * 7.0);
	float onde = pow(0.5 + 0.5 * sin(d * 34.0 - t * 1.6), 8.0) * exp(-d * 2.6);
	float pied = exp(-UV.y * 9.0);
	float couture = smoothstep(0.985, 1.0, abs(UV.x));

	float lumiere = 0.05 + 0.05 * pied + veines * (0.07 + 0.5 * eclat + 0.1 * pied)
			+ eclat * 0.5 + onde * 0.12 + couture * 0.1 * (0.6 + 0.8 * a);

	// L'extinction : une ligne brûlante descend du sommet jusqu'à la tour.
	float reste = allume * 1.3 - 0.15 - (UV.y * 0.8 + a * 0.2);
	float brule = (1.0 - smoothstep(0.0, 0.05, abs(reste))) * step(0.001, allume) * step(allume, 0.999);
	lumiere = lumiere * smoothstep(0.0, 0.03, reste) + brule * 0.9;

	ALBEDO = mix(couleur, vec3(1.0), clamp(eclat * 0.45 + brule * 0.6, 0.0, 1.0));
	ALPHA = lumiere * force;
}
