// L'espace plié autour de l'effondrement : le décor se courbe, le ciel reste droit. Dessinée
// avant la zone (render_priority), qui reste donc droite et exacte par-dessus.
// Elle relit l'écran : à couper d'abord si le jeu ralentit (« lentille » dans la fiche).
shader_type spatial;
render_mode unshaded, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

#include "res://scripts/ciel_relu.gdshaderinc"

uniform sampler2D ecran : hint_screen_texture, repeat_disable, filter_linear;
uniform float taille = 1.0;
uniform float force = 0.0;
uniform float hauteur_m = 2.5;  // au-dessus de la dalle
const float LARGE = 2.7;

varying float haut;

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	VERTEX = vec3((UV * 2.0 - 1.0) * vec2(1.0, -1.0) * taille * LARGE, 0.0);
	haut = hauteur_m + dot(mat3(INV_VIEW_MATRIX) * VERTEX, normalize(MODEL_MATRIX[1].xyz));
}

void fragment() {
	vec2 p = (UV * 2.0 - 1.0) * LARGE;
	float r = max(length(p), 0.9);
	// Ce qu'on voit en r vient de plus près : la lumière a tourné, et glissé un peu de côté.
	float voile = 1.0 - smoothstep(LARGE * 0.55, LARGE, r);
	float plie = 1.15 / (r * r) * voile * (0.4 + 0.6 * force);
	float tour = plie * 0.5;
	vec2 vu = mat2(vec2(cos(tour), sin(tour)), vec2(-sin(tour), cos(tour))) * p * (1.0 - plie);
	// D'un écart dans le carré à un écart à l'écran.
	// Rien n'est plié près du sol : le carré s'y enfonce, et le héros s'y tient.
	vec2 ecart = (vu - p) * smoothstep(1.9, 3.6, haut);
	vec2 sur_ecran = ecart.x * dFdx(SCREEN_UV) / dFdx(p.x) + ecart.y * dFdy(SCREEN_UV) / dFdy(p.y);
	ALBEDO = textureLod(ecran, clamp(SCREEN_UV + sur_ecran, vec2(0.002), vec2(0.998)), 0.0).rgb;
	ALPHA = smoothstep(0.0, 0.08, voile) * hors_du_ciel(ALBEDO);
}
