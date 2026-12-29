shader_type spatial;
// Le voile de pluie sous le nuage : une colonne sombre qu'on voit de loin, striée, plus dense
// en haut. Seule la paroi du fond se dessine : elle ne passe jamais devant le combat.
render_mode unshaded, cull_front, depth_draw_never, shadows_disabled, fog_disabled;

uniform sampler2D bruit : repeat_enable, filter_linear_mipmap;
uniform vec3 couleur : source_color = vec3(0.09, 0.1, 0.13);
uniform vec3 lueur : source_color = vec3(0.62, 0.7, 1.0);
uniform float densite : hint_range(0.0, 1.0) = 1.0;
uniform float eclair = 0.0;

void fragment() {
	float haut = 1.0 - UV.y * 2.0;  // les côtés d'un cylindre n'ont que la moitié haute de l'image
	// Les bords de la colonne s'effacent : pas de cylindre dessiné sur le ciel.
	float bord = smoothstep(0.0, 0.55, abs(dot(normalize(NORMAL), normalize(VIEW))));
	float rideau = texture(bruit, vec2(UV.x * 3.0 + UV.y * 0.05, TIME * 0.02)).r;
	float stries = texture(bruit, vec2(UV.x * 46.0, UV.y * 1.4 - TIME * 1.1)).r;
	float fines = texture(bruit, vec2(UV.x * 90.0 + 0.3, UV.y * 2.6 - TIME * 1.9)).r;
	float bas = smoothstep(0.0, 0.22, haut);
	ALBEDO = couleur * (0.75 + 0.5 * stries) + lueur * eclair * 0.25 * haut;
	ALPHA = clamp(smoothstep(0.25, 0.75, rideau) * 0.55 + 0.18, 0.0, 1.0)
		* (0.5 + 0.35 * stries + 0.3 * fines) * mix(0.55, 1.0, haut) * bas * bord * densite;
}
