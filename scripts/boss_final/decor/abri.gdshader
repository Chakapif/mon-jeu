shader_type spatial;
render_mode unshaded, depth_draw_never, shadows_disabled;
// L'abri avant une bascule : une lumière froide et pâle sur le sol qui a une dalle au-dessus.
// Son contour brille là où l'abri s'arrête sur du sol plein ; au bord d'un trou il s'efface,
// pour laisser voir le violet. Posé sur la nappe de deux_dalles.gd, dans le repère du bas.

#include "res://scripts/gestes/morceaux.gdshaderinc"

uniform sampler2D bords : filter_linear, repeat_disable;       // de la dalle du bas (bords_dalle.gd)
uniform sampler2D dessus : filter_linear, repeat_disable;      // de la dalle du haut, qui est à l'envers
uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform float etendue = 52.0;
uniform float etendue_dessus = 52.0;
uniform float portee_bord = 1.6;
uniform vec3 couleur : source_color = vec3(0.84, 0.90, 0.95);
uniform float force = 0.5;               // deux_dalles.gd la fait battre, de 0.25 à 0.75

varying vec2 m;

void vertex() {
	m = VERTEX.xz;
	PLACER_LE_MORCEAU
}

void fragment() {
	float jusqu_au_vide = texture(bords, m / etendue + 0.5).r * portee_bord;
	float jusqu_a_la_fin = texture(dessus, vec2(m.x, -m.y) / etendue_dessus + 0.5).r * portee_bord;
	float plein = smoothstep(0.35, 0.8, jusqu_au_vide);
	float voile = 0.05 + 0.12 * texture(bruit, m * 0.06 + vec2(TIME * 0.02)).b;
	voile += plein * (0.75 * smoothstep(0.17, 0.11, jusqu_a_la_fin) + 0.25 * exp(-jusqu_a_la_fin * 2.6));
	ALBEDO = couleur;
	ALPHA = min(voile * (0.6 + 0.8 * force), 0.95);
}
