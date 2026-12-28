shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never, shadows_disabled;
// Le vent : des traînées qui filent le long de UV.x, effacées sur les bords.

uniform vec4 couleur : source_color = vec4(0.75, 0.95, 1.0, 1.0);
uniform float force = 0.6;
uniform float vitesse = 2.0;
uniform float repetitions = 5.0;
// Effacé à moins de « efface_a » mètres de la caméra, entier à partir de « plein_a ».
uniform float efface_a = -1.0;
uniform float plein_a = 0.0;

void fragment() {
	float bord = sin(clamp(UV.y, 0.0, 1.0) * PI);
	float file = 0.5 + 0.5 * sin((UV.x * repetitions - TIME * vitesse + UV.y * 0.6) * TAU);
	float fin = 0.5 + 0.5 * sin((UV.x * repetitions * 2.7 - TIME * vitesse * 1.6 - UV.y * 1.3) * TAU);
	ALBEDO = couleur.rgb;
	ALPHA = clamp(bord * (0.25 + 0.55 * file * file + 0.2 * fin), 0.0, 1.0) * force * couleur.a
		* smoothstep(efface_a, plein_a, length(VERTEX));
}
