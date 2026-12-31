shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled;
// Le signe « frappe maintenant » (signe_vulnerable.gd) pour un corps qui n'a pas de fentes : le bord
// de sa silhouette s'allume. Posé par-dessus sa matière (material_overlay) ; éteint, il n'ajoute rien.

uniform float vulnerable = 0.0;
uniform float terne = 0.0;  // demandé par le signe ; un voile de lumière ne peut pas ternir
uniform vec3 vulnerable_couleur : source_color = vec3(1.0);

void fragment() {
	float bord = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 2.0);
	ALBEDO = vulnerable_couleur;
	ALPHA = clamp(vulnerable * 0.3 * (0.08 + 0.92 * bord), 0.0, 1.0);
}
